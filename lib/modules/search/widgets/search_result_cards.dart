import 'package:cached_network_image/cached_network_image.dart';
import 'package:harvest/core/utils/utils.dart';
import 'package:harvest/modules/search/model/search_torrent_info.dart';
import 'package:harvest/widgets/browser_page.dart';
import 'package:harvest/modules/news/douban/model/search_result.dart';
import 'package:harvest/modules/news/douban/widgets/douban_detail_sheet.dart';
import 'package:harvest/modules/news/tmdb/model/media_item.dart';
import 'package:harvest/modules/news/tmdb/service/tmdb_service.dart';
import 'package:harvest/modules/news/tmdb/widgets/tmdb_detail_sheet.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

// ═══════════════════════════════════════════════
// 影视/种子搜索结果卡片（搜索页与 AI 助手共用）
// ═══════════════════════════════════════════════

/// TMDB 结果行：海报 + 标题 + 日期/评分/类型，点击打开详情。
Widget buildTmdbTile(BuildContext context, MediaItem item, {VoidCallback? onSearchResource}) {
  final posterUrl = TmdbService.imageUrl(item.posterPath, size: 'w92');
  return buildSearchResultTile(
    context,
    leading: buildPosterWithBadge(context, imageUrl: posterUrl, source: 'TMDB', color: Colors.blue),
    title: item.title,
    subtitle: _tmdbSubtitle(context, item),
    trailing: IconButton.ghost(
      icon: Icon(LucideIcons.search, size: 16, color: Theme.of(context).colorScheme.primary),
      onPressed: onSearchResource,
    ),
    onTap: () => openTmdbDetail(context, item),
  );
}

/// 豆瓣结果行：海报 + 标题 + 年份/评分/类型/可播放，点击打开详情。
Widget buildDoubanTile(BuildContext context, DoubanSearchResult item, {VoidCallback? onSearchResource}) {
  final target = item.target;
  final hasRating = target.rating.value > 0;
  final ratingText = hasRating ? target.rating.value.toStringAsFixed(1) : '';
  final subjectId = target.id.isNotEmpty ? target.id : item.targetId;
  final isTv = item.targetType == 'tv';

  final subtitle = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          if (target.year.isNotEmpty)
            Text(
              target.year,
              style: Theme.of(context).typography.xSmall.copyWith(color: Theme.of(context).colorScheme.mutedForeground),
            ),
          if (ratingText.isNotEmpty) ...[
            const SizedBox(width: 6),
            Icon(LucideIcons.star, size: 11, color: Colors.amber),
            const SizedBox(width: 2),
            Text(
              ratingText,
              style: Theme.of(context).typography.xSmall.copyWith(
                    color: Theme.of(context).colorScheme.mutedForeground,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
          if (item.typeName.isNotEmpty) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
              decoration: BoxDecoration(
                color: (isTv ? Colors.purple : Colors.blue).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                item.typeName,
                style: TextStyle(
                  fontSize: 9,
                  color: isTv ? Colors.purple : Colors.blue,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (target.hasLinewatch) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(2),
              ),
              child: const Text(
                '可播放',
                style: TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
      if (target.cardSubtitle.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(
          target.cardSubtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).typography.xSmall.copyWith(
                color: Theme.of(context).colorScheme.mutedForeground.withValues(alpha: 0.6),
                fontSize: 10,
              ),
        ),
      ],
      if (!hasRating && target.nullRatingReason.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            target.nullRatingReason,
            style: Theme.of(context).typography.xSmall.copyWith(
                  color: Theme.of(context).colorScheme.mutedForeground.withValues(alpha: 0.4),
                  fontSize: 10,
                  fontStyle: FontStyle.italic,
                ),
          ),
        ),
    ],
  );

  return buildSearchResultTile(
    context,
    leading: buildPosterWithBadge(
      context,
      imageUrl: target.coverUrl,
      source: '豆瓣',
      color: Colors.green,
      headers: const {'Referer': 'https://movie.douban.com/'},
    ),
    title: target.title,
    subtitle: subtitle,
    trailing: IconButton.ghost(
      icon: Icon(LucideIcons.search, size: 16, color: Theme.of(context).colorScheme.primary),
      onPressed: onSearchResource,
    ),
    onTap: subjectId.isNotEmpty ? () => openDoubanDetail(context, subjectId) : null,
  );
}

Widget _tmdbSubtitle(BuildContext context, MediaItem item) {
  return Row(
    children: [
      if (item.releaseDate.isNotEmpty)
        Text(
          item.releaseDate,
          style: Theme.of(context).typography.xSmall.copyWith(color: Theme.of(context).colorScheme.mutedForeground),
        ),
      if (item.voteAverage != null && item.voteAverage! > 0) ...[
        const SizedBox(width: 6),
        Icon(LucideIcons.star, size: 12, color: Colors.amber),
        const SizedBox(width: 2),
        Text(
          item.voteAverage!.toStringAsFixed(1),
          style: Theme.of(context).typography.xSmall.copyWith(color: Theme.of(context).colorScheme.mutedForeground),
        ),
      ],
      if (item.mediaType.isNotEmpty) ...[
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
          decoration: BoxDecoration(
            color: (item.mediaType == 'movie' ? Colors.blue : Colors.purple).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Text(
            item.mediaType == 'movie' ? '电影' : '剧集',
            style: TextStyle(
              fontSize: 9,
              color: item.mediaType == 'movie' ? Colors.blue : Colors.purple,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ],
  );
}

/// 种子结果卡片：点击 [onTap]（搜索页为下载选器，AI 助手为打开详情页）。
Widget buildTorrentCard(
  BuildContext context,
  SearchTorrentInfo item, {
  VoidCallback? onTap,
  String? siteCookie,
  String? siteLocalStorage,
  String? siteUserAgent,
  String? siteId,
}) {
  final cs = Theme.of(context).colorScheme;
  final typo = Theme.of(context).typography;
  final (displayTitle, displaySubtitle) = torrentDisplayTitles(item);

  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    onLongPress: () => BrowserPage.open(
      context,
      url: item.detailUrl,
      title: item.title,
      cookie: siteCookie,
      localStorage: siteLocalStorage,
      userAgent: siteUserAgent,
      siteId: siteId ?? item.siteId,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: typo.small.copyWith(color: cs.foreground, fontWeight: FontWeight.w600),
                ),
                if (displaySubtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    displaySubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typo.xSmall.copyWith(color: cs.mutedForeground.withValues(alpha: 0.6), fontSize: 10),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      formatBytes(item.size),
                      style: typo.xSmall.copyWith(fontWeight: FontWeight.w600, color: cs.foreground),
                    ),
                    buildSeedRow(item),
                    infoBadge(item.siteId, cs.primary),
                    if (item.category.isNotEmpty && item.category != '无分类')
                      infoBadge(categoryLabel(item.category), cs.mutedForeground),
                    if (!item.hr) infoBadge('HR', Colors.orange),
                    if (item.saleStatus.isNotEmpty && item.saleStatus != '无优惠')
                      infoBadge(item.saleStatus, Colors.green),
                    if (item.published.isNotEmpty) buildPublishedTimeText(item.published, cs),
                  ],
                ),
              ],
            ),
          ),
          IconButton.ghost(
            icon: Icon(LucideIcons.download, size: 16, color: cs.primary),
            onPressed: onTap,
          ),
        ],
      ),
    ),
  );
}

Widget buildSearchResultTile(
  BuildContext context, {
  required Widget leading,
  required String title,
  required Widget subtitle,
  required Widget trailing,
  required VoidCallback? onTap,
}) {
  final typo = Theme.of(context).typography;
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typo.small.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  subtitle,
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    ),
  );
}

Widget buildPosterWithBadge(
  BuildContext context, {
  required String imageUrl,
  required String source,
  required Color color,
  Map<String, String>? headers,
}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: SizedBox(
      width: 46,
      height: 69,
      child: Stack(
        children: [
          Positioned.fill(
            child: imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    httpHeaders: headers,
                    placeholder: (_, _) => const Center(
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 1.5)),
                    ),
                    errorWidget: (_, _, _) => _posterPh(context),
                  )
                : _posterPh(context),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.85),
                borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(3)),
              ),
              child: Text(
                source,
                style: const TextStyle(fontSize: 7.5, color: Colors.white, fontWeight: FontWeight.w700, height: 1),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _posterPh(BuildContext ctx) => Container(
      color: Theme.of(ctx).colorScheme.muted,
      child: Center(
        child: Icon(LucideIcons.film, size: 20, color: Theme.of(ctx).colorScheme.mutedForeground.withValues(alpha: 0.3)),
      ),
    );

Widget infoBadge(String text, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(3)),
    child: Text(
      text,
      style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w600),
    ),
  );
}

Widget buildSeedRow(SearchTorrentInfo item) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(LucideIcons.arrowUp, size: 10, color: Colors.green),
      const SizedBox(width: 1),
      Text(
        '${item.seeders}',
        style: const TextStyle(fontSize: 10, color: Colors.green, fontWeight: FontWeight.w600),
      ),
      const SizedBox(width: 4),
      const Icon(LucideIcons.arrowDown, size: 10, color: Colors.red),
      const SizedBox(width: 1),
      Text(
        '${item.leechers}',
        style: const TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.w600),
      ),
      const SizedBox(width: 4),
      Icon(LucideIcons.check, size: 10, color: Colors.gray.shade500),
      const SizedBox(width: 1),
      Text(
        '${item.completers}',
        style: TextStyle(fontSize: 10, color: Colors.gray.shade500, fontWeight: FontWeight.w600),
      ),
    ],
  );
}

Widget buildPublishedTimeText(String value, ColorScheme cs) {
  final parsed = parseFlexibleLocalDateTime(value);
  final label = parsed == null ? value : formatRelativePublishedTime(parsed);
  final tooltip = parsed == null ? value : formatDateTimeSecond(parsed.toLocal());

  return Tooltip(
    tooltip: (context) => Text(tooltip),
    child: Text(label, style: TextStyle(fontSize: 10, color: cs.mutedForeground.withValues(alpha: 0.5))),
  );
}

String formatRelativePublishedTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 60) return '${diff.inMinutes.clamp(1, 59)} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 30) return '${diff.inDays} 天前';
  return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';
}

int cjkCount(String text) {
  return text.runes.where((r) => (r >= 0x4E00 && r <= 0x9FFF) || (r >= 0x3400 && r <= 0x4DBF)).length;
}

/// 中文多的那条做主标题，副标题固定用另一条。
(String, String) torrentDisplayTitles(SearchTorrentInfo item) {
  final title = item.title.trim();
  final subtitle = item.subtitle.trim();
  if (title.isEmpty) return (subtitle, '');
  if (subtitle.isEmpty) return (title, '');
  if (cjkCount(subtitle) > cjkCount(title)) return (subtitle, title);
  return (title, subtitle);
}

String categoryLabel(String c) {
  switch (c) {
    case 'movies':
      return '电影';
    case 'tv':
      return '剧集';
    case 'anime':
      return '动漫';
    case 'music':
      return '音乐';
    case 'software':
      return '软件';
    case 'games':
      return '游戏';
    case 'ebook':
      return '电子书';
    default:
      return c;
  }
}

/// AI 搜索推荐分组卡片：按 最佳/4K/1080P/720P/其他 分组渲染（search_recommend 事件），
/// 整卡限高滚动，点击行为与资源搜索页保持一致。
/// AI 搜索推荐分组卡片：按 最佳/4K/1080P/720P/其他 分组渲染（search_recommend 事件），
/// 每条种子以完整列表项卡片展示并在左上角打上分组徽章；整卡限高滚动。
class AiTorrentGroupCard extends StatelessWidget {
  final List<MapEntry<String, List<SearchTorrentInfo>>> groups;

  /// 点击种子卡片右侧下载按钮时回调。
  final ValueChanged<SearchTorrentInfo>? onTorrentTap;

  /// 自定义条目渲染（调用方可复用带站点上下文的列表项卡片）。
  final Widget Function(BuildContext context, SearchTorrentInfo item)? itemBuilder;

  const AiTorrentGroupCard({super.key, required this.groups, this.onTorrentTap, this.itemBuilder});

  @override
  Widget build(BuildContext context) {
    Widget entry(BuildContext context, SearchTorrentInfo item, String groupKey) {
      final cs = Theme.of(context).colorScheme;
      final base = itemBuilder?.call(context, item) ??
          buildTorrentCard(
            context,
            item,
            onTap: onTorrentTap == null
                ? () => BrowserPage.open(context, url: item.detailUrl, title: item.title)
                : () => onTorrentTap!(item),
          );
      return Stack(
        children: [
          base,
          Positioned(
            left: 8,
            top: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: cs.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                groupKey,
                style: TextStyle(fontSize: 9, color: cs.primary, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      );
    }

    // 按后端顺序平铺推荐种子，跨分组按详情链接去重
    final merged = <MapEntry<String, SearchTorrentInfo>>[];
    final seen = <String>{};
    for (final group in groups) {
      for (final item in group.value) {
        final key = item.detailUrl.isNotEmpty ? item.detailUrl : item.title;
        if (!seen.add(key)) continue;
        merged.add(MapEntry(group.key, item));
      }
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in merged) entry(context, e.value, e.key),
          ],
        ),
      ),
    );
  }
}

/// AI 助手嵌入的影视列表卡片（TMDB + 豆瓣）。
class AiMediaListCard extends StatelessWidget {
  final List<MediaItem> tmdb;
  final List<DoubanSearchResult> douban;

  /// 点击影视卡片的搜索按钮时回调（传入标题）。
  final ValueChanged<String>? onSearchResource;

  const AiMediaListCard({super.key, required this.tmdb, required this.douban, this.onSearchResource});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in tmdb.take(6))
              buildTmdbTile(context, item, onSearchResource: onSearchResource == null ? null : () => onSearchResource!(item.title)),
            for (final item in douban.take(6))
              buildDoubanTile(context, item, onSearchResource: onSearchResource == null ? null : () => onSearchResource!(item.target.title)),
          ],
        ),
      ),
    );
  }
}

/// AI 助手嵌入的种子列表卡片：合并全部站点结果、按做种数降序排列，
/// 默认隐藏 0 做种种子（可切换显示）。点击行为与资源搜索页保持一致
/// （点击打开下载器列表，长按打开种子详情页）。
class AiTorrentListCard extends StatefulWidget {
  final List<SearchTorrentInfo> items;

  /// 点击种子卡片右侧下载按钮时回调。
  final ValueChanged<SearchTorrentInfo>? onTorrentTap;

  /// 自定义条目渲染（调用方可复用带站点上下文的列表项卡片）。
  final Widget Function(BuildContext context, SearchTorrentInfo item)? itemBuilder;

  const AiTorrentListCard({
    super.key,
    required this.items,
    this.onTorrentTap,
    this.itemBuilder,
  });

  @override
  State<AiTorrentListCard> createState() => _AiTorrentListCardState();
}

class _AiTorrentListCardState extends State<AiTorrentListCard> {
  bool _showZeroSeeders = false;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final zeroCount = widget.items.where((t) => t.seeders <= 0).length;
    final visible = _showZeroSeeders
        ? widget.items
        : widget.items.where((t) => t.seeders > 0).toList();
    Widget entry(BuildContext context, SearchTorrentInfo item) =>
        widget.itemBuilder?.call(context, item) ??
        buildTorrentCard(
          context,
          item,
          onTap: widget.onTorrentTap == null
              ? () => BrowserPage.open(context, url: item.detailUrl, title: item.title)
              : () => widget.onTorrentTap!(item),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedRotation(
                turns: _expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 150),
                child: Icon(LucideIcons.chevronDown, size: 14, color: cs.primary),
              ),
              const SizedBox(width: 4),
              Text(
                '${widget.items.length} 条种子${zeroCount > 0 ? '（含 $zeroCount 条 0 做种）' : ''}',
                style: TextStyle(fontSize: 12, color: cs.primary),
              ),
            ],
          ),
        ),
        if (_expanded) ...[
          const SizedBox(height: 4),
          if (zeroCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _showZeroSeeders = !_showZeroSeeders),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showZeroSeeders ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: 12,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _showZeroSeeders ? '隐藏 0 做种种子' : '显示 $zeroCount 条 0 做种种子',
                      style: TextStyle(fontSize: 11, color: cs.primary),
                    ),
                  ],
                ),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  for (final item in visible) entry(context, item),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
