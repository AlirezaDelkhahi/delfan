import 'dart:convert';
import 'dart:io';

import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/protocol.dart';
import 'package:delfan_linux/core/storage/config_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('FileConfigStore', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('delfan_cfg_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('creates default config with 16-hex android_id and 0600 permissions', () {
      final cfgDir = Directory(p.join(tempDir.path, 'sub', 'delfan-linux'));
      final cfgPath = p.join(cfgDir.path, 'config.json');
      final store = FileConfigStore(filePath: cfgPath);

      final cfg = store.load();
      expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(cfg.androidId), isTrue);
      expect(cfg.baseUrl, defaultBaseUrl);
      expect(cfg.userName, isEmpty);
      expect(cfg.token, isEmpty);
      expect(cfg.uiLocale, 'fa');
      expect(cfg.defaultPlayer, 'builtin');
      expect(File(cfgPath).existsSync(), isTrue);

      if (Platform.isLinux) {
        final fileStat = File(cfgPath).statSync();
        expect(fileStat.mode & 0x1FF, 0x180); // 0600
        final dirStat = cfgDir.statSync();
        expect(dirStat.mode & 0x1FF, 0x1C0); // 0700
      }
    });

    test('loads legacy Python CLI config.json and preserves credentials', () {
      final cfgPath = p.join(tempDir.path, 'config.json');
      File(cfgPath).writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'android_id': '0123456789abcdef',
          'user_name': '09120000000',
          'token': 'legacy_test_token_12345',
          'base_url': 'http://mirror.example.org',
        }),
      );

      final store = FileConfigStore(filePath: cfgPath);
      final cfg = store.load();
      expect(cfg.androidId, '0123456789abcdef');
      expect(cfg.userName, '09120000000');
      expect(cfg.token, 'legacy_test_token_12345');
      expect(cfg.baseUrl, 'http://mirror.example.org');
      expect(cfg.uiLocale, 'fa');
      expect(cfg.defaultPlayer, 'builtin');
    });

    test('repairs invalid base_url and missing android_id and redacts token in toString', () {
      final cfgPath = p.join(tempDir.path, 'config.json');
      File(cfgPath).writeAsStringSync(
        jsonEncode(<String, dynamic>{
          'android_id': '  ',
          'user_name': '09120000000',
          'token': 'super_secret_token',
          'base_url': 'ftp://bad.scheme',
        }),
      );

      final store = FileConfigStore(filePath: cfgPath);
      final cfg = store.load();
      expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(cfg.androidId), isTrue);
      expect(cfg.baseUrl, defaultBaseUrl);
      expect(cfg.toString(), isNot(contains('super_secret_token')));
      expect(cfg.toString(), contains('***'));
    });

    test('throws DelfanException on malformed JSON', () {
      final cfgPath = p.join(tempDir.path, 'config.json');
      File(cfgPath).writeAsStringSync('{not valid json');
      final store = FileConfigStore(filePath: cfgPath);
      expect(store.load, throwsA(isA<DelfanException>()));
    });
  });
}
