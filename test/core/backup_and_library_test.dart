import 'dart:convert';
import 'dart:io';

import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/player/link_preference.dart';
import 'package:delfan_linux/core/storage/backup_service.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/history_store.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/core/storage/library_store.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _TestConfigStore implements ConfigStoreInterface {
  _TestConfigStore(this.current);
  DelfanConfig current;

  @override
  DelfanConfig load() => current;

  @override
  void save(DelfanConfig config) => current = config;
}

void main() {
  group('FileLibraryStore', () {
    test('persists saved, liked, and deduplicated capped recent searches', () {
      final tmp = Directory.systemTemp.createTempSync('delfan_lib_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = p.join(tmp.path, 'library.json');

      final store = FileLibraryStore(filePath: path);
      store.setSaved(
        const MediaItem(videoId: 'm1', title: 'Movie 1', isMovie: true),
        saved: true,
      );
      store.setLiked(
        const MediaItem(videoId: 's1', title: 'Series 1', isMovie: false),
        liked: true,
      );

      for (var i = 0; i < 10; i++) {
        store.addRecentSearch('Query $i');
      }
      store.addRecentSearch('query 5'); // case-insensitive dedup, moves to front

      final reloaded = FileLibraryStore(filePath: path);
      expect(reloaded.isSaved('m1'), isTrue);
      expect(reloaded.isLiked('s1'), isTrue);
      final searches = reloaded.loadRecentSearches();
      expect(searches.length, 8);
      expect(searches.first.toLowerCase(), 'query 5');

      reloaded.removeRecentSearch('Query 5');
      expect(reloaded.loadRecentSearches().any((e) => e.toLowerCase() == 'query 5'), isFalse);
      reloaded.clearRecentSearches();
      expect(reloaded.loadRecentSearches(), isEmpty);
    });

    test('persists series_episode_counts with validation and cap, and normalizes trimmed IDs on replaceAll', () {
      final tmp = Directory.systemTemp.createTempSync('delfan_lib_ep_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = p.join(tmp.path, 'library.json');

      final store = FileLibraryStore(filePath: path);
      store.setSeriesEpisodeCount('', 5);
      store.setSeriesEpisodeCount('   ', 5);
      store.setSeriesEpisodeCount('s1', 0);
      store.setSeriesEpisodeCount('s1', -3);
      expect(store.loadAllSeriesEpisodeCounts(), isEmpty);

      store.setSeriesEpisodeCount('  s1  ', 10);
      final beforeMtime = File(path).statSync().modified;
      // Setting the exact same value should be a no-op.
      store.setSeriesEpisodeCount('s1', 10);
      expect(File(path).statSync().modified, beforeMtime);

      store.setSeriesEpisodeCount('s2', 24);
      final reloaded = FileLibraryStore(filePath: path);
      expect(reloaded.getSeriesEpisodeCount('s1'), 10);
      expect(reloaded.getSeriesEpisodeCount('  s2 '), 24);
      expect(reloaded.loadAllSeriesEpisodeCounts(), {'s1': 10, 's2': 24});

      // Cap at 1000 entries.
      final many = <String, int>{
        for (var i = 0; i < 1005; i++) 'series_$i': i + 1,
      };
      reloaded.replaceAll(
        saved: const [MediaItem(videoId: '  m9  ', title: 'Trimmed', isMovie: true)],
        liked: const [MediaItem(videoId: '  l9  ', title: 'Trimmed Liked', isMovie: false)],
        recentSearches: const ['  dune  '],
        seriesEpisodeCounts: many,
      );
      expect(reloaded.loadSaved().single.videoId, 'm9');
      expect(reloaded.isSaved('m9'), isTrue);
      expect(reloaded.loadLiked().single.videoId, 'l9');
      expect(reloaded.isLiked('l9'), isTrue);
      expect(reloaded.loadAllSeriesEpisodeCounts().length, 1000);

      // Keeping existing counts when seriesEpisodeCounts is omitted.
      final freshStore = FileLibraryStore(filePath: path);
      freshStore.replaceAll(
        saved: const [],
        liked: const [],
        recentSearches: const [],
      );
      expect(freshStore.loadAllSeriesEpisodeCounts().length, 1000);

      // InMemoryLibraryStore also normalizes trimmed IDs on replaceAll.
      final mem = InMemoryLibraryStore();
      mem.replaceAll(
        saved: const [MediaItem(videoId: '  m1  ', title: 'M1', isMovie: true)],
        liked: const [MediaItem(videoId: '  s1  ', title: 'S1', isMovie: false)],
        recentSearches: const ['  test  '],
        seriesEpisodeCounts: const {'  s1  ': 12, 'bad': 0, '  ': 5},
      );
      expect(mem.loadSaved().single.videoId, 'm1');
      expect(mem.loadLiked().single.videoId, 's1');
      expect(mem.getSeriesEpisodeCount('s1'), 12);
      expect(mem.loadAllSeriesEpisodeCounts(), {'s1': 12});
    });
  });

  group('DelfanBackupService', () {
    const service = DelfanBackupService();

    test('exports and imports cleanly without leaking or overwriting secrets', () {
      final sourceConfig = _TestConfigStore(
        const DelfanConfig(
          androidId: 'SECRET_DEVICE_ID',
          userName: '09120000000',
          token: 'SUPER_SECRET_TOKEN',
          baseUrl: 'https://mirror.secret.example/',
          uiLocale: 'en',
          defaultPlayer: 'vlc',
          customPlayerPath: '/custom/player',
          preferredQuality: '720',
          preferredTrack: 'sub',
          subtitleSize: 'large',
        ),
      );
      final sourceLib = InMemoryLibraryStore();
      sourceLib.setSaved(
        const MediaItem(videoId: '10', title: 'Saved Film', isMovie: true),
        saved: true,
      );
      sourceLib.setLiked(
        const MediaItem(videoId: '20', title: 'Liked Show', isMovie: false),
        liked: true,
      );
      sourceLib.addRecentSearch('Inception');
      sourceLib.setSeriesEpisodeCount('20', 12);
      sourceLib.setSeriesEpisodeCount('30', 8);

      final tmp = Directory.systemTemp.createTempSync('delfan_backup_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final sourceHistory = FileHistoryStore(filePath: p.join(tmp.path, 'h1.json'));
      sourceHistory.markLinkWatched('10', 'l1');
      sourceHistory.saveProgress(
        WatchProgressEntry(
          mediaId: '20',
          title: 'Liked Show',
          isMovie: false,
          linkId: 'ep2',
          positionSeconds: 120,
          durationSeconds: 1200,
          updatedAt: DateTime.utc(2026, 12, 25),
        ),
      );

      final exported = service.exportJson(
        config: sourceConfig.load(),
        libraryStore: sourceLib,
        historyStore: sourceHistory,
      );

      // Must NEVER include secrets or device identifiers.
      expect(exported, isNot(contains('SUPER_SECRET_TOKEN')));
      expect(exported, isNot(contains('09120000000')));
      expect(exported, isNot(contains('SECRET_DEVICE_ID')));
      expect(exported, isNot(contains('mirror.secret.example')));
      expect(exported, isNot(contains('/custom/player')));

      final parsed = jsonDecode(exported) as Map<String, dynamic>;
      expect(parsed['app'], 'fanoos');
      expect(parsed['schema_version'], 1);
      expect(parsed['series_episode_counts'], {'20': 12, '30': 8});

      // Inject malicious secret keys into preferences to verify import ignores them.
      (parsed['preferences'] as Map<String, dynamic>)['token'] = 'EVIL_TOKEN';
      (parsed['preferences'] as Map<String, dynamic>)['android_id'] = 'EVIL_ID';
      (parsed['preferences'] as Map<String, dynamic>)['user_name'] = 'EVIL_USER';

      final targetConfig = _TestConfigStore(
        const DelfanConfig(
          androidId: 'KEEP_DEVICE_ID',
          userName: 'KEEP_USER',
          token: 'KEEP_TOKEN',
          baseUrl: 'https://keep.example/',
          customPlayerPath: '/keep/path',
        ),
      );
      final targetLib = InMemoryLibraryStore();
      targetLib.setSaved(
        const MediaItem(videoId: '99', title: 'Existing Saved', isMovie: true),
        saved: true,
      );
      targetLib.setSeriesEpisodeCount('20', 10); // smaller than incoming 12
      targetLib.setSeriesEpisodeCount('30', 15); // larger than incoming 8
      targetLib.setSeriesEpisodeCount('99', 6); // only in target
      final targetHistory = FileHistoryStore(filePath: p.join(tmp.path, 'h2.json'));

      final summary = service.importJson(
        jsonEncode(parsed),
        configStore: targetConfig,
        libraryStore: targetLib,
        historyStore: targetHistory,
        merge: true,
      );
      expect(summary.savedCount, 1);
      expect(summary.likedCount, 1);
      expect(summary.watchedMediaCount, 1);
      expect(summary.continueWatchingCount, 1);
      expect(summary.recentSearchesCount, 1);

      // Existing item preserved on merge; series_episode_counts takes max.
      expect(targetLib.isSaved('99'), isTrue);
      expect(targetLib.isSaved('10'), isTrue);
      expect(targetLib.isLiked('20'), isTrue);
      expect(targetLib.loadRecentSearches(), ['Inception']);
      expect(targetLib.getSeriesEpisodeCount('20'), 12);
      expect(targetLib.getSeriesEpisodeCount('30'), 15);
      expect(targetLib.getSeriesEpisodeCount('99'), 6);
      expect(targetHistory.isLinkWatched('10', 'l1'), isTrue);
      expect(targetHistory.getEntry('20')?.positionSeconds, 120);

      // Secrets untouched, safe preferences updated.
      final after = targetConfig.load();
      expect(after.androidId, 'KEEP_DEVICE_ID');
      expect(after.userName, 'KEEP_USER');
      expect(after.token, 'KEEP_TOKEN');
      expect(after.baseUrl, 'https://keep.example/');
      expect(after.customPlayerPath, '/keep/path');
      expect(after.uiLocale, 'en');
      expect(after.defaultPlayer, 'vlc');
      expect(after.preferredQuality, '720');
      expect(after.preferredTrack, 'sub');
      expect(after.subtitleSize, 'large');

      // Replace mode clears prior local items and replaces episode counts.
      service.importJson(
        exported,
        configStore: targetConfig,
        libraryStore: targetLib,
        historyStore: targetHistory,
        merge: false,
      );
      expect(targetLib.isSaved('99'), isFalse);
      expect(targetLib.isSaved('10'), isTrue);
      expect(targetLib.getSeriesEpisodeCount('99'), isNull);
      expect(targetLib.getSeriesEpisodeCount('20'), 12);
      expect(targetLib.getSeriesEpisodeCount('30'), 8);
    });

    test('imports legacy backups without series_episode_counts', () {
      final cfg = _TestConfigStore(const DelfanConfig(androidId: 'id'));
      final lib = InMemoryLibraryStore();
      lib.setSeriesEpisodeCount('s1', 7);
      final tmp = Directory.systemTemp.createTempSync('delfan_backup_legacy_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final hist = FileHistoryStore(filePath: p.join(tmp.path, 'h.json'));

      const legacyJson = '''
{
  "app": "delfan",
  "schema_version": 1,
  "saved": [{"video_id": "m1", "title": "Legacy Movie", "is_movie": true}],
  "liked": [],
  "recent_searches": []
}
''';
      service.importJson(
        legacyJson,
        configStore: cfg,
        libraryStore: lib,
        historyStore: hist,
        merge: true,
      );
      expect(lib.isSaved('m1'), isTrue);
      expect(lib.getSeriesEpisodeCount('s1'), 7);

      service.importJson(
        legacyJson,
        configStore: cfg,
        libraryStore: lib,
        historyStore: hist,
        merge: false,
      );
      expect(lib.loadAllSeriesEpisodeCounts(), isEmpty);

      // Verify legacy local filename fallback works when fanoos-backup.json is absent.
      final legacyFile = File(p.join(tmp.path, DelfanBackupService.legacyBackupFileName))
        ..writeAsStringSync(legacyJson);
      expect(legacyFile.existsSync(), isTrue);
      final readBack = service.readBackupFileIfExists(
        configFilePath: p.join(tmp.path, 'config.json'),
      );
      expect(readBack, contains('"Legacy Movie"'));
    });

    test('rejects invalid schema or oversized payloads', () {
      final cfg = _TestConfigStore(const DelfanConfig(androidId: 'id'));
      final lib = InMemoryLibraryStore();
      final tmp = Directory.systemTemp.createTempSync('delfan_backup_bad_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final hist = FileHistoryStore(filePath: p.join(tmp.path, 'h.json'));

      expect(
        () => service.importJson(
          '{"app":"other","schema_version":1}',
          configStore: cfg,
          libraryStore: lib,
          historyStore: hist,
        ),
        throwsFormatException,
      );
      expect(
        () => service.importJson(
          '{"app":"delfan","schema_version":99}',
          configStore: cfg,
          libraryStore: lib,
          historyStore: hist,
        ),
        throwsFormatException,
      );
      final tooLarge = 'a' * (DelfanBackupService.maxImportBytes + 10);
      expect(
        () => service.importJson(
          tooLarge,
          configStore: cfg,
          libraryStore: lib,
          historyStore: hist,
        ),
        throwsFormatException,
      );
    });
  });

  group('pickPreferredLink', () {
    const links = <MediaLink>[
      MediaLink(
        id: '1',
        name: '۱۰۸۰p دوبله فارسی',
        link: 'https://cdn/1080-dub.mkv',
        btnPlayOnline: 'TFF',
      ),
      MediaLink(
        id: '2',
        name: '720p زیرنویس چسبیده',
        link: 'https://cdn/720-sub.mkv',
        btnPlayOnline: 'TFF',
      ),
      MediaLink(
        id: '3',
        name: '480p Subbed',
        link: 'https://cdn/480-sub.mkv',
        btnPlayOnline: 'TFF',
      ),
      MediaLink(
        id: '4',
        name: '1080p SoftSub',
        link: 'https://cdn/1080-sub-disabled.mkv',
        btnPlayOnline: 'FFF',
      ),
    ];

    test('matches quality and Persian/English track hints while skipping disabled links', () {
      expect(
        pickPreferredLink(
          links,
          preferredQuality: 'auto',
          preferredTrack: 'auto',
        )?.id,
        '1',
      );
      expect(
        pickPreferredLink(
          links,
          preferredQuality: '720',
          preferredTrack: 'sub',
        )?.id,
        '2',
      );
      expect(
        pickPreferredLink(
          links,
          preferredQuality: '1080',
          preferredTrack: 'dub',
        )?.id,
        '1',
      );
      expect(
        pickPreferredLink(
          links,
          preferredQuality: '480',
          preferredTrack: 'auto',
        )?.id,
        '3',
      );
    });
  });
}
