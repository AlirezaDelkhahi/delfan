import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../api/models/media_item.dart';
import 'file_permissions.dart';
import 'library_store_interface.dart';

String defaultLibraryFilePath() {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  return p.join(home, '.config', 'delfan-linux', 'library.json');
}

class FileLibraryStore implements LibraryStoreInterface {
  FileLibraryStore({String? filePath})
    : filePath = filePath ?? defaultLibraryFilePath();

  final String filePath;

  static const int maxLibraryItems = 500;
  static const int maxSeriesEpisodeCounts = 1000;

  bool _loaded = false;
  bool _dirSecured = false;
  List<MediaItem> _saved = <MediaItem>[];
  List<MediaItem> _liked = <MediaItem>[];
  List<String> _recentSearches = <String>[];
  Map<String, int> _seriesEpisodeCounts = <String, int>{};

  Map<String, dynamic> _readPayloadFromDisk() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return const <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on Object {
      // Corrupt local library resets gracefully instead of crashing UI.
    }
    return const <String, dynamic>{};
  }

  List<MediaItem> _parseItems(Object? rawList) {
    if (rawList is! List) return <MediaItem>[];
    final items = <MediaItem>[];
    final seen = <String>{};
    for (final raw in rawList) {
      if (raw is Map) {
        final item = MediaItem.fromMap(Map<String, dynamic>.from(raw));
        final cleanId = item.videoId.trim();
        if (cleanId.isNotEmpty && seen.add(cleanId)) {
          items.add(_normalizeItem(item, cleanId));
          if (items.length >= maxLibraryItems) break;
        }
      }
    }
    return items;
  }

  List<String> _parseRecentSearches(Object? rawList) {
    if (rawList is! List) return <String>[];
    final result = <String>[];
    final seen = <String>{};
    for (final raw in rawList) {
      final clean = (raw ?? '').toString().trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        result.add(clean);
        if (result.length >= 8) break;
      }
    }
    return result;
  }

  Map<String, int> _parseSeriesEpisodeCounts(Object? rawMap) {
    if (rawMap is! Map) return <String, int>{};
    final result = <String, int>{};
    for (final entry in rawMap.entries) {
      final cleanId = entry.key.toString().trim();
      final rawVal = entry.value;
      final count = rawVal is int
          ? rawVal
          : (rawVal is String ? int.tryParse(rawVal.trim()) : null);
      if (cleanId.isNotEmpty && count != null && count > 0) {
        if (!result.containsKey(cleanId) &&
            result.length >= maxSeriesEpisodeCounts) {
          break;
        }
        result[cleanId] = count;
      }
    }
    return result;
  }

  void _ensureLoaded() {
    if (_loaded) return;
    final payload = _readPayloadFromDisk();
    _saved = _parseItems(payload['saved']);
    _liked = _parseItems(payload['liked']);
    _recentSearches = _parseRecentSearches(payload['recent_searches']);
    _seriesEpisodeCounts =
        _parseSeriesEpisodeCounts(payload['series_episode_counts']);
    _loaded = true;
  }

  void _persist() {
    const encoder = JsonEncoder.withIndent('  ');
    final payload = <String, dynamic>{
      'saved': _saved.take(maxLibraryItems).map((e) => e.toJson()).toList(),
      'liked': _liked.take(maxLibraryItems).map((e) => e.toJson()).toList(),
      'recent_searches': _recentSearches.take(8).toList(),
      'series_episode_counts': _seriesEpisodeCounts,
    };
    writeAtomicPrivateFile(
      File(filePath),
      '${encoder.convert(payload)}\n',
      isDirSecured: () => _dirSecured,
      markDirSecured: () => _dirSecured = true,
      tmpPrefix: '.library.',
    );
  }

  MediaItem _normalizeItem(MediaItem item, String cleanId) {
    if (item.videoId == cleanId) return item;
    return MediaItem(
      videoId: cleanId,
      title: item.title,
      year: item.year,
      imdb: item.imdb,
      thumbnailUrl: item.thumbnailUrl,
      isMovie: item.isMovie,
    );
  }

  @override
  List<MediaItem> loadSaved() {
    _ensureLoaded();
    return List<MediaItem>.unmodifiable(_saved);
  }

  @override
  bool isSaved(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return false;
    _ensureLoaded();
    return _saved.any((e) => e.videoId == cleanId);
  }

  @override
  void setSaved(MediaItem item, {required bool saved}) {
    final cleanId = item.videoId.trim();
    if (cleanId.isEmpty) return;
    _ensureLoaded();
    _saved.removeWhere((e) => e.videoId == cleanId);
    if (saved) {
      _saved.insert(0, _normalizeItem(item, cleanId));
      if (_saved.length > maxLibraryItems) {
        _saved = _saved.sublist(0, maxLibraryItems);
      }
    }
    _persist();
  }

  @override
  List<MediaItem> loadLiked() {
    _ensureLoaded();
    return List<MediaItem>.unmodifiable(_liked);
  }

  @override
  bool isLiked(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return false;
    _ensureLoaded();
    return _liked.any((e) => e.videoId == cleanId);
  }

  @override
  void setLiked(MediaItem item, {required bool liked}) {
    final cleanId = item.videoId.trim();
    if (cleanId.isEmpty) return;
    _ensureLoaded();
    _liked.removeWhere((e) => e.videoId == cleanId);
    if (liked) {
      _liked.insert(0, _normalizeItem(item, cleanId));
      if (_liked.length > maxLibraryItems) {
        _liked = _liked.sublist(0, maxLibraryItems);
      }
    }
    _persist();
  }

  @override
  List<String> loadRecentSearches() {
    _ensureLoaded();
    return List<String>.unmodifiable(_recentSearches);
  }

  @override
  void addRecentSearch(String query, {int maxItems = 8}) {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _ensureLoaded();
    final lower = clean.toLowerCase();
    _recentSearches.removeWhere((e) => e.toLowerCase() == lower);
    _recentSearches.insert(0, clean);
    final limit = maxItems < 1 ? 1 : maxItems;
    if (_recentSearches.length > limit) {
      _recentSearches = _recentSearches.sublist(0, limit);
    }
    _persist();
  }

  @override
  void removeRecentSearch(String query) {
    final lower = query.trim().toLowerCase();
    if (lower.isEmpty) return;
    _ensureLoaded();
    final before = _recentSearches.length;
    _recentSearches.removeWhere((e) => e.toLowerCase() == lower);
    if (_recentSearches.length != before) {
      _persist();
    }
  }

  @override
  void clearRecentSearches() {
    _ensureLoaded();
    if (_recentSearches.isEmpty) return;
    _recentSearches = <String>[];
    _persist();
  }

  @override
  int? getSeriesEpisodeCount(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return null;
    _ensureLoaded();
    return _seriesEpisodeCounts[cleanId];
  }

  @override
  void setSeriesEpisodeCount(String videoId, int totalEpisodes) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty || totalEpisodes <= 0) return;
    _ensureLoaded();
    if (_seriesEpisodeCounts[cleanId] == totalEpisodes) return;
    _seriesEpisodeCounts.remove(cleanId);
    _seriesEpisodeCounts[cleanId] = totalEpisodes;
    while (_seriesEpisodeCounts.length > maxSeriesEpisodeCounts) {
      _seriesEpisodeCounts.remove(_seriesEpisodeCounts.keys.first);
    }
    _persist();
  }

  @override
  Map<String, int> loadAllSeriesEpisodeCounts() {
    _ensureLoaded();
    return Map<String, int>.unmodifiable(_seriesEpisodeCounts);
  }

  @override
  void replaceAll({
    required List<MediaItem> saved,
    required List<MediaItem> liked,
    required List<String> recentSearches,
    Map<String, int>? seriesEpisodeCounts,
  }) {
    if (seriesEpisodeCounts == null) {
      _ensureLoaded();
    }
    _saved = _parseItems(saved.map((e) => e.toJson()).toList());
    _liked = _parseItems(liked.map((e) => e.toJson()).toList());
    _recentSearches = _parseRecentSearches(recentSearches);
    if (seriesEpisodeCounts != null) {
      _seriesEpisodeCounts = _parseSeriesEpisodeCounts(seriesEpisodeCounts);
    }
    _loaded = true;
    _persist();
  }

  @override
  void clear() {
    _saved = <MediaItem>[];
    _liked = <MediaItem>[];
    _recentSearches = <String>[];
    _seriesEpisodeCounts = <String, int>{};
    _loaded = true;
    _persist();
  }
}
