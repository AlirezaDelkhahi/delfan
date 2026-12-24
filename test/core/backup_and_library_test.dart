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
      expect(parsed['app'], 'delfan');
      expect(parsed['schema_version'], 1);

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

      // Existing item preserved on merge.
      expect(targetLib.isSaved('99'), isTrue);
      expect(targetLib.isSaved('10'), isTrue);
      expect(targetLib.isLiked('20'), isTrue);
      expect(targetLib.loadRecentSearches(), ['Inception']);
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

      // Replace mode clears prior local items.
      service.importJson(
        exported,
        configStore: targetConfig,
        libraryStore: targetLib,
        historyStore: targetHistory,
        merge: false,
      );
      expect(targetLib.isSaved('99'), isFalse);
      expect(targetLib.isSaved('10'), isTrue);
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
