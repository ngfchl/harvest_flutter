import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../download/model/downloader.dart';
import '../../download/model/downloader_speed.dart';
import '../../download/provider/downloader_speed_provider.dart';
import 'torrent_list_status.dart';
import 'torrent_stats_bar.dart';

/// qBittorrent 风格的速度历史曲线：
/// 深色底 + 网格，下载（蓝）/上传（绿）两条面积曲线，
/// 数据源为速度 WS 推送（约每秒一帧），滚动保留最近 N 个采样点。
class SpeedSparkline extends ConsumerStatefulWidget {
  final int downloaderId;
  final Downloader? downloader;
  final double width;
  final double height;
  final int maxSamples;

  const SpeedSparkline({
    super.key,
    required this.downloaderId,
    this.downloader,
    this.width = 110,
    this.height = 18,
    this.maxSamples = 90,
  });

  @override
  ConsumerState<SpeedSparkline> createState() => _SpeedSparklineState();
}

class _SpeedSparklineState extends ConsumerState<SpeedSparkline> {
  static const _minSampleInterval = Duration(milliseconds: 500);
  final List<(int, int)> _samples = [];
  DateTime _lastSampleAt = DateTime.fromMillisecondsSinceEpoch(0);
  ProviderSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = ref.listenManual(downloaderSpeedProvider, (_, next) => _sample(next));
  }

  @override
  void dispose() {
    _sub?.close();
    super.dispose();
  }

  void _sample(Map<String, DownloaderSpeedData> speedMap) {
    final info = resolveDownloaderLiveInfo(speedMap, widget.downloaderId, downloader: widget.downloader);
    if (info == null) return;
    final now = DateTime.now();
    if (_samples.isNotEmpty && now.difference(_lastSampleAt) < _minSampleInterval) return;
    _lastSampleAt = now;
    _samples.add((info.downloadSpeed, info.uploadSpeed));
    while (_samples.length > widget.maxSamples) {
      _samples.removeAt(0);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final chart = CustomPaint(
      painter: _SpeedSparklinePainter(samples: _samples),
      child: SizedBox(width: widget.width, height: widget.height),
    );
    return Tooltip(
      tooltip: (_) => const Text('速度曲线（蓝：下载 / 绿：上传）'),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: cs.mutedForeground.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: cs.border, width: 0.5),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(4), child: chart),
      ),
    );
  }
}

class _SpeedSparklinePainter extends CustomPainter {
  final List<(int, int)> samples;

  const _SpeedSparklinePainter({required this.samples});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 0.5;
    for (var i = 1; i <= 2; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (samples.length < 2) return;

    var maxValue = 1;
    for (final (down, up) in samples) {
      maxValue = max(maxValue, max(down, up));
    }

    final step = size.width / (samples.length - 1);
    _paintSeries(canvas, size, step, maxValue, (s) => s.$1, colorDownloading);
    _paintSeries(canvas, size, step, maxValue, (s) => s.$2, colorSeeding);
  }

  void _paintSeries(
    Canvas canvas,
    Size size,
    double step,
    int maxValue,
    int Function((int, int)) pick,
    Color color,
  ) {
    final fill = Path();
    final line = Path();
    for (var i = 0; i < samples.length; i++) {
      final value = pick(samples[i]);
      final x = i * step;
      final y = size.height - (value / maxValue).clamp(0.0, 1.0) * (size.height - 2) - 1;
      if (i == 0) {
        fill.moveTo(x, size.height);
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
      fill.lineTo(x, y);
    }
    fill.lineTo(size.width, size.height);
    fill.close();

    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.25));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_SpeedSparklinePainter oldDelegate) {
    // 仅在样本数或最新采样值变化时复绘，避免父级重建带来的无效重绘
    if (oldDelegate.samples.length != samples.length) return true;
    if (samples.isEmpty) return false;
    return oldDelegate.samples.last != samples.last;
  }
}
