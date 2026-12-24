import '../api/models/media_item.dart';

abstract interface class LibraryStoreInterface {
  List<MediaItem> loadSaved();
  bool isSaved(String videoId);
  void setSaved(MediaItem item, {required bool saved});

  List<MediaItem> loadLiked();
  bool isLiked(String videoId);
  void setLiked(MediaItem item, {required bool liked});

  List<String> loadRecentSearches();
  void addRecentSearch(String query, {int maxItems = 8});
  void removeRecentSearch(String query);
  void clearRecentSearches();

  int? getSeriesEpisodeCount(String videoId);
  void setSeriesEpisodeCount(String videoId, int totalEpisodes);
  Map<String, int> loadAllSeriesEpisodeCounts();

  void replaceAll({
    required List<MediaItem> saved,
    required List<MediaItem> liked,
    required List<String> recentSearches,
    Map<String, int>? seriesEpisodeCounts,
  });
  void clear();
}

class InMemoryLibraryStore implements LibraryStoreInterface {
  final List<MediaItem> _saved = <MediaItem>[];
  final List<MediaItem> _liked = <MediaItem>[];
  final List<String> _recentSearches = <String>[];
  final Map<String, int> _seriesEpisodeCounts = <String, int>{};

  static const int maxLibraryItems = 500;
  static const int maxSeriesEpisodeCounts = 1000;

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
  List<MediaItem> loadSaved() => List<MediaItem>.unmodifiable(_saved);

  @override
  bool isSaved(String videoId) {
    final cleanId = videoId.trim();
    return cleanId.isNotEmpty && _saved.any((e) => e.videoId == cleanId);
  }

  @override
  void setSaved(MediaItem item, {required bool saved}) {
    final cleanId = item.videoId.trim();
    if (cleanId.isEmpty) return;
    _saved.removeWhere((e) => e.videoId == cleanId);
    if (saved) {
      _saved.insert(0, _normalizeItem(item, cleanId));
      if (_saved.length > maxLibraryItems) {
        _saved.removeRange(maxLibraryItems, _saved.length);
      }
    }
  }

  @override
  List<MediaItem> loadLiked() => List<MediaItem>.unmodifiable(_liked);

  @override
  bool isLiked(String videoId) {
    final cleanId = videoId.trim();
    return cleanId.isNotEmpty && _liked.any((e) => e.videoId == cleanId);
  }

  @override
  void setLiked(MediaItem item, {required bool liked}) {
    final cleanId = item.videoId.trim();
    if (cleanId.isEmpty) return;
    _liked.removeWhere((e) => e.videoId == cleanId);
    if (liked) {
      _liked.insert(0, _normalizeItem(item, cleanId));
      if (_liked.length > maxLibraryItems) {
        _liked.removeRange(maxLibraryItems, _liked.length);
      }
    }
  }

  @override
  List<String> loadRecentSearches() =>
      List<String>.unmodifiable(_recentSearches);

  @override
  void addRecentSearch(String query, {int maxItems = 8}) {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final lower = clean.toLowerCase();
    _recentSearches.removeWhere((e) => e.toLowerCase() == lower);
    _recentSearches.insert(0, clean);
    final limit = maxItems < 1 ? 1 : maxItems;
    if (_recentSearches.length > limit) {
      _recentSearches.removeRange(limit, _recentSearches.length);
    }
  }

  @override
  void removeRecentSearch(String query) {
    final lower = query.trim().toLowerCase();
    _recentSearches.removeWhere((e) => e.toLowerCase() == lower);
  }

  @override
  void clearRecentSearches() => _recentSearches.clear();

  @override
  int? getSeriesEpisodeCount(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return null;
    return _seriesEpisodeCounts[cleanId];
  }

  @override
  void setSeriesEpisodeCount(String videoId, int totalEpisodes) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty || totalEpisodes <= 0) return;
    if (_seriesEpisodeCounts[cleanId] == totalEpisodes) return;
    _seriesEpisodeCounts.remove(cleanId);
    _seriesEpisodeCounts[cleanId] = totalEpisodes;
    while (_seriesEpisodeCounts.length > maxSeriesEpisodeCounts) {
      _seriesEpisodeCounts.remove(_seriesEpisodeCounts.keys.first);
    }
  }

  @override
  Map<String, int> loadAllSeriesEpisodeCounts() =>
      Map<String, int>.unmodifiable(_seriesEpisodeCounts);

  List<MediaItem> _normalizeItems(List<MediaItem> rawList) {
    final items = <MediaItem>[];
    final seen = <String>{};
    for (final item in rawList) {
      final cleanId = item.videoId.trim();
      if (cleanId.isNotEmpty && seen.add(cleanId)) {
        items.add(_normalizeItem(item, cleanId));
        if (items.length >= maxLibraryItems) break;
      }
    }
    return items;
  }

  @override
  void replaceAll({
    required List<MediaItem> saved,
    required List<MediaItem> liked,
    required List<String> recentSearches,
    Map<String, int>? seriesEpisodeCounts,
  }) {
    _saved
      ..clear()
      ..addAll(_normalizeItems(saved));
    _liked
      ..clear()
      ..addAll(_normalizeItems(liked));
    _recentSearches.clear();
    final seen = <String>{};
    for (final raw in recentSearches) {
      final clean = raw.trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        _recentSearches.add(clean);
        if (_recentSearches.length >= 8) break;
      }
    }
    if (seriesEpisodeCounts != null) {
      _seriesEpisodeCounts.clear();
      for (final entry in seriesEpisodeCounts.entries) {
        final cleanId = entry.key.trim();
        if (cleanId.isNotEmpty && entry.value > 0) {
          if (!_seriesEpisodeCounts.containsKey(cleanId) &&
              _seriesEpisodeCounts.length >= maxSeriesEpisodeCounts) {
            break;
          }
          _seriesEpisodeCounts[cleanId] = entry.value;
        }
      }
    }
  }

  @override
  void clear() {
    _saved.clear();
    _liked.clear();
    _recentSearches.clear();
    _seriesEpisodeCounts.clear();
  }
}
