import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  Set<int>? _selectedIds;
  bool _submitting = false;
  Map<String, dynamic>? _result;
  String? _error;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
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
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: cs.background,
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
        _result = result;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _errorText(e);
        _submitting = false;
      });
    }
  }

  static String _errorText(Object e) {
    final msg = e.toString().replaceFirst(RegExp(r'^[A-Za-z]+Exception:?\s*'), '');
    return msg.length > 160 ? '${msg.substring(0, 160)}...' : msg;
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
              Icon(LucideIcons.replace, size: 16, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '替换 Tracker 域名',
                  style: theme.typography.large.copyWith(color: cs.foreground, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_result != null)
            _buildResult(cs)
          else ...[
            ShadTextField(
              controller: _oldCtrl,
              labelText: '旧 Tracker 域名',
              hintText: '如 tracker1.old.com',
              enabled: !_submitting,
              onSubmitted: (_) => _newCtrl.requestFocus(),
            ),
            const SizedBox(height: 10),
            ShadTextField(
              controller: _newCtrl,
              labelText: '新 Tracker 域名',
              hintText: '如 tracker1.new.com',
              enabled: !_submitting,
              onSubmitted: (_) => _requestSubmit(),
            ),
            const SizedBox(height: 12),
            if (widget.fixedDownloaderId == null) ...[
              _buildDownloaderSelect(cs),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.destructive.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: cs.destructive.withValues(alpha: 0.35), width: 0.6),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.alertCircle, size: 14, color: cs.destructive),
                    const SizedBox(width: 6),
                    Expanded(child: Text(_error!, style: TextStyle(fontSize: 12.5, color: cs.destructive))),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            _buildSubmitButton(cs),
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

    return Container(
      decoration: BoxDecoration(
        color: cs.muted.withValues(alpha: 0.18),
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
            sub: downloaders.isEmpty ? null : '当前 ${selected.length}/${all.length} 已勾选',
          ),
          const Divider(height: 1),
          if (downloaders.isEmpty)
            const SizedBox.shrink()
          else
            SizedBox(
              height: min(downloaders.length, 10) * 44.0,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: downloaders.length,
                separatorBuilder: (_, __) => const SizedBox.shrink(),
                itemBuilder: (context, i) {
                  final d = downloaders[i];
                  return _SelectRow(
                    checked: selected.contains(d.id),
                    onTap: _submitting ? null : () => _toggle(d.id),
                    label: d.name,
                    sub: d.isQb ? 'qBittorrent' : d.isTr ? 'Transmission' : d.category,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton(ColorScheme cs) {
    final canSubmit =
        _oldCtrl.text.trim().isNotEmpty && _newCtrl.text.trim().isNotEmpty && !_submitting;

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
            '正在替换,种子较多时耗时较长,请勿关闭…',
            style: TextStyle(fontSize: 13, color: cs.mutedForeground),
          ),
        ],
      );
    }

    return Button.primary(
      onPressed: canSubmit ? _requestSubmit : null,
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Text('开始替换'),
      ),
    );
  }

  Widget _buildResult(ColorScheme cs) {
    final result = _result!;
    final total = (result['total_replaced'] as num?)?.toInt() ?? 0;
    final details = (result['downloaders'] as List?) ?? const [];

    return Column(
      children: [
        Row(
          children: [
            Icon(LucideIcons.checkCircle2, size: 16, color: cs.primary),
            const SizedBox(width: 6),
            Text(
              '已替换 $total 个种子',
              style: TextStyle(fontSize: 14, color: cs.foreground, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 10),
          ...details.map((item) {
            final map = Map<String, dynamic>.from(item as Map);
            final name = (map['name'] ?? map['downloader_id']?.toString() ?? '下载器').toString();
            final error = map['error']?.toString();
            final replaced = (map['replaced'] as num?)?.toInt();
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: cs.foreground.withValues(alpha: 0.85)),
                    ),
                  ),
                  if (error != null)
                    Text(
                      '失败: $error',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: cs.destructive),
                    )
                  else
                    Text(
                      '替换 ${replaced ?? 0} 个',
                      style: TextStyle(fontSize: 12, color: cs.primary, fontWeight: FontWeight.w500),
                    ),
                ],
              ),
            );
          }),
        ],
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
  final String? sub;

  const _SelectRow({
    required this.checked,
    required this.onTap,
    required this.label,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: checked ? cs.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: checked ? cs.primary : cs.mutedForeground.withValues(alpha: 0.5),
                  width: 1.2,
                ),
              ),
              child: checked ? Icon(LucideIcons.check, size: 11, color: Colors.white) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: cs.foreground.withValues(alpha: 0.88),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (sub != null)
              Text(
                sub!,
                maxLines: 1,
                style: TextStyle(fontSize: 11.5, color: cs.mutedForeground),
              ),
          ],
        ),
      ),
    );
  }
}
