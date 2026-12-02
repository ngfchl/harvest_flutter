import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:harvest/core/utils/feedback/toast.dart';
import 'package:harvest/core/utils/utils.dart';
import 'package:harvest/modules/download/model/downloader.dart';
import 'package:harvest/modules/download/provider/downloader_provider.dart';
import 'package:harvest/modules/download/service/downloader_service.dart';
import 'package:harvest/widgets/app_dialog.dart';
import 'package:harvest/widgets/app_sheet.dart';
import 'package:harvest/widgets/shad_text_field.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

/// 打开 Tracker 域名批量替换面板。
///
/// [fixedDownloaderId] 非空时(下载器种子列表页)不显示下载器勾选列表,
/// 直接作用于当前下载器。
void showTrackerDomainReplaceSheet(BuildContext context, {int? fixedDownloaderId}) {
  showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => TrackerDomainReplaceSheet(fixedDownloaderId: fixedDownloaderId),
  );
}

class TrackerDomainReplaceSheet extends ConsumerStatefulWidget {
  final int? fixedDownloaderId;

  const TrackerDomainReplaceSheet({super.key, this.fixedDownloaderId});

  @override
  ConsumerState<TrackerDomainReplaceSheet> createState() => _TrackerDomainReplaceSheetState();
}

class _TrackerDomainReplaceSheetState extends ConsumerState<TrackerDomainReplaceSheet> {
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _newFocus = FocusNode();
  Set<int>? _selectedIds;
  bool _submitting = false;
  Map<String, dynamic>? _task;
  String? _error;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _newFocus.dispose();
    super.dispose();
  }

  List<Downloader> get _downloaders =>
      (ref.read(downloaderListProvider).value ?? const <Downloader>[]).toList();

  /// 勾选集合(null 表示默认全选)
  Set<int> get _effectiveSelected {
    final all = _downloaders.map((d) => d.id).toSet();
    return _selectedIds ?? all;
  }

  void _toggle(int id) {
    final selected = Set<int>.of(_effectiveSelected);
    if (!selected.remove(id)) selected.add(id);
    setState(() => _selectedIds = selected);
  }

  void _toggleAll() {
    final all = _downloaders.map((d) => d.id).toSet();
    final allSelected = _effectiveSelected.length == all.length && all.isNotEmpty;
    setState(() => _selectedIds = allSelected ? <int>{} : Set<int>.of(all));
  }

  String get _scopeText {
    if (widget.fixedDownloaderId != null) return '当前下载器';
    final count = _effectiveSelected.length;
    return count == 0 ? '全部下载器' : '$count 个选中下载器';
  }

  void _requestSubmit() {
    final oldDomain = _oldCtrl.text.trim();
    final newDomain = _newCtrl.text.trim();
    if (oldDomain.isEmpty || newDomain.isEmpty || _submitting) return;

    appShowDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('确认替换 Tracker 域名?'),
          content: Text(
            '将对「$_scopeText」内全部种子的 Tracker 执行域名替换:\n$oldDomain → $newDomain\n\n'
            '仅命中的 Tracker 会被修改,操作不可撤销。',
          ),
          actions: [
            Button.ghost(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            Button.primary(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(_submit(oldDomain, newDomain));
              },
              child: const Text('确认替换'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _submit(String oldDomain, String newDomain) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final fixed = widget.fixedDownloaderId;
      final result = await DownloaderService.replaceTrackerDomain(
        oldDomain: oldDomain,
        newDomain: newDomain,
        downloaderIds: fixed == null ? (_effectiveSelected.isEmpty ? null : _effectiveSelected.toList()) : [fixed],
      );
      if (!mounted) return;
      setState(() {
        _task = result;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      // 同步失败仅参数校验一类(任务创建前的错误),执行失败走通知渠道
      final raw = e is DioException ? (e.message ?? e.error?.toString() ?? e.toString()) : e.toString();
      setState(() {
        _error = _friendlyError(raw);
        _submitting = false;
      });
    }
  }

  static String _friendlyError(String msg) {
    final cleaned = msg
        .replaceFirst(RegExp(r'^下载器操作失败[：:]\s*'), '')
        .replaceFirst(RegExp(r'^DioException.*$'), '请求失败');
    if (cleaned.contains('no route to host')) {
      return '无法访问下载器:网络不可达(no route to host),请检查下载器地址与服务器网络';
    }
    if (cleaned.contains('connection refused')) {
      return '无法连接下载器:连接被拒绝,请确认下载器服务已启动且端口开放';
    }
    if (cleaned.contains('timed out') || cleaned.contains('timeout')) {
      return '操作超时,请检查下载器网络状况';
    }
    if (cleaned.trim().isEmpty) return '操作失败,请重试';
    return cleaned.length > 160 ? '${cleaned.substring(0, 160)}...' : cleaned;
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(LucideIcons.replace, size: 16, color: cs.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '替换 Tracker 域名',
                      style: theme.typography.large.copyWith(color: cs.foreground, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '对选中下载器全部种子的 Tracker 做域名批量替换',
                      style: TextStyle(fontSize: 11.5, color: cs.mutedForeground),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_task != null)
            _buildTaskSubmitted(cs)
          else ...[
            _sectionLabel(cs, '域名替换'),
            ShadTextField(
              controller: _oldCtrl,
              labelText: '旧 Tracker 域名',
              hintText: '如 tracker1.old.com',
              enabled: !_submitting,
              onSubmitted: (_) => _newFocus.requestFocus(),
            ),
            const SizedBox(height: 10),
            ShadTextField(
              controller: _newCtrl,
              focusNode: _newFocus,
              labelText: '新 Tracker 域名',
              hintText: '如 tracker1.new.com',
              enabled: !_submitting,
              onSubmitted: (_) => _requestSubmit(),
            ),
            const SizedBox(height: 14),
            if (widget.fixedDownloaderId == null) ...[
              _buildDownloaderSelect(cs),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.destructive.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cs.destructive.withValues(alpha: 0.3), width: 0.6),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.circleAlert, size: 15, color: cs.destructive),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(fontSize: 12.5, color: cs.destructive, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            _buildSubmitButton(cs),
          ],
        ],
      ),
    );
  }

  /// 分组标签:主色竖条 + 标签 + 可选计数徽章。
  Widget _sectionLabel(ColorScheme cs, String label, {String? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: cs.foreground.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: cs.muted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(trailing, style: TextStyle(fontSize: 10.5, color: cs.mutedForeground)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDownloaderSelect(ColorScheme cs) {
    final downloaders = _downloaders;
    final all = downloaders.map((d) => d.id).toSet();
    final selected = _effectiveSelected;
    final allSelected = all.isNotEmpty && selected.length == all.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(cs, '适用下载器', trailing: '${selected.length}/${all.length}'),
        Container(
          decoration: BoxDecoration(
            color: cs.muted.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.border.withValues(alpha: 0.5), width: 0.6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SelectRow(
                checked: allSelected,
                onTap: _submitting ? null : _toggleAll,
                label: downloaders.isEmpty ? '暂无下载器' : '全选 / 取消全选',
                emphasized: true,
              ),
              if (downloaders.isNotEmpty) const Divider(height: 1, indent: 12, endIndent: 12),
              if (downloaders.isEmpty)
                const SizedBox.shrink()
              else
                SizedBox(
                  height: min(downloaders.length, 10) * 46.0,
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(4),
                    itemCount: downloaders.length,
                    separatorBuilder: (_, _) => const SizedBox.shrink(),
                    itemBuilder: (context, i) {
                      final d = downloaders[i];
                      final isQb = d.isQb;
                      return _SelectRow(
                        checked: selected.contains(d.id),
                        onTap: _submitting ? null : () => _toggle(d.id),
                        label: d.name,
                        typeLabel: isQb ? 'QB' : 'TR',
                        typeColor: isQb ? cs.primary : const Color(0xFFF97316),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _onSubmitTap() {
    if (_submitting) return;
    if (_oldCtrl.text.trim().isEmpty) {
      Toast.warning('请输入旧 Tracker 域名');
      return;
    }
    if (_newCtrl.text.trim().isEmpty) {
      Toast.warning('请输入新 Tracker 域名');
      _newFocus.requestFocus();
      return;
    }
    _requestSubmit();
  }

  Widget _buildSubmitButton(ColorScheme cs) {
    if (_submitting) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(
            '正在提交任务…',
            style: TextStyle(fontSize: 13, color: cs.mutedForeground),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: Button.ghost(
            onPressed: () => closeAppSheet(context),
            alignment: Alignment.center,
            child: const Text('取消'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Button.primary(
            onPressed: _onSubmitTap,
            alignment: Alignment.center,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(LucideIcons.send, size: 14),
                SizedBox(width: 6),
                Text('提交'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskSubmitted(ColorScheme cs) {
    final taskId = _task?['task_id']?.toString() ?? '';
    final oldDomain = _oldCtrl.text.trim();
    final newDomain = _newCtrl.text.trim();
    return Column(
      children: [
        Center(
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.circleCheck, size: 22, color: cs.primary),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            '任务已提交',
            style: TextStyle(fontSize: 15, color: cs.foreground, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 2),
        Center(
          child: Text(
            '任务正在后台执行,完成后自动推送结果通知',
            style: TextStyle(fontSize: 12, color: cs.mutedForeground),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.muted.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.border.withValues(alpha: 0.5), width: 0.6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (taskId.isNotEmpty) ...[
                Row(
                  children: [
                    Text(
                      '任务 ID',
                      style: TextStyle(fontSize: 11.5, color: cs.mutedForeground),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: taskId));
                        Toast.success('已复制任务 ID');
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(LucideIcons.copy, size: 13, color: cs.mutedForeground),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  taskId,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.foreground,
                    fontFamily: 'monospace',
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text(
                '域名替换:$oldDomain → $newDomain',
                style: TextStyle(fontSize: 12.5, color: cs.foreground),
              ),
              const SizedBox(height: 4),
              Text(
                '作用范围:$_scopeText',
                style: TextStyle(fontSize: 12.5, color: cs.foreground.withValues(alpha: 0.85)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.primary.withValues(alpha: 0.2), width: 0.6),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(LucideIcons.bell, size: 14, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '替换结果(含逐下载器明细)将通过通知渠道推送,种子较多时约需 1~2 分钟。',
                  style: TextStyle(fontSize: 12, color: cs.foreground.withValues(alpha: 0.8)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Button.primary(
          onPressed: () => closeAppSheet(context),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('完成'),
          ),
        ),
      ],
    );
  }
}

class _SelectRow extends StatelessWidget {
  final bool checked;
  final VoidCallback? onTap;
  final String label;
  final String? typeLabel;
  final Color? typeColor;
  final bool emphasized;

  const _SelectRow({
    required this.checked,
    required this.onTap,
    required this.label,
    this.typeLabel,
    this.typeColor,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: checked ? cs.primary.withValues(alpha: 0.07) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: checked ? cs.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(4.5),
                  border: Border.all(
                    color: checked ? cs.primary : cs.mutedForeground.withValues(alpha: 0.5),
                    width: 1.2,
                  ),
                ),
                child: checked
                    ? Icon(LucideIcons.check, size: 11, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.foreground.withValues(alpha: emphasized ? 0.95 : 0.88),
                    fontWeight: emphasized ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (typeLabel != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: (typeColor ?? cs.primary).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    typeLabel!,
                    style: TextStyle(
                      fontSize: 10,
                      color: typeColor ?? cs.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
