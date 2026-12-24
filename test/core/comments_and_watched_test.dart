import 'dart:io';

import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/storage/history_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CommentItem.fromMap', () {
    test('parses live Delfan API schema including spoiler and admin reply', () {
      final item = CommentItem.fromMap(<String, dynamic>{
        'id': 4978351,
        'name': 'Morteza.bargbidi',
        'des': 'عالی بود!',
        'des_admin': 'ممنون از نظر شما',
        'sal': '۱۴۰۵/۰۹/۳۰ ۰۰:۱۹',
        'spoyl': '1',
      });
      expect(item.id, '4978351');
      expect(item.name, 'Morteza.bargbidi');
      expect(item.comment, 'عالی بود!');
      expect(item.adminReply, 'ممنون از نظر شما');
      expect(item.date, '۱۴۰۵/۰۹/۳۰ ۰۰:۱۹');
      expect(item.isSpoiler, isTrue);
    });

    test('falls back to legacy keys and treats empty/0/F spoyl as false', () {
      final legacy = CommentItem.fromMap(<String, dynamic>{
        'name_user': 'Ali',
        'comment_des': 'Legacy text',
        'date': '2026-01-01',
        'spoyl': '0',
      });
      expect(legacy.name, 'Ali');
      expect(legacy.comment, 'Legacy text');
      expect(legacy.date, '2026-01-01');
      expect(legacy.isSpoiler, isFalse);

      expect(CommentItem.fromMap({'des': 'x', 'spoyl': ''}).isSpoiler, isFalse);
      expect(CommentItem.fromMap({'des': 'x', 'spoyl': 'F'}).isSpoiler, isFalse);

      // Empty primary keys fall back cleanly to legacy keys.
      final emptyPrimary = CommentItem.fromMap(<String, dynamic>{
        'name_user': '',
        'name': 'Fallback Name',
        'des': '',
        'comment_des': 'Fallback Body',
        'sal': '  ',
        'date': '2026-02-02',
        'des_admin': '',
        'admin_reply': 'Fallback Admin',
      });
      expect(emptyPrimary.name, 'Fallback Name');
      expect(emptyPrimary.comment, 'Fallback Body');
      expect(emptyPrimary.date, '2026-02-02');
      expect(emptyPrimary.adminReply, 'Fallback Admin');
    });
  });

  group('FileHistoryStore manual watched toggles', () {
    test('marks and unmarks single and season links and prunes empty entries', () {
      final tmp = Directory.systemTemp.createTempSync('delfan_hist_toggle_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = p.join(tmp.path, 'history.json');

      final store = FileHistoryStore(filePath: path);
      store.markLinksWatched('series1', <String>['ep1', 'ep2', 'ep3']);
      expect(store.isLinkWatched('series1', 'ep1'), isTrue);
      expect(store.watchedLinksFor('series1'), {'ep1', 'ep2', 'ep3'});

      store.unmarkLinkWatched('series1', 'ep2');
      expect(store.isLinkWatched('series1', 'ep2'), isFalse);
      expect(store.watchedLinksFor('series1'), {'ep1', 'ep3'});

      store.unmarkLinksWatched('series1', <String>['ep1', 'ep3']);
      expect(store.loadAllWatchedLinks().containsKey('series1'), isFalse);

      final reloaded = FileHistoryStore(filePath: path);
      expect(reloaded.watchedLinksFor('series1'), isEmpty);
    });
  });
}
