import 'dart:io';

import 'package:delfan_linux/core/storage/history_store.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('FileHistoryStore', () {
    late Directory tempDir;
    late FileHistoryStore store;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('delfan_hist_test_');
      store = FileHistoryStore(filePath: p.join(tempDir.path, 'history.json'));
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('saves and sorts continue watching entries by most recent first', () {
      final older = WatchProgressEntry(
        mediaId: '101',
        title: 'Older Film',
        isMovie: true,
        linkId: 'L1',
        positionSeconds: 120,
        durationSeconds: 3600,
        updatedAt: DateTime.utc(2026, 11, 20, 10),
      );
      final newer = WatchProgressEntry(
        mediaId: '202',
        title: 'Newer Serie',
        isMovie: false,
        linkId: 'L9',
        seasonTitle: 'Season 1',
        qualityLabel: 'E01 1080p',
        positionSeconds: 600,
        durationSeconds: 2400,
        updatedAt: DateTime.utc(2026, 11, 22, 12),
      );

      store.saveProgress(older);
      store.saveProgress(newer);

      final items = store.loadContinueWatching();
      expect(items.length, 2);
      expect(items.first.mediaId, '202');
      expect(items.last.mediaId, '101');
      expect(store.getEntry('202')?.positionSeconds, 600);
      expect(store.isLinkWatched('202', 'L9'), isFalse);
    });

    test('auto-marks link as watched and removes from continue watching at >=90%', () {
      final started = WatchProgressEntry(
        mediaId: '303',
        title: 'Almost Done',
        isMovie: true,
        linkId: 'L303',
        positionSeconds: 500,
        durationSeconds: 1000,
        updatedAt: DateTime.utc(2026, 11, 22, 12),
      );
      store.saveProgress(started);
      expect(store.loadContinueWatching().length, 1);

      final finished = WatchProgressEntry(
        mediaId: '303',
        title: 'Almost Done',
        isMovie: true,
        linkId: 'L303',
        positionSeconds: 920,
        durationSeconds: 1000,
        updatedAt: DateTime.utc(2026, 11, 22, 13),
      );
      store.saveProgress(finished);

      expect(store.loadContinueWatching(), isEmpty);
      expect(store.isLinkWatched('303', 'L303'), isTrue);
    });

    test('removeEntry and clear manage stored progress cleanly', () {
      store.saveProgress(
        WatchProgressEntry(
          mediaId: '404',
          title: 'Sample',
          isMovie: true,
          linkId: 'L4',
          positionSeconds: 50,
          durationSeconds: 500,
          updatedAt: DateTime.utc(2026, 11, 22),
        ),
      );
      store.markLinkWatched('404', 'L4');
      expect(store.isLinkWatched('404', 'L4'), isTrue);

      store.removeEntry('404');
      expect(store.loadContinueWatching(), isEmpty);
      expect(store.isLinkWatched('404', 'L4'), isTrue);

      store.clear();
      expect(store.isLinkWatched('404', 'L4'), isFalse);
    });

    test('markWatched with zero duration does not add to continue watching and preserves cache consistency', () {
      store.saveProgress(
        WatchProgressEntry(
          mediaId: '505',
          title: 'Zero Duration Completed',
          isMovie: true,
          linkId: 'L5',
          positionSeconds: 0,
          durationSeconds: 0,
          updatedAt: DateTime.utc(2026, 11, 22),
        ),
        markWatched: true,
      );

      expect(store.loadContinueWatching(), isEmpty);
      expect(store.isLinkWatched('505', 'L5'), isTrue);

      // Re-reading from a second store instance confirms atomic disk persistence.
      final reloaded = FileHistoryStore(filePath: store.filePath);
      expect(reloaded.loadContinueWatching(), isEmpty);
      expect(reloaded.isLinkWatched('505', 'L5'), isTrue);
    });
  });
}
