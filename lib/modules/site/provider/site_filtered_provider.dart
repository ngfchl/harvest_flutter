import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../model/site_config.dart';
import '../model/site_info.dart';
import '../utils/site_level_milestone.dart';
import '../../dashboard/provider/dashboard_provider.dart';
import '../../models/kv/kv.dart';
import 'site_filter_state.dart';
import 'site_provider.dart';

part 'site_filtered_provider.g.dart';

final siteFilterStateProvider = ChangeNotifierProvider(
  (_) => SiteFilterState(),
);

@riverpod
List<String> availableTags(Ref ref) {
  final sites = ref.watch(siteInfoListProvider).value ?? [];
  return sites.expand((s) => s.tags).where((t) => t.isNotEmpty).toSet().toList()
    ..sort();
}

final availableSiteTypesProvider = Provider.autoDispose<List<String>>((ref) {
  final configs = ref.watch(websiteListProvider).value ?? [];
  return configs
      .map((config) => config.type.trim())
      .where((type) => type.isNotEmpty)
      .toSet()
      .toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
});

final availableSiteStructuresProvider = Provider.autoDispose<List<String>>((ref) {
  final configs = ref.watch(websiteListProvider).value ?? [];
  return configs
      .map((config) => config.structure.trim())
      .where((structure) => structure.isNotEmpty)
      .toSet()
      .toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
});

final availableSiteUsernamesProvider = Provider.autoDispose<List<String>>((
  ref,
) {
  final data = ref.watch(dashboardProvider);
  return _dashboardIdentityOptions(data?.usernameCount ?? const []);
});

final availableSiteEmailsProvider = Provider.autoDispose<List<String>>((ref) {
  final data = ref.watch(dashboardProvider);
  return _dashboardIdentityOptions(data?.emailCount ?? const []);
});

@riverpod
List<SiteInfo> filteredSiteList(Ref ref) {
  final sites = ref.watch(siteInfoListProvider).value ?? [];
  final configs = ref.watch(websiteListProvider).value ?? [];
  final filter = ref.watch(siteFilterStateProvider);
  return _applyFilter(sites, filter, configs);
}

List<SiteInfo> _applyFilter(
  List<SiteInfo> sites,
  SiteFilterState filter,
  List<WebSite> configs,
) {
  final availability = filter.availability;
  final condition = filter.condition;
  final query = filter.siteNameQuery.toLowerCase();
  final selectedSiteTypes = filter.selectedSiteTypes;
  final selectedSiteStructures = filter.selectedSiteStructures;
  final selectedUsername = filter.selectedUsername;
  final selectedEmail = filter.selectedEmail;

  List<SiteInfo> result;
  if (availability == SiteAvailabilityFilter.all &&
      condition == FilterCondition.all &&
      filter.selectedTags.isEmpty &&
      selectedSiteTypes.isEmpty &&
      selectedSiteStructures.isEmpty &&
      selectedUsername == null &&
      selectedEmail == null &&
      query.isEmpty) {
    result = List.of(sites);
  } else {
    result = sites.where((s) {
      if (query.isNotEmpty) {
        final config = _siteConfigFor(configs, s.site);
        if (!_matchesSiteQuery(s, config, query)) {
          return false;
        }
      }
      if (availability != SiteAvailabilityFilter.all &&
          !_matchAvailability(s, availability)) {
        return false;
      }
      if (condition != FilterCondition.all &&
          !_matchCondition(s, condition, _siteConfigFor(configs, s.site))) {
        return false;
      }
      if (filter.selectedTags.isNotEmpty &&
          !filter.selectedTags.any(s.tags.contains)) {
        return false;
      }
      if (selectedSiteTypes.isNotEmpty) {
        final siteType = _siteConfigFor(configs, s.site)?.type.trim();
        if (siteType == null || !selectedSiteTypes.contains(siteType)) {
          return false;
        }
      }
      if (selectedSiteStructures.isNotEmpty) {
        final structure = _siteConfigFor(configs, s.site)?.structure.trim();
        if (structure == null || !selectedSiteStructures.contains(structure)) {
          return false;
        }
      }
      if (selectedUsername != null &&
          !_matchesIdentity(selectedUsername, s.username)) {
        return false;
      }
      if (selectedEmail != null && !_matchesIdentity(selectedEmail, s.email)) {
        return false;
      }
      return true;
    }).toList();
  }

  result.sort((a, b) {
    final noticeCmp = _noticeCount(b).compareTo(_noticeCount(a));
    if (noticeCmp != 0) return noticeCmp;

    final va = _sortKey(a, filter.sortField);
    final vb = _sortKey(b, filter.sortField);
    int cmp;
    if (va is String && vb is String) {
      cmp = va.compareTo(vb);
    } else {
      cmp = (va as num).toDouble().compareTo((vb as num).toDouble());
    }
    return filter.sortAscending ? cmp : -cmp;
  });

  return result;
}

List<String> _dashboardIdentityOptions(Iterable<KV> items) {
  final values = items
      .map((item) => _normalizeIdentity(item.name))
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList();
  values.sort();
  return values;
}

bool _matchesSiteQuery(SiteInfo site, WebSite? config, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;

  bool contains(String? value) {
    final text = value?.trim().toLowerCase();
    if (text == null || text.isEmpty) return false;
    if (text.contains(q)) return true;
    final stripped = _stripSymbols(text);
    final strippedQuery = _stripSymbols(q);
    return strippedQuery.isNotEmpty && stripped.contains(strippedQuery);
  }

  if (contains(site.site)) return true;
  if (contains(site.nickname)) return true;
  if (contains(site.mirror)) return true;
  if (contains(config?.name)) return true;
  if (contains(config?.nickname)) return true;

  final urls = config?.url ?? const <String>[];
  for (final url in urls) {
    if (contains(url)) return true;
  }

  return false;
}

String _stripSymbols(String text) =>
    text.replaceAll(RegExp(r'[^a-zA-Z0-9\u4e00-\u9fff]'), '');

bool _matchesIdentity(String selectedValue, String? value) {
  final selected = _normalizeIdentity(selectedValue);
  final target = _normalizeIdentity(value);
  return selected.isNotEmpty && target.isNotEmpty && selected == target;
}

String _normalizeIdentity(String? value) => value?.trim().toLowerCase() ?? '';

int _noticeCount(SiteInfo s) => s.mail + s.notice;

bool _matchAvailability(SiteInfo s, SiteAvailabilityFilter filter) {
  return switch (filter) {
    SiteAvailabilityFilter.all => true,
    SiteAvailabilityFilter.alive => s.available,
    SiteAvailabilityFilter.dead => !s.available,
  };
}

WebSite? _siteConfigFor(List<WebSite> configs, String siteName) {
  for (final config in configs) {
    if (config.name == siteName) return config;
  }
  return null;
}

bool _matchCondition(SiteInfo s, FilterCondition c, WebSite? config) {
  final status = s.latestStatus;
  switch (c) {
    case FilterCondition.alive:
      return s.available;
    case FilterCondition.all:
      return true;
    case FilterCondition.dead:
      return !s.available;
    case FilterCondition.notSignedIn:
      return s.signIn && (s.signInfo == null || s.signInfo!.isEmpty);
    case FilterCondition.hasNewMessage:
      return s.mail > 0;
    case FilterCondition.hasNewAnnouncement:
      return s.notice > 0;
    case FilterCondition.hasNewNotification:
      return s.mail > 0 || s.notice > 0;
    case FilterCondition.noTodayData:
      if (s.status == null || s.status!.isEmpty) return true;
      final latest = s.latestStatus;
      if (latest == null) return true;
      return !latest.updated_at.startsWith(_todayStr());
    case FilterCondition.hasUploadDelta:
      return _uploadDelta(s) > 0;
    case FilterCondition.hasDownloadDelta:
      return _downloadDelta(s) > 0;
    case FilterCondition.hasDelta:
      return _uploadDelta(s) > 0 || _downloadDelta(s) > 0;
    case FilterCondition.noProxy:
      return (s.proxy ?? '').isEmpty;
    case FilterCondition.noUid:
      return (s.userId ?? '').isEmpty;
    case FilterCondition.noUsername:
      return (s.username ?? '').isEmpty;
    case FilterCondition.noEmail:
      return (s.email ?? '').isEmpty;
    case FilterCondition.noSignInRecord:
      return s.signIn && (s.signInfo == null || s.signInfo!.isEmpty);
    case FilterCondition.noCookie:
      return (s.cookie ?? '').isEmpty;
    case FilterCondition.noPasskey:
      return (s.passkey ?? '').isEmpty;
    case FilterCondition.noAuthKey:
      return (s.authkey ?? '').isEmpty;
    case FilterCondition.noSiteData:
      return s.status == null || s.status!.isEmpty;
    case FilterCondition.abnormalRegTime:
      return s.timeJoin == null || s.timeJoin!.startsWith('0001');
    case FilterCondition.hasInvitation:
      return status != null && status.invitation > 0;
    case FilterCondition.keepAccount:
      return siteLevelMilestone(config, status) ==
          SiteLevelMilestoneType.keepAccount;
    case FilterCondition.graduated:
      return siteLevelMilestone(config, status) ==
          SiteLevelMilestoneType.graduation;
    case FilterCondition.noSeeding:
      return status == null || status.seed <= 0;
    case FilterCondition.hasDownloading:
      return status != null && status.leech > 0;
    case FilterCondition.abnormalShareRatio:
      return status != null && status.ratio < 1.0;
  }
}

String _todayStr() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

String _dateStr(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int _uploadDelta(SiteInfo s) {
  if (s.status == null || s.status!.isEmpty) return 0;
  final now = DateTime.now();
  final today = s.status![_dateStr(now)];
  final yesterday = s.status![_dateStr(now.subtract(const Duration(days: 1)))];
  if (today == null || yesterday == null) return 0;
  return today.uploaded - yesterday.uploaded;
}

int _downloadDelta(SiteInfo s) {
  if (s.status == null || s.status!.isEmpty) return 0;
  final now = DateTime.now();
  final today = s.status![_dateStr(now)];
  final yesterday = s.status![_dateStr(now.subtract(const Duration(days: 1)))];
  if (today == null || yesterday == null) return 0;
  return today.downloaded - yesterday.downloaded;
}

Object _sortKey(SiteInfo s, SortField field) {
  final status = s.latestStatus;
  switch (field) {
    case SortField.updatedAt:
      return s.latestStatusUpdatedAt ?? '';
    case SortField.siteName:
      return s.site;
    case SortField.nickname:
      return s.nickname;
    case SortField.regTime:
      return s.timeJoin ?? '';
    case SortField.lastVisit:
      return s.latestActive ?? '';
    case SortField.seedingSize:
      return status?.seedVolume ?? 0;
    case SortField.magic:
      return status?.myBonus ?? 0.0;
    case SortField.credits:
      return status?.myScore ?? 0.0;
    case SortField.upload:
      return status?.uploaded ?? 0;
    case SortField.uploadDelta:
      return _uploadDelta(s);
    case SortField.download:
      return status?.downloaded ?? 0;
    case SortField.downloadDelta:
      return _downloadDelta(s);
    case SortField.seedCount:
      return status?.publish ?? 0;
    case SortField.hourlyMagic:
      return status?.bonusHour ?? 0.0;
    case SortField.invitation:
      return status?.invitation ?? 0;
    case SortField.downloading:
      return status?.leech ?? 0;
    case SortField.seeding:
      return status?.seed ?? 0;
    case SortField.shareRatio:
      return status?.ratio ?? 0.0;
    case SortField.sortId:
      return s.sortId;
  }
}
