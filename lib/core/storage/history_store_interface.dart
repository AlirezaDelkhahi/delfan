class WatchProgressEntry {
  const WatchProgressEntry({
    required this.mediaId,
    required this.title,
    this.posterUrl = '',
    required this.isMovie,
    required this.linkId,
    this.qualityLabel = '',
    this.seasonTitle = '',
    required this.positionSeconds,
    required this.durationSeconds,
    required this.updatedAt,
  });

  final String mediaId;
  final String title;
  final String posterUrl;
  final bool isMovie;
  final String linkId;
  final String qualityLabel;
  final String seasonTitle;
  final int positionSeconds;
  final int durationSeconds;
  final DateTime updatedAt;

  double get progressFraction {
    if (durationSeconds <= 0) {
      return 0.0;
    }
    final ratio = positionSeconds / durationSeconds;
    if (ratio < 0.0) return 0.0;
    if (ratio > 1.0) return 1.0;
    return ratio;
  }

  bool get isCompleted => durationSeconds > 0 && progressFraction >= 0.90;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'media_id': mediaId,
      'title': title,
      'poster_url': posterUrl,
      'is_movie': isMovie,
      'link_id': linkId,
      'quality_label': qualityLabel,
      'season_title': seasonTitle,
      'position_seconds': positionSeconds,
      'duration_seconds': durationSeconds,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory WatchProgressEntry.fromMap(Map<String, dynamic> map) {
    return WatchProgressEntry(
      mediaId: (map['media_id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      posterUrl: (map['poster_url'] ?? '').toString(),
      isMovie: map['is_movie'] == true || map['is_movie'] == '1',
      linkId: (map['link_id'] ?? '').toString(),
      qualityLabel: (map['quality_label'] ?? '').toString(),
      seasonTitle: (map['season_title'] ?? '').toString(),
      positionSeconds: int.tryParse((map['position_seconds'] ?? '0').toString()) ?? 0,
      durationSeconds: int.tryParse((map['duration_seconds'] ?? '0').toString()) ?? 0,
      updatedAt:
          DateTime.tryParse((map['updated_at'] ?? '').toString())?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

abstract interface class HistoryStoreInterface {
  List<WatchProgressEntry> loadContinueWatching();
  WatchProgressEntry? getEntry(String mediaId);
  void saveProgress(WatchProgressEntry entry, {bool markWatched = false});
  void markLinkWatched(String mediaId, String linkId);
  void unmarkLinkWatched(String mediaId, String linkId);
  void markLinksWatched(String mediaId, Iterable<String> linkIds);
  void unmarkLinksWatched(String mediaId, Iterable<String> linkIds);
  bool isLinkWatched(String mediaId, String linkId);
  Set<String> watchedLinksFor(String mediaId);
  Map<String, Set<String>> loadAllWatchedLinks();
  void replaceAll({
    required List<WatchProgressEntry> continueWatching,
    required Map<String, Set<String>> watchedLinks,
  });
  void removeEntry(String mediaId);
  void clear();
}
