import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'file_permissions.dart';

abstract interface class ContentExclusionStoreInterface {
  Set<String> loadExcludedIds();
  void saveExcludedIds(Set<String> ids);
}

String defaultExcludedIdsFilePath() {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  return p.join(home, '.config', 'delfan-linux', 'excluded_ids.json');
}

class FileContentExclusionStore implements ContentExclusionStoreInterface {
  FileContentExclusionStore({String? filePath})
    : filePath = filePath ?? defaultExcludedIdsFilePath();

  static const int schemaVersion = 1;
  static const int maxPersistedIds = 10000;
  static const int maxFileBytes = 2 * 1024 * 1024;

  final String filePath;
  bool _dirSecured = false;

  @override
  Set<String> loadExcludedIds() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return <String>{};
    }
    try {
      if (file.lengthSync() > maxFileBytes) {
        return <String>{};
      }
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) {
        return <String>{};
      }
      final rawIds = decoded['ids'];
      if (rawIds is! List) {
        return <String>{};
      }
      final result = <String>{};
      for (final entry in rawIds) {
        final clean = (entry ?? '').toString().trim();
        if (clean.isNotEmpty) {
          result.add(clean);
        }
      }
      if (result.length > maxPersistedIds) {
        final trimmed = result.toList();
        return trimmed
            .sublist(trimmed.length - maxPersistedIds)
            .toSet();
      }
      return result;
    } on Object {
      // Fail open on corrupt or unreadable cache so startup never crashes.
      return <String>{};
    }
  }

  @override
  void saveExcludedIds(Set<String> ids) {
    final cleaned = <String>[];
    final seen = <String>{};
    for (final raw in ids) {
      final clean = raw.trim();
      if (clean.isNotEmpty && seen.add(clean)) {
        cleaned.add(clean);
      }
    }
    final capped = cleaned.length > maxPersistedIds
        ? cleaned.sublist(cleaned.length - maxPersistedIds)
        : cleaned;
    final payload = <String, dynamic>{
      'version': schemaVersion,
      'ids': capped,
    };
    writeAtomicPrivateFile(
      File(filePath),
      '${jsonEncode(payload)}\n',
      isDirSecured: () => _dirSecured,
      markDirSecured: () => _dirSecured = true,
      tmpPrefix: '.excluded_ids.',
    );
  }
}

class InMemoryContentExclusionStore implements ContentExclusionStoreInterface {
  InMemoryContentExclusionStore([Set<String>? initialIds])
    : _ids = Set<String>.from(initialIds ?? const <String>{});

  Set<String> _ids;

  @override
  Set<String> loadExcludedIds() => Set<String>.from(_ids);

  @override
  void saveExcludedIds(Set<String> ids) {
    _ids = Set<String>.from(ids);
  }
}
