import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../api/delfan_exceptions.dart';
import '../api/protocol.dart';
import 'config_store_interface.dart';
import 'file_permissions.dart';

String defaultConfigFilePath() {
  final home = Platform.environment['HOME'] ?? Directory.current.path;
  return p.join(home, '.config', 'delfan-linux', 'config.json');
}

String _generateAndroidId() {
  final rnd = Random.secure();
  final buf = StringBuffer();
  for (var i = 0; i < 8; i++) {
    buf.write(rnd.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}

class FileConfigStore implements ConfigStoreInterface {
  FileConfigStore({String? filePath})
    : filePath = filePath ?? defaultConfigFilePath();

  final String filePath;
  bool _dirSecured = false;

  static const Set<String> _validLocales = <String>{'fa', 'en'};
  static const Set<String> _validPlayers = <String>{
    'builtin',
    'vlc',
    'mpv',
    'custom',
  };

  @override
  DelfanConfig load() {
    final file = File(filePath);
    var needsSave = false;

    if (file.existsSync()) {
      final Object? raw;
      try {
        raw = jsonDecode(file.readAsStringSync());
      } on Object catch (exc) {
        throw DelfanException('Failed to read config at $filePath: $exc');
      }
      if (raw is! Map) {
        throw DelfanException(
          'Invalid config format at $filePath: expected JSON object',
        );
      }

      var androidId = (raw['android_id'] ?? '').toString().trim();
      if (androidId.isEmpty) {
        androidId = _generateAndroidId();
        needsSave = true;
      }

      var baseUrl = (raw['base_url'] ?? '').toString().trim();
      if (baseUrl.isEmpty || !isValidHttpUrl(baseUrl)) {
        baseUrl = defaultBaseUrl;
        needsSave = true;
      }

      var uiLocale = (raw['ui_locale'] ?? 'fa').toString().trim().toLowerCase();
      if (!_validLocales.contains(uiLocale)) {
        uiLocale = 'fa';
      }

      var defaultPlayer =
          (raw['default_player'] ?? 'builtin').toString().trim().toLowerCase();
      if (!_validPlayers.contains(defaultPlayer)) {
        defaultPlayer = 'builtin';
      }

      final config = DelfanConfig(
        androidId: androidId,
        userName: (raw['user_name'] ?? '').toString(),
        token: (raw['token'] ?? '').toString(),
        baseUrl: baseUrl,
        uiLocale: uiLocale,
        defaultPlayer: defaultPlayer,
        customPlayerPath: (raw['custom_player_path'] ?? '').toString(),
      );
      if (needsSave) {
        save(config);
      }
      return config;
    }

    final initial = DelfanConfig(
      androidId: _generateAndroidId(),
      baseUrl: defaultBaseUrl,
    );
    save(initial);
    return initial;
  }

  @override
  void save(DelfanConfig config) {
    const encoder = JsonEncoder.withIndent('  ');
    writeAtomicPrivateFile(
      File(filePath),
      '${encoder.convert(config.toJson())}\n',
      isDirSecured: () => _dirSecured,
      markDirSecured: () => _dirSecured = true,
      tmpPrefix: '.config.',
    );
  }
}
