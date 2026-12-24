import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'file_permissions.dart';
import 'history_store_interface.dart';

String defaultHistoryFilePath() {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  return p.join(home, '.config', 'delfan-linux', 'history.json');
}

class FileHistoryStore implements HistoryStoreInterface {
  FileHistoryStore({String? filePath})
    : filePath = filePath ?? defaultHistoryFilePath();

  final String filePath;

  bool _loaded = false;
  bool _dirSecured = false;
  List<WatchProgressEntry> _continueWatching = <WatchProgressEntry>[];
  Map<String, Set<String>> _watchedLinks = <String, Set<String>>{};

  Map<String, dynamic> _readPayloadFromDisk() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return <String, dynamic>{
        'continue_watching': <dynamic>[],
        'watched_links': <String, dynamic>{},
      };
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on Object {
      // Corrupt history resets gracefully instead of crashing UI.
    }
    return <String, dynamic>{
      'continue_watching': <dynamic>[],
      'watched_links': <String, dynamic>{},
    };
  }

  void _ensureLoaded() {
    if (_loaded) {
      return;
    }
    final payload = _readPayloadFromDisk();
    final entries = <WatchProgressEntry>[];
    final rawList = payload['continue_watching'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic>) {
          final entry = WatchProgressEntry.fromMap(item);
          if (entry.mediaId.isNotEmpty) {
            entries.add(entry);
          }
        } else if (item is Map) {
          final entry = WatchProgressEntry.fromMap(
            Map<String, dynamic>.from(item),
          );
          if (entry.mediaId.isNotEmpty) {
            entries.add(entry);
          }
        }
      }
    }
    entries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _continueWatching = entries;
    _watchedLinks = _extractWatchedMap(payload);
    _loaded = true;
  }

  Map<String, Set<String>> _extractWatchedMap(Map<String, dynamic> payload) {
    final result = <String, Set<String>>{};
    final raw = payload['watched_links'];
    if (raw is Map) {
      raw.forEach((key, value) {
        if (value is List) {
          result[key.toString()] = value
              .map((e) => e.toString())
              .where((s) => s.isNotEmpty)
              .toSet();
        }
      });
    }
    return result;
  }

  void _persistCache() {
    const encoder = JsonEncoder.withIndent('  ');
    final payload = <String, dynamic>{
      'continue_watching':
          _continueWatching.take(40).map((e) => e.toJson()).toList(),
      'watched_links': _watchedLinks.map(
        (k, v) => MapEntry<String, dynamic>(k, v.toList()),
      ),
    };
    writeAtomicPrivateFile(
      File(filePath),
      '${encoder.convert(payload)}\n',
      isDirSecured: () => _dirSecured,
      markDirSecured: () => _dirSecured = true,
      tmpPrefix: '.history.',
    );
  }

  @override
  List<WatchProgressEntry> loadContinueWatching() {
    _ensureLoaded();
    return List<WatchProgressEntry>.unmodifiable(_continueWatching);
  }

  @override
  WatchProgressEntry? getEntry(String mediaId) {
    _ensureLoaded();
    for (final entry in _continueWatching) {
      if (entry.mediaId == mediaId) {
        return entry;
      }
    }
    return null;
  }

  @override
  void saveProgress(WatchProgressEntry entry, {bool markWatched = false}) {
    if (entry.mediaId.trim().isEmpty) {
      return;
    }
    _ensureLoaded();
    _continueWatching = _continueWatching
        .where((e) => e.mediaId != entry.mediaId)
        .toList();

    final completed = markWatched || entry.isCompleted;
    if (!completed) {
      _continueWatching.insert(0, entry);
      if (_continueWatching.length > 40) {
        _continueWatching = _continueWatching.sublist(0, 40);
      }
    }

    if (completed && entry.linkId.isNotEmpty) {
      _watchedLinks.putIfAbsent(entry.mediaId, () => <String>{}).add(
        entry.linkId,
      );
    }

    _persistCache();
  }

  @override
  void markLinkWatched(String mediaId, String linkId) {
    if (mediaId.isEmpty || linkId.isEmpty) {
      return;
    }
    _ensureLoaded();
    _watchedLinks.putIfAbsent(mediaId, () => <String>{}).add(linkId);
    _persistCache();
  }

  @override
  void unmarkLinkWatched(String mediaId, String linkId) {
    if (mediaId.isEmpty || linkId.isEmpty) {
      return;
    }
    _ensureLoaded();
    final set = _watchedLinks[mediaId];
    if (set == null || !set.remove(linkId)) {
      return;
    }
    if (set.isEmpty) {
      _watchedLinks.remove(mediaId);
    }
    _persistCache();
  }

  @override
  void markLinksWatched(String mediaId, Iterable<String> linkIds) {
    if (mediaId.isEmpty) {
      return;
    }
    _ensureLoaded();
    final cleanIds = linkIds.where((id) => id.isNotEmpty).toList();
    if (cleanIds.isEmpty) {
      return;
    }
    final set = _watchedLinks.putIfAbsent(mediaId, () => <String>{});
    final before = set.length;
    set.addAll(cleanIds);
    if (set.length != before) {
      _persistCache();
    }
  }

  @override
  void unmarkLinksWatched(String mediaId, Iterable<String> linkIds) {
    if (mediaId.isEmpty) {
      return;
    }
    _ensureLoaded();
    final set = _watchedLinks[mediaId];
    if (set == null) {
      return;
    }
    var changed = false;
    for (final id in linkIds) {
      if (id.isNotEmpty && set.remove(id)) {
        changed = true;
      }
    }
    if (!changed) {
      return;
    }
    if (set.isEmpty) {
      _watchedLinks.remove(mediaId);
    }
    _persistCache();
  }

  @override
  bool isLinkWatched(String mediaId, String linkId) {
    _ensureLoaded();
    return _watchedLinks[mediaId]?.contains(linkId) ?? false;
  }

  @override
  Set<String> watchedLinksFor(String mediaId) {
    _ensureLoaded();
    return Set<String>.unmodifiable(_watchedLinks[mediaId] ?? const <String>{});
  }

  @override
  Map<String, Set<String>> loadAllWatchedLinks() {
    _ensureLoaded();
    return _watchedLinks.map(
      (k, v) => MapEntry<String, Set<String>>(k, Set<String>.unmodifiable(v)),
    );
  }

  @override
  void replaceAll({
    required List<WatchProgressEntry> continueWatching,
    required Map<String, Set<String>> watchedLinks,
  }) {
    final sorted = List<WatchProgressEntry>.from(continueWatching)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _continueWatching = sorted.take(40).toList();
    final cleanWatched = <String, Set<String>>{};
    watchedLinks.forEach((mediaId, ids) {
      if (mediaId.isEmpty) return;
      final cleanIds = ids.where((id) => id.isNotEmpty).toSet();
      if (cleanIds.isNotEmpty) {
        cleanWatched[mediaId] = cleanIds;
      }
    });
    _watchedLinks = cleanWatched;
    _loaded = true;
    _persistCache();
  }

  @override
  void removeEntry(String mediaId) {
    _ensureLoaded();
    _continueWatching = _continueWatching
        .where((e) => e.mediaId != mediaId)
        .toList();
    _persistCache();
  }

  @override
  void clear() {
    _continueWatching = <WatchProgressEntry>[];
    _watchedLinks = <String, Set<String>>{};
    _loaded = true;
    _persistCache();
  }
}
