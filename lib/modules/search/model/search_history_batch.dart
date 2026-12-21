import 'search_torrent_info.dart';

String _str(dynamic v) => v?.toString() ?? '';

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}

/// 搜索历史中的单站点结果分块（与 SSE 的 site_search 事件同构）。
class SearchHistorySite {
  final String site;
  final bool succeed;
  final String error;
  final int count;
  final List<SearchTorrentInfo> torrents;

  const SearchHistorySite({
    required this.site,
    required this.succeed,
    required this.error,
    required this.count,
    required this.torrents,
  });

  factory SearchHistorySite.fromJson(Map<String, dynamic> json) {
    final torrents = json['torrents'];
    return SearchHistorySite(
      site: _str(json['site']),
      succeed: json['succeed'] == true || json['succeed'] == 1,
      error: _str(json['error']),
      count: _int(json['count']),
      torrents: torrents is List
          ? torrents
              .whereType<Map>()
              .map((e) => SearchTorrentInfo.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

/// 搜索历史批次（search_history 表，一次搜索批次一条记录）。
class SearchHistoryBatch {
  final int id;
  final String createdAt;
  final String keyword;
  final int totalSites;
  final int succeedSites;
  final List<SearchHistorySite> sites;

  const SearchHistoryBatch({
    required this.id,
    required this.createdAt,
    required this.keyword,
    required this.totalSites,
    required this.succeedSites,
    required this.sites,
  });

  factory SearchHistoryBatch.fromJson(Map<String, dynamic> json) {
    final sites = json['sites'];
    return SearchHistoryBatch(
      id: _int(json['id']),
      createdAt: _str(json['created_at']),
      keyword: _str(json['keyword']),
      totalSites: _int(json['total_sites']),
      succeedSites: _int(json['succeed_sites']),
      sites: sites is List
          ? sites
              .whereType<Map>()
              .map((e) => SearchHistorySite.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}
