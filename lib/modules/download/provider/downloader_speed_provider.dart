import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:harvest/core/storage/hive_manager.dart';
import 'package:harvest/core/storage/storage_keys.dart';

import '../model/downloader_speed.dart';
import '../service/downloader_ws_service.dart';

// ══════════════════════════════════════════════════════════
//  常量
// ══════════════════════════════════════════════════════════

const kDefaultInterval = 5; // 秒
const kDefaultDuration = 5; // 分钟
const kMinInterval = 1;
const kMaxInterval = 60;
const kMinDuration = 1;
const kMaxDuration = 60;

// ══════════════════════════════════════════════════════════
//  设置 Providers
// ══════════════════════════════════════════════════════════

/// 刷新间隔（持久化）
final speedIntervalProvider = StateNotifierProvider<SpeedIntervalNotifier, int>(
  (ref) {
    return SpeedIntervalNotifier();
  },
);

class SpeedIntervalNotifier extends StateNotifier<int> {
  SpeedIntervalNotifier()
    : super(
        HiveManager.get<int>(StorageKeys.downloaderSpeedInterval) ??
            kDefaultInterval,
      );

  void update(int value) {
    final clamped = value.clamp(kMinInterval, kMaxInterval);
    state = clamped;
    HiveManager.set(StorageKeys.downloaderSpeedInterval, clamped);
  }
}

/// 自动停止时长（分钟，持久化）
final speedDurationProvider = StateNotifierProvider<SpeedDurationNotifier, int>(
  (ref) {
    return SpeedDurationNotifier();
  },
);

class SpeedDurationNotifier extends StateNotifier<int> {
  SpeedDurationNotifier()
    : super(
        HiveManager.get<int>(StorageKeys.downloaderSpeedDuration) ??
            kDefaultDuration,
      );

  void update(int value) {
    final clamped = value.clamp(kMinDuration, kMaxDuration);
    state = clamped;
    HiveManager.set(StorageKeys.downloaderSpeedDuration, clamped);
  }
}

/// 初次加载是否自动刷新（持久化）
final speedEnabledProvider = StateNotifierProvider<SpeedEnabledNotifier, bool>((
  ref,
) {
  return SpeedEnabledNotifier();
});

class SpeedEnabledNotifier extends StateNotifier<bool> {
  SpeedEnabledNotifier()
    : super(HiveManager.get<bool>(StorageKeys.downloaderSpeedEnabled) ?? true);

  void toggle() {
    state = !state;
    HiveManager.set(StorageKeys.downloaderSpeedEnabled, state);
  }

  void set(bool value) {
    state = value;
    HiveManager.set(StorageKeys.downloaderSpeedEnabled, value);
  }
}

/// 手动暂停（不持久化）
final speedPausedProvider = StateProvider<bool>((_) => false);

/// 剩余时间（秒），UI 读取显示倒计时
final speedRemainingProvider = StateProvider<int>((_) => 0);

// ══════════════════════════════════════════════════════════
//  速度数据 Provider
// ══════════════════════════════════════════════════════════

final downloaderSpeedProvider =
    StateNotifierProvider.autoDispose<
      DownloaderSpeedNotifier,
      Map<String, DownloaderSpeedData>
    >((ref) => DownloaderSpeedNotifier(ref));

class DownloaderSpeedNotifier
    extends StateNotifier<Map<String, DownloaderSpeedData>> {
  final Ref ref;
  DownloaderWsService? _service;
  StreamSubscription? _subscription;
  Timer? _autoStopTimer;
  Timer? _countdownTimer;
  final Map<String, bool> _alternativeSpeedOverrides = {};
  // 节流：速度帧可能远密于 1 秒，state 高频更新会引发全 APP 重建风暴。
  // 1 秒内合并多帧，到点补发最新数据。
  DateTime _lastSpeedUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _speedFlushTimer;
  Map<String, DownloaderSpeedData>? _pendingSpeed;

  DownloaderSpeedNotifier(this.ref) : super({}) {
    // 监听暂停状态
    ref.listen<bool>(speedPausedProvider, (prev, paused) {
      if (paused == true) {
        _pause();
      } else {
        _resume();
      }
    });

    // 监听间隔变化
    ref.listen<int>(speedIntervalProvider, (prev, next) {
      if (prev != next && _isRunning) {
        debugPrint('[Speed] 间隔变更: ${prev}s → ${next}s, 重连中...');
        _restart();
      }
    });

    // 监听时长变化
    ref.listen<int>(speedDurationProvider, (prev, next) {
      if (prev != next && _isRunning) {
        debugPrint('[Speed] 时长变更: ${prev}min → ${next}min, 重置计时...');
        _resetAutoStop();
      }
    });

    // ✅ 延迟启动，避免在初始化阶段修改其他 provider
    Future.microtask(() {
      if (!mounted) return;
      final enabled = ref.read(speedEnabledProvider);
      final paused = ref.read(speedPausedProvider);
      if (HiveManager.hasAccessToken && enabled && !paused) {
        _connect();
      } else {
        debugPrint('[Speed] 初始加载已禁用, 跳过连接');
      }
    });
  }

  bool get _isRunning => _subscription != null;

  void refresh() {
    if (!mounted) return;
    final enabled = ref.read(speedEnabledProvider);
    final paused = ref.read(speedPausedProvider);
    if (!enabled || paused) return;
    _restart();
  }

  void setAlternativeSpeedMode({
    required int downloaderId,
    required bool enabled,
    String? wsKey,
  }) {
    _alternativeSpeedOverrides[downloaderId.toString().toLowerCase()] = enabled;
    final normalizedWsKey = wsKey?.trim().toLowerCase();
    if (normalizedWsKey != null && normalizedWsKey.isNotEmpty) {
      _alternativeSpeedOverrides[normalizedWsKey] = enabled;
    }

    final nextState = Map<String, DownloaderSpeedData>.from(state);
    var updated = false;

    for (final entry in state.entries) {
      if (!_matchesDownloaderKey(
        entry,
        downloaderId: downloaderId,
        wsKey: wsKey,
      )) {
        continue;
      }

      final data = entry.value;
      nextState[entry.key] = _copyWithAlternativeSpeedMode(data, enabled);
      updated = true;
    }

    if (updated) state = nextState;
  }

  bool _matchesDownloaderKey(
    MapEntry<String, DownloaderSpeedData> entry, {
    required int downloaderId,
    String? wsKey,
  }) {
    final id = downloaderId.toString().toLowerCase();
    final normalizedWsKey = wsKey?.toLowerCase();
    final key = entry.key.toLowerCase();
    final dataId = entry.value.downloaderId.toLowerCase();
    if (key == id || dataId == id) return true;
    if (normalizedWsKey != null &&
        (key == normalizedWsKey || dataId == normalizedWsKey)) {
      return true;
    }
    return false;
  }

  Map<String, DownloaderSpeedData> _applyAlternativeSpeedOverrides(
    Map<String, DownloaderSpeedData> data,
  ) {
    if (_alternativeSpeedOverrides.isEmpty || data.isEmpty) return data;

    final next = <String, DownloaderSpeedData>{};
    var changed = false;
    for (final entry in data.entries) {
      final override = _alternativeSpeedOverrideFor(entry);
      if (override == null) {
        next[entry.key] = entry.value;
        continue;
      }
      next[entry.key] = _copyWithAlternativeSpeedMode(entry.value, override);
      changed = true;
    }
    return changed ? next : data;
  }

  bool? _alternativeSpeedOverrideFor(
    MapEntry<String, DownloaderSpeedData> entry,
  ) {
    final key = entry.key.toLowerCase();
    final dataId = entry.value.downloaderId.toLowerCase();
    return _alternativeSpeedOverrides[key] ??
        _alternativeSpeedOverrides[dataId];
  }

  DownloaderSpeedData _copyWithAlternativeSpeedMode(
    DownloaderSpeedData data,
    bool enabled,
  ) {
    final prefs = Map<String, dynamic>.from(data.prefs)
      ..['use_alt_speed_limits'] = enabled
      ..['alternative_speed_enabled'] = enabled
      ..['alternativeSpeedEnabled'] = enabled
      ..['alt-speed-enabled'] = enabled
      ..['altSpeedEnabled'] = enabled
      ..['slow_mode'] = enabled
      ..['slowMode'] = enabled;

    return data.copyWith(
      info: data.info.copyWith(
        alternativeSpeedEnabled: enabled,
        speedLimitEnabled:
            enabled || data.info.uploadLimit > 0 || data.info.downloadLimit > 0,
      ),
      prefs: prefs,
    );
  }

  void _connect() {
    if (!HiveManager.hasAccessToken) {
      _pause();
      return;
    }

    final baseUrl = HiveManager.get(StorageKeys.baseUrl);
    final token =
        HiveManager.get<String>(StorageKeys.accessToken) ??
        HiveManager.get(StorageKeys.accessToken)?.toString();

    _service?.disconnect();
    _service = DownloaderWsService(baseUrl: baseUrl, token: token);

    final interval = ref.read(speedIntervalProvider);
    _startListening(interval);
    _resetAutoStop();
  }

  void _startListening(int interval) {
    _subscription?.cancel();
    final stream = _service!.connect(interval: interval);
    _subscription = stream.listen(
      (data) {
        if (!mounted) return;
        final applied = _applyAlternativeSpeedOverrides(data);
        final elapsed = DateTime.now().difference(_lastSpeedUpdate);
        if (elapsed >= const Duration(seconds: 1)) {
          _speedFlushTimer?.cancel();
          _speedFlushTimer = null;
          _pendingSpeed = null;
          _lastSpeedUpdate = DateTime.now();
          state = {...state, ...applied};
          return;
        }
        // 帧间隔过密时先合并，1 秒内最多刷新一次 state，避免全 APP 高频重建
        _pendingSpeed = {...?_pendingSpeed, ...applied};
        _speedFlushTimer ??= Timer(
          const Duration(seconds: 1) - elapsed,
          () {
            _speedFlushTimer = null;
            if (!mounted) return;
            final pending = _pendingSpeed;
            _pendingSpeed = null;
            _lastSpeedUpdate = DateTime.now();
            if (pending != null) state = {...state, ...pending};
          },
        );
      },
      onError: (e) {
        debugPrint('[Speed] error: $e');
      },
    );
    debugPrint('[Speed] 开始监听, interval=${interval}s');
  }

  /// 重置自动停止计时器
  void _resetAutoStop() {
    _autoStopTimer?.cancel();
    _countdownTimer?.cancel();

    final durationMin = ref.read(speedDurationProvider);
    final totalSeconds = durationMin * 60;

    // 剩余秒数初始化
    ref.read(speedRemainingProvider.notifier).state = totalSeconds;

    // 每秒倒计时
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final remaining = ref.read(speedRemainingProvider);
      if (remaining > 0) {
        ref.read(speedRemainingProvider.notifier).state = remaining - 1;
      } else {
        timer.cancel();
      }
    });

    // 到时自动停止
    _autoStopTimer = Timer(Duration(seconds: totalSeconds), () {
      if (!mounted) return;
      debugPrint('[Speed] $durationMin分钟到时, 自动停止');
      _countdownTimer?.cancel();
      ref.read(speedRemainingProvider.notifier).state = 0;
      ref.read(speedPausedProvider.notifier).state = true;
    });
  }

  void _restart() {
    _connect();
  }

  void _pause() {
    _subscription?.cancel();
    _subscription = null;
    _service?.disconnect();
    _autoStopTimer?.cancel();
    _countdownTimer?.cancel();
    _speedFlushTimer?.cancel();
    _speedFlushTimer = null;
    _pendingSpeed = null;
    if (!mounted) return;
    ref.read(speedRemainingProvider.notifier).state = 0;
    debugPrint('[Speed] paused');
  }

  void _resume() {
    final enabled = ref.read(speedEnabledProvider);
    if (enabled) {
      _connect();
      debugPrint('[Speed] resumed');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _service?.disconnect();
    _autoStopTimer?.cancel();
    _countdownTimer?.cancel();
    _speedFlushTimer?.cancel();
    _pendingSpeed = null;
    super.dispose();
  }
}
