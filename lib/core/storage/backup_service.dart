import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../api/models/media_item.dart';
import 'config_store_interface.dart';
import 'file_permissions.dart';
import 'history_store_interface.dart';
import 'library_store_interface.dart';

class BackupImportSummary {
  const BackupImportSummary({
    required this.savedCount,
    required this.likedCount,
    required this.watchedMediaCount,
    required this.continueWatchingCount,
    required this.recentSearchesCount,
  });

  final int savedCount;
  final int likedCount;
  final int watchedMediaCount;
  final int continueWatchingCount;
  final int recentSearchesCount;
}

class DelfanBackupService {
  const DelfanBackupService();

  static const String appIdentifier = 'fanoos';
  static const String _legacyAppIdentifier = 'delfan';
  static const int schemaVersion = 1;
  static const int maxImportBytes = 2 * 1024 * 1024;
  static const String defaultBackupFileName = 'fanoos-backup.json';
  static const String legacyBackupFileName = 'delfan-backup.json';

  static const Set<String> _validLocales = <String>{'fa', 'en'};
  static const Set<String> _validTitleLanguages = <String>{'auto', 'fa', 'en'};
  static const Set<String> _validPlayers = <String>{
    'builtin',
    'vlc',
    'mpv',
    'custom',
  };
  static const Set<String> _validQualities = <String>{
    'auto',
    '1080',
    '720',
    '480',
  };
  static const Set<String> _validTracks = <String>{'auto', 'sub', 'dub'};
  static const Set<String> _validSubSizes = <String>{
    'small',
    'medium',
    'large',
  };

  static String backupFilePathForConfig(String configFilePath) {
    return p.join(p.dirname(configFilePath), defaultBackupFileName);
  }

  /// Exports non-secret user library, watch history, recent searches, and safe
  /// preferences. NEVER exports `token`, `user_name`, `android_id`,
  /// `custom_player_path`, or `base_url`.
  String exportJson({
    required DelfanConfig config,
    required LibraryStoreInterface libraryStore,
    required HistoryStoreInterface historyStore,
  }) {
    final watched = historyStore.loadAllWatchedLinks();
    final payload = <String, dynamic>{
      'app': appIdentifier,
      'schema_version': schemaVersion,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'preferences': <String, dynamic>{
        'ui_locale': config.uiLocale,
        'title_language': config.titleLanguage,
        'default_player': config.defaultPlayer,
        'preferred_quality': config.preferredQuality,
        'preferred_track': config.preferredTrack,
        'subtitle_size': config.subtitleSize,
        'exclude_asian_and_anime': config.excludeAsianAndAnime,
      },
      'saved': libraryStore.loadSaved().map((e) => e.toJson()).toList(),
      'liked': libraryStore.loadLiked().map((e) => e.toJson()).toList(),
      'recent_searches': libraryStore.loadRecentSearches(),
      'series_episode_counts': libraryStore.loadAllSeriesEpisodeCounts(),
      'continue_watching':
          historyStore.loadContinueWatching().map((e) => e.toJson()).toList(),
      'watched_links': watched.map(
        (k, v) => MapEntry<String, dynamic>(k, v.toList()),
      ),
    };
    const encoder = JsonEncoder.withIndent('  ');
    return '${encoder.convert(payload)}\n';
  }

  BackupImportSummary importJson(
    String rawJson, {
    required ConfigStoreInterface configStore,
    required LibraryStoreInterface libraryStore,
    required HistoryStoreInterface historyStore,
    bool merge = true,
  }) {
    final bytes = utf8.encode(rawJson);
    if (bytes.length > maxImportBytes) {
      throw const FormatException(
        'Backup JSON exceeds the maximum allowed size (2 MB).',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      rethrow;
    } on Object catch (err) {
      throw FormatException('Invalid JSON backup: $err');
    }

    if (decoded is! Map) {
      throw const FormatException(
        'Invalid backup format: expected a JSON object.',
      );
    }
    final map = Map<String, dynamic>.from(decoded);
    final importedApp = (map['app'] ?? '').toString().trim().toLowerCase();
    if (importedApp != appIdentifier && importedApp != _legacyAppIdentifier) {
      throw const FormatException(
        'Invalid backup file: unrecognized app identifier.',
      );
    }
    final rawVer = map['schema_version'];
    final parsedVer =
        rawVer is int ? rawVer : int.tryParse((rawVer ?? '').toString());
    if (parsedVer != schemaVersion) {
      throw FormatException(
        'Unsupported backup schema version: ${rawVer ?? 'missing'}.',
      );
    }

    // Parse lists safely.
    final incomingSaved = _parseMediaList(map['saved']);
    final incomingLiked = _parseMediaList(map['liked']);
    final incomingSearches = _parseStringList(map['recent_searches']);
    final incomingEpisodeCounts =
        _parseSeriesEpisodeCounts(map['series_episode_counts']);
    final incomingContinue = _parseContinueWatching(map['continue_watching']);
    final incomingWatched = _parseWatchedLinks(map['watched_links']);

    final List<MediaItem> finalSaved;
    final List<MediaItem> finalLiked;
    final List<String> finalSearches;
    final Map<String, int> finalEpisodeCounts;
    final List<WatchProgressEntry> finalContinue;
    final Map<String, Set<String>> finalWatched;

    if (merge) {
      finalSaved = _mergeMediaLists(libraryStore.loadSaved(), incomingSaved);
      finalLiked = _mergeMediaLists(libraryStore.loadLiked(), incomingLiked);
      finalSearches = _mergeStringLists(
        libraryStore.loadRecentSearches(),
        incomingSearches,
        maxItems: 8,
      );
      finalEpisodeCounts = <String, int>{
        ...libraryStore.loadAllSeriesEpisodeCounts(),
      };
      incomingEpisodeCounts.forEach((k, v) {
        final prev = finalEpisodeCounts[k];
        if (prev == null || v > prev) {
          finalEpisodeCounts[k] = v;
        }
      });
      while (finalEpisodeCounts.length > 1000) {
        finalEpisodeCounts.remove(finalEpisodeCounts.keys.first);
      }
      finalContinue = _mergeContinueWatching(
        historyStore.loadContinueWatching(),
        incomingContinue,
      );
      finalWatched = <String, Set<String>>{};
      historyStore.loadAllWatchedLinks().forEach((k, v) {
        finalWatched[k] = Set<String>.from(v);
      });
      incomingWatched.forEach((k, v) {
        finalWatched.putIfAbsent(k, () => <String>{}).addAll(v);
      });
    } else {
      finalSaved = incomingSaved;
      finalLiked = incomingLiked;
      finalSearches = incomingSearches.take(8).toList();
      finalEpisodeCounts = incomingEpisodeCounts;
      finalContinue = incomingContinue;
      finalWatched = incomingWatched;
    }

    libraryStore.replaceAll(
      saved: finalSaved,
      liked: finalLiked,
      recentSearches: finalSearches,
      seriesEpisodeCounts: finalEpisodeCounts,
    );
    historyStore.replaceAll(
      continueWatching: finalContinue,
      watchedLinks: finalWatched,
    );

    // Apply ONLY safe non-secret preferences; never overwrite credentials or URLs.
    final rawPrefs = map['preferences'];
    if (rawPrefs is Map) {
      final current = configStore.load();
      final prefs = Map<String, dynamic>.from(rawPrefs);
      final uiLocale =
          (prefs['ui_locale'] ?? '').toString().trim().toLowerCase();
      final titleLanguage =
          (prefs['title_language'] ?? '').toString().trim().toLowerCase();
      final defaultPlayer =
          (prefs['default_player'] ?? '').toString().trim().toLowerCase();
      final preferredQuality =
          (prefs['preferred_quality'] ?? '').toString().trim().toLowerCase();
      final preferredTrack =
          (prefs['preferred_track'] ?? '').toString().trim().toLowerCase();
      final subtitleSize =
          (prefs['subtitle_size'] ?? '').toString().trim().toLowerCase();
      final rawExclude = prefs['exclude_asian_and_anime'];

      final updated = current.copyWith(
        uiLocale: _validLocales.contains(uiLocale) ? uiLocale : null,
        titleLanguage: _validTitleLanguages.contains(titleLanguage)
            ? titleLanguage
            : null,
        defaultPlayer:
            _validPlayers.contains(defaultPlayer) ? defaultPlayer : null,
        preferredQuality: _validQualities.contains(preferredQuality)
            ? preferredQuality
            : null,
        preferredTrack:
            _validTracks.contains(preferredTrack) ? preferredTrack : null,
        subtitleSize:
            _validSubSizes.contains(subtitleSize) ? subtitleSize : null,
        excludeAsianAndAnime: rawExclude is bool ? rawExclude : null,
      );
      configStore.save(updated);
    }

    return BackupImportSummary(
      savedCount: incomingSaved.length,
      likedCount: incomingLiked.length,
      watchedMediaCount: incomingWatched.length,
      continueWatchingCount: incomingContinue.length,
      recentSearchesCount: incomingSearches.length,
    );
  }

  String writeBackupFile(String jsonContent, {required String configFilePath}) {
    final targetPath = backupFilePathForConfig(configFilePath);
    var dirSecured = false;
    writeAtomicPrivateFile(
      File(targetPath),
      jsonContent,
      isDirSecured: () => dirSecured,
      markDirSecured: () => dirSecured = true,
      tmpPrefix: '.backup.',
    );
    return targetPath;
  }

  String? readBackupFileIfExists({required String configFilePath}) {
    var file = File(backupFilePathForConfig(configFilePath));
    if (!file.existsSync()) {
      final legacyFile = File(
        p.join(p.dirname(configFilePath), legacyBackupFileName),
      );
      if (!legacyFile.existsSync()) {
        return null;
      }
      file = legacyFile;
    }
    if (file.lengthSync() > maxImportBytes) {
      throw const FormatException(
        'Backup file exceeds the maximum allowed size (2 MB).',
      );
    }
    return file.readAsStringSync();
  }

  List<MediaItem> _parseMediaList(Object? raw) {
    if (raw is! List) return <MediaItem>[];
    final result = <MediaItem>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (entry is Map) {
        final item = MediaItem.fromMap(Map<String, dynamic>.from(entry));
        final cleanId = item.videoId.trim();
        if (cleanId.isNotEmpty && seen.add(cleanId)) {
          result.add(item);
          if (result.length >= 500) break;
        }
      }
    }
    return result;
  }

  List<String> _parseStringList(Object? raw) {
    if (raw is! List) return <String>[];
    final result = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      final clean = (entry ?? '').toString().trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        result.add(clean);
      }
    }
    return result;
  }

  List<WatchProgressEntry> _parseContinueWatching(Object? raw) {
    if (raw is! List) return <WatchProgressEntry>[];
    final result = <WatchProgressEntry>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (entry is Map) {
        final parsed = WatchProgressEntry.fromMap(
          Map<String, dynamic>.from(entry),
        );
        if (parsed.mediaId.trim().isNotEmpty && seen.add(parsed.mediaId)) {
          result.add(parsed);
        }
      }
    }
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result.take(40).toList();
  }

  Map<String, int> _parseSeriesEpisodeCounts(Object? raw) {
    final result = <String, int>{};
    if (raw is! Map) return result;
    for (final entry in raw.entries) {
      final cleanId = entry.key.toString().trim();
      final rawVal = entry.value;
      final count = rawVal is int
          ? rawVal
          : (rawVal is String ? int.tryParse(rawVal.trim()) : null);
      if (cleanId.isNotEmpty && count != null && count > 0) {
        final prev = result[cleanId];
        if (prev == null && result.length >= 1000) {
          break;
        }
        if (prev == null || count > prev) {
          result[cleanId] = count;
        }
      }
    }
    return result;
  }

  Map<String, Set<String>> _parseWatchedLinks(Object? raw) {
    final result = <String, Set<String>>{};
    if (raw is! Map) return result;
    for (final entry in raw.entries) {
      if (result.length >= 500) break;
      final mediaId = entry.key.toString().trim();
      final value = entry.value;
      if (mediaId.isEmpty || value is! List) continue;
      final links = value
          .map((e) => (e ?? '').toString().trim())
          .where((s) => s.isNotEmpty)
          .take(500)
          .toSet();
      if (links.isNotEmpty) {
        result[mediaId] = links;
      }
    }
    return result;
  }

  List<MediaItem> _mergeMediaLists(
    List<MediaItem> existing,
    List<MediaItem> incoming,
  ) {
    final seen = <String>{};
    final merged = <MediaItem>[];
    for (final item in <MediaItem>[...existing, ...incoming]) {
      final cleanId = item.videoId.trim();
      if (cleanId.isNotEmpty && seen.add(cleanId)) {
        merged.add(item);
        if (merged.length >= 500) break;
      }
    }
    return merged;
  }

  List<String> _mergeStringLists(
    List<String> existing,
    List<String> incoming, {
    required int maxItems,
  }) {
    final seen = <String>{};
    final merged = <String>[];
    for (final item in <String>[...existing, ...incoming]) {
      final clean = item.trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        merged.add(clean);
        if (merged.length >= maxItems) break;
      }
    }
    return merged;
  }

  List<WatchProgressEntry> _mergeContinueWatching(
    List<WatchProgressEntry> existing,
    List<WatchProgressEntry> incoming,
  ) {
    final byMedia = <String, WatchProgressEntry>{};
    for (final entry in existing) {
      byMedia[entry.mediaId] = entry;
    }
    for (final entry in incoming) {
      final prev = byMedia[entry.mediaId];
      if (prev == null || entry.updatedAt.isAfter(prev.updatedAt)) {
        byMedia[entry.mediaId] = entry;
      }
    }
    final merged = byMedia.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return merged.take(40).toList();
  }
}
