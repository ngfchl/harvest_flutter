import 'dart:convert';

import 'package:harvest/modules/search/model/search_history_batch.dart';
import 'package:harvest/modules/search/model/search_torrent_info.dart';

import '../model/ai_models.dart';

/// AI 流式问答服务平台分发入口：
/// - 原生平台(iOS/Android/macOS/Windows/Linux)走 dart:io HttpClient 实现
/// - Web 平台走 fetch + ReadableStream 真流式实现
///
/// 取消订阅（或调用 [AiStreamService.abort]）会断开连接，
/// 后端检测到客户端断开后同步取消生成。
export 'ai_stream_service_io.dart'
    if (dart.library.js_interop) 'ai_stream_service_web.dart'
    show AiStreamService;

/// 搜索推荐分组（search_recommend 事件）：种子按 最佳/4K/1080P/720P/其他 分组。
class AiSearchRecommend {
  final String keyword;

  /// 分组列表，保持后端排序（最佳在前）。
  final List<MapEntry<String, List<SearchTorrentInfo>>> groups;

  const AiSearchRecommend({required this.keyword, required this.groups});

  factory AiSearchRecommend.fromJson(Map<String, dynamic> json) {
    final raw = json['groups'];
    final groups = <MapEntry<String, List<SearchTorrentInfo>>>[];
    if (raw is Map) {
      raw.forEach((k, v) {
        final list = (v as List? ?? const [])
            .whereType<Map>()
            .map((e) {
              // 推荐条目字段为 site（站点名），补齐为模型的 site_id
              final map = Map<String, dynamic>.from(e);
              if ((map['site_id'] == null || map['site_id'] == '') && map['site'] != null) {
                map['site_id'] = map['site'];
              }
              return SearchTorrentInfo.fromJson(map);
            })
            .toList();
        if (list.isNotEmpty) groups.add(MapEntry(k.toString(), list));
      });
    }
    return AiSearchRecommend(keyword: json['keyword']?.toString() ?? '', groups: groups);
  }
}

/// AI 流式问答 SSE 事件类型。
enum AiStreamEventKind { delta, siteSearch, searchRecommend, done, error }

/// 单个 AI 流式问答事件。
class AiStreamEvent {
  final AiStreamEventKind kind;

  /// delta：增量文本。
  final String content;

  /// done：完整结果（text/context/用量）。
  final AiChatResult? result;

  /// error：失败原因。
  final String message;

  /// site_search：单站点搜索结果。
  final SearchHistorySite? site;

  /// search_recommend：搜索推荐分组。
  final AiSearchRecommend? recommend;

  const AiStreamEvent.delta(this.content)
      : kind = AiStreamEventKind.delta,
        result = null,
        message = '',
        site = null,
        recommend = null;

  const AiStreamEvent.siteSearch(this.site)
      : kind = AiStreamEventKind.siteSearch,
        content = '',
        result = null,
        message = '',
        recommend = null;

  const AiStreamEvent.searchRecommend(this.recommend)
      : kind = AiStreamEventKind.searchRecommend,
        content = '',
        result = null,
        message = '',
        site = null;

  const AiStreamEvent.done(this.result)
      : kind = AiStreamEventKind.done,
        content = '',
        message = '',
        site = null,
        recommend = null;

  const AiStreamEvent.error(this.message)
      : kind = AiStreamEventKind.error,
        content = '',
        result = null,
        site = null,
        recommend = null;
}

/// 解析单个 SSE 事件块（`event:` 行 + `data:` 行，块之间以空行分隔）。
AiStreamEvent? parseAiStreamBlock(String block) {
  String? event;
  String? data;
  for (final rawLine in block.split('\n')) {
    final line = rawLine.trim();
    if (line.startsWith('event:')) {
      event = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      data = line.substring(5).trim();
    }
  }
  if ((event == null || event.isEmpty) && (data == null || data.isEmpty)) {
    return null;
  }
  Map<String, dynamic>? json;
  if (data != null && data.isNotEmpty) {
    try {
      json = jsonDecode(data) as Map<String, dynamic>;
    } catch (_) {
      json = null;
    }
  }
  switch (event) {
    case 'delta':
      return AiStreamEvent.delta(json?['content']?.toString() ?? '');
    case 'site_search':
      return AiStreamEvent.siteSearch(SearchHistorySite.fromJson(json ?? const {}));
    case 'search_recommend':
      return AiStreamEvent.searchRecommend(AiSearchRecommend.fromJson(json ?? const {}));
    case 'done':
      return AiStreamEvent.done(json == null ? null : AiChatResult.fromJson(json));
    case 'error':
      return AiStreamEvent.error(json?['message']?.toString() ?? '未知错误');
    default:
      return null;
  }
  }
