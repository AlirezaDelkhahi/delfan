import 'dart:io';

import 'package:delfan_linux/core/storage/config_store.dart';
import 'package:delfan_linux/core/storage/content_exclusion_store.dart';
import 'package:delfan_linux/core/storage/history_store.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/core/storage/library_store.dart';
import 'package:delfan_linux/core/storage/storage_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('resolveStoragePaths', () {
    test('preserves Linux desktop ~/.config paths when not mobile', () async {
      var providerCalled = false;
      final paths = await resolveStoragePaths(
        isMobileOverride: false,
        supportDirProvider: () async {
          providerCalled = true;
          return Directory('/tmp/unused');
        },
      );

      expect(providerCalled, isFalse);
      expect(paths.configPath, defaultConfigFilePath());
      expect(paths.historyPath, defaultHistoryFilePath());
      expect(paths.libraryPath, defaultLibraryFilePath());
      expect(paths.excludedIdsPath, defaultExcludedIdsFilePath());
      expect(
        paths.configPath,
        endsWith(p.join('.config', 'delfan-linux', 'config.json')),
      );
      expect(
        paths.historyPath,
        endsWith(p.join('.config', 'delfan-linux', 'history.json')),
      );
      expect(
        paths.libraryPath,
        endsWith(p.join('.config', 'delfan-linux', 'library.json')),
      );
      expect(
        paths.excludedIdsPath,
        endsWith(p.join('.config', 'delfan-linux', 'excluded_ids.json')),
      );
    });

    test('resolves app support directory paths on mobile and persists stores', () async {
      final tmpDir = Directory.systemTemp.createTempSync('delfan_mobile_paths_');
      addTearDown(() {
        if (tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      });

      final paths = await resolveStoragePaths(
        isMobileOverride: true,
        supportDirProvider: () async => tmpDir,
      );

      expect(paths.configPath, p.join(tmpDir.path, 'config.json'));
      expect(paths.historyPath, p.join(tmpDir.path, 'history.json'));
      expect(paths.libraryPath, p.join(tmpDir.path, 'library.json'));
      expect(paths.excludedIdsPath, p.join(tmpDir.path, 'excluded_ids.json'));

      final configStore = FileConfigStore(filePath: paths.configPath);
      final loadedConfig = configStore.load();
      expect(loadedConfig.androidId, isNotEmpty);
      expect(File(paths.configPath).existsSync(), isTrue);

      final historyStore = FileHistoryStore(filePath: paths.historyPath);
      historyStore.saveProgress(
        WatchProgressEntry(
          mediaId: 'm1',
          title: 'Mobile Film',
          posterUrl: '',
          isMovie: true,
          linkId: 'l1',
          qualityLabel: '1080p',
          positionSeconds: 120,
          durationSeconds: 600,
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      expect(File(paths.historyPath).existsSync(), isTrue);
      expect(historyStore.getEntry('m1')?.positionSeconds, 120);
    });

    test('resolveSubtitleCacheDir returns null on desktop and delfan-subs on mobile', () async {
      expect(
        await resolveSubtitleCacheDir(
          isMobileOverride: false,
          tempDirProvider: () async => Directory('/tmp/unused'),
        ),
        isNull,
      );

      final tmpDir = Directory('/tmp/delfan_cache_test');
      final subDir = await resolveSubtitleCacheDir(
        isMobileOverride: true,
        tempDirProvider: () async => tmpDir,
      );
      expect(subDir?.path, p.join(tmpDir.path, 'delfan-subs'));
    });

    test('useAppSupportOverride routes Windows/app-support paths independently of mobile', () async {
      final tmpDir = Directory('/tmp/delfan_win_support_test');
      final winPaths = await resolveStoragePaths(
        useAppSupportOverride: true,
        supportDirProvider: () async => tmpDir,
      );
      expect(winPaths.configPath, p.join(tmpDir.path, 'config.json'));
      expect(winPaths.historyPath, p.join(tmpDir.path, 'history.json'));
      expect(winPaths.libraryPath, p.join(tmpDir.path, 'library.json'));
      expect(winPaths.excludedIdsPath, p.join(tmpDir.path, 'excluded_ids.json'));

      var providerCalled = false;
      final linuxPaths = await resolveStoragePaths(
        useAppSupportOverride: false,
        supportDirProvider: () async {
          providerCalled = true;
          return tmpDir;
        },
      );
      expect(providerCalled, isFalse);
      expect(linuxPaths.configPath, defaultConfigFilePath());
      expect(linuxPaths.historyPath, defaultHistoryFilePath());
      expect(linuxPaths.libraryPath, defaultLibraryFilePath());
      expect(linuxPaths.excludedIdsPath, defaultExcludedIdsFilePath());
    });
  });
}
