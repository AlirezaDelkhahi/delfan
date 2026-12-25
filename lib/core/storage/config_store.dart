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
  static const Set<String> _validTitleLanguages = <String>{'auto', 'fa', 'en'};
  static const Set<String> _validPlayers = <String>{
    'builtin',
    'vlc',
    'mpv',
    'custom',
  };
  static const Set<String> _validPreferredQualities = <String>{
    'auto',
    '1080',
    '720',
    '480',
  };
  static const Set<String> _validPreferredTracks = <String>{
    'auto',
    'sub',
    'dub',
  };
  static const Set<String> _validSubtitleSizes = <String>{
    'small',
    'medium',
    'large',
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

      var titleLanguage =
          (raw['title_language'] ?? 'auto').toString().trim().toLowerCase();
      if (!_validTitleLanguages.contains(titleLanguage)) {
        titleLanguage = 'auto';
      }

      var defaultPlayer =
          (raw['default_player'] ?? 'builtin').toString().trim().toLowerCase();
      if (!_validPlayers.contains(defaultPlayer)) {
        defaultPlayer = 'builtin';
      }

      var preferredQuality =
          (raw['preferred_quality'] ?? 'auto').toString().trim().toLowerCase();
      if (!_validPreferredQualities.contains(preferredQuality)) {
        preferredQuality = 'auto';
      }

      var preferredTrack =
          (raw['preferred_track'] ?? 'auto').toString().trim().toLowerCase();
      if (!_validPreferredTracks.contains(preferredTrack)) {
        preferredTrack = 'auto';
      }

      var subtitleSize =
          (raw['subtitle_size'] ?? 'medium').toString().trim().toLowerCase();
      if (!_validSubtitleSizes.contains(subtitleSize)) {
        subtitleSize = 'medium';
      }

      final excludeAsianAndAnime = raw['exclude_asian_and_anime'] is bool
          ? raw['exclude_asian_and_anime'] as bool
          : true;

      final config = DelfanConfig(
        androidId: androidId,
        userName: (raw['user_name'] ?? '').toString(),
        token: (raw['token'] ?? '').toString(),
        baseUrl: baseUrl,
        uiLocale: uiLocale,
        titleLanguage: titleLanguage,
        defaultPlayer: defaultPlayer,
        customPlayerPath: (raw['custom_player_path'] ?? '').toString(),
        preferredQuality: preferredQuality,
        preferredTrack: preferredTrack,
        subtitleSize: subtitleSize,
        dismissedUpdateVersion:
            (raw['dismissed_update_version'] ?? '').toString().trim(),
        excludeAsianAndAnime: excludeAsianAndAnime,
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
