import 'dart:io';

import 'package:delfan_linux/core/api/content_exclusion.dart';
import 'package:delfan_linux/core/api/content_exclusion_service.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/storage/backup_service.dart';
import 'package:delfan_linux/core/storage/config_store.dart';
import 'package:delfan_linux/core/storage/content_exclusion_store.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../features/details_selection_test.dart'
    show InMemoryConfigStore, InMemoryHistoryStore, StubApi;

class _TrackingExclusionApi extends StubApi {
  final List<SearchQuery> searchCalls = <SearchQuery>[];
  final Map<String, List<MediaItem>> pagesByKey = <String, List<MediaItem>>{};
  final Set<String> failingCountries = <String>{};

  @override
  Future<MediaPage> search(SearchQuery query) async {
    searchCalls.add(query);
    if (failingCountries.contains(query.country)) {
      throw Exception('Simulated network error');
    }
    final key =
        'c:${query.country}|g:${query.genre}|t:${query.mediaType}|s:${query.sortBy}|p:${query.page}';
    final items = pagesByKey[key] ?? const <MediaItem>[];
    return MediaPage(items: items, isEnd: items.isEmpty);
  }
}

VideoDetails _details({
  required String id,
  String country = '',
  String genre = '',
  String description = '',
}) {
  return VideoDetails(
    videoId: id,
    title: 'Title $id',
    isMovie: true,
    country: country,
    genre: genre,
    description: description,
    cdn: const CdnRewriteParts(),
  );
}

void main() {
  group('content_exclusion predicates', () {
    test('isExcludedGenreOption matches IDs and Persian/English labels only', () {
      expect(
        isExcludedGenreOption(const GenreOption(id: '883', name: 'انیمه')),
        isTrue,
      );
      expect(
        isExcludedGenreOption(const GenreOption(id: '38', name: 'هندی')),
        isTrue,
      );
      expect(
        isExcludedGenreOption(const GenreOption(id: '999', name: 'Anime')),
        isTrue,
      );
      expect(
        isExcludedGenreOption(const GenreOption(id: '998', name: 'Indian')),
        isTrue,
      );
      expect(
        isExcludedGenreOption(const GenreOption(id: '997', name: 'Bollywood')),
        isTrue,
      );
      expect(
        isExcludedGenreOption(const GenreOption(id: '2', name: 'اکشن')),
        isFalse,
      );
      expect(
        isExcludedGenreOption(const GenreOption(id: '5', name: 'Drama')),
        isFalse,
      );
    });

    test('isExcludedDetails matches structured fields and metadata lines', () {
      expect(
        isExcludedDetails(_details(id: '1', country: 'کره جنوبی')),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '2', country: 'آمریکا - ژاپن')),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '3', country: 'China')),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '4', country: 'هندوستان')),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '5', genre: 'انیمیشن - انیمه')),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '6', genre: 'Bollywood, Drama')),
        isTrue,
      );
      expect(
        isExcludedDetails(
          _details(
            id: '7',
            description: 'کیفیت عالی\nمحصول : کره جنوبی\nخلاصه داستان: خوب',
          ),
        ),
        isTrue,
      );
      expect(
        isExcludedDetails(
          _details(
            id: '8',
            description: 'کشور: ژاپن - آمریکا\nژانر: درام',
          ),
        ),
        isTrue,
      );
      expect(
        isExcludedDetails(
          _details(
            id: '9',
            description: 'ژانر: انیمه\nمحصول: فرانسه',
          ),
        ),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '10', country: 'آمریکا • ژاپن')),
        isTrue,
      );
      expect(
        isExcludedDetails(_details(id: '11', country: 'آمریکا – کره جنوبی')),
        isTrue,
      );
      expect(
        isExcludedDetails(
          _details(id: '12', description: 'كشور: ژاپن\n• ژانرها: درام'),
        ),
        isTrue,
      );
      expect(
        isExcludedDetails(
          _details(id: '13', description: '• کشور سازنده: هندوستان'),
        ),
        isTrue,
      );
      expect(
        isExcludedDetails(
          _details(id: '14', description: '• ژانرها : اکشن؛ انیمه'),
        ),
        isTrue,
      );
    });

    test('isExcludedDetails does NOT falsely exclude prose mentioning Korean hardsubs', () {
      final avengers = _details(
        id: '69745',
        country: 'آمریکا',
        genre: 'اکشن - علمی تخیلی',
        description:
            'توجه: این نسخه دارای کیفیت صداوتصویر متوسط با هاردساب کره ای می باشد\n'
            'محصول : آمریکا\n'
            'ژانر : اکشن - ماجراجویی - علمی تخیلی\n'
            'خلاصه داستان: قهرمانان باید متحد شوند.',
      );
      expect(isExcludedDetails(avengers), isFalse);
    });
  });

  group('FileContentExclusionStore', () {
    test('persists IDs round-trip, caps size, and fails open on corrupt JSON', () {
      final tmpDir = Directory.systemTemp.createTempSync('delfan_excl_store_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });
      final path = p.join(tmpDir.path, 'excluded_ids.json');
      final store = FileContentExclusionStore(filePath: path);

      expect(store.loadExcludedIds(), isEmpty);

      store.saveExcludedIds(<String>{'101', ' 102 ', '', '103'});
      expect(store.loadExcludedIds(), <String>{'101', '102', '103'});

      final many = <String>{
        for (var i = 0; i < FileContentExclusionStore.maxPersistedIds + 25; i++)
          'id_$i',
      };
      store.saveExcludedIds(many);
      final reloaded = store.loadExcludedIds();
      expect(reloaded.length, FileContentExclusionStore.maxPersistedIds);
      expect(reloaded.contains('id_0'), isFalse);
      expect(
        reloaded.contains(
          'id_${FileContentExclusionStore.maxPersistedIds + 24}',
        ),
        isTrue,
      );

      File(path).writeAsStringSync('{corrupt-json');
      expect(store.loadExcludedIds(), isEmpty);

      // Oversized cache file fails open without throwing.
      File(path).writeAsStringSync(
        '{"version":1,"ids":["${'x' * (FileContentExclusionStore.maxFileBytes + 16)}"]}',
      );
      expect(store.loadExcludedIds(), isEmpty);
    });
  });

  group('ApiContentExclusionService', () {
    test('hydrates from store, warms up, expands lazily, tolerates query failures, and records details', () async {
      final store = InMemoryContentExclusionStore(<String>{'preloaded-1'});
      final api = _TrackingExclusionApi();
      api.failingCountries.add('6'); // China query fails; others must succeed.
      api.pagesByKey['c:10|g:|t:serie|s:LastUpdatedSerie|p:1'] = const [
        MediaItem(videoId: 'kr-s1', title: 'KR Series 1'),
      ];
      api.pagesByKey['c:9|g:|t:|s:NewMovie|p:1'] = const [
        MediaItem(videoId: 'jp-m1', title: 'JP Movie 1'),
      ];
      api.pagesByKey['c:|g:883|t:|s:NewMovie|p:1'] = const [
        MediaItem(videoId: 'anime-1', title: 'Anime 1'),
      ];
      api.pagesByKey['c:13|g:|t:movie|s:NewMovie|p:1'] = const [
        MediaItem(videoId: 'in-m1', title: 'IN Movie 1'),
      ];
      api.pagesByKey['c:13|g:|t:movie|s:NewMovie|p:2'] = const [
        MediaItem(videoId: 'in-m2', title: 'IN Movie 2'),
      ];

      final service = ApiContentExclusionService(
        api: api,
        store: store,
        maxSessionPages: 4,
      );

      expect(service.isExcluded('preloaded-1'), isTrue);
      expect(service.isExcluded('us-1'), isFalse);

      final warmChanged = await service.warmUp(depth: 1);
      expect(warmChanged, isTrue);
      expect(service.isExcluded('kr-s1'), isTrue);
      expect(service.isExcluded('jp-m1'), isTrue);
      expect(service.isExcluded('anime-1'), isTrue);
      expect(store.loadExcludedIds(), containsAll(<String>{
        'preloaded-1',
        'kr-s1',
        'jp-m1',
        'anime-1',
      }));

      final expandChanged = await service.expandForPage(
        1,
        isMovie: true,
        sortBy: 'NewMovie',
      );
      expect(expandChanged, isTrue);
      expect(service.isExcluded('in-m1'), isTrue);
      expect(service.isExcluded('in-m2'), isTrue);

      final callCountAfterFirstExpand = api.searchCalls.length;
      // Calling expandForPage(1, isMovie: true) again skips all succeeded pages
      // and only retries the previously failed China query ('6').
      await service.expandForPage(1, isMovie: true, sortBy: 'NewMovie');
      final retried = api.searchCalls.sublist(callCountAfterFirstExpand);
      expect(retried.length, 1);
      expect(retried.single.country, '6');

      // recordDetails adds excluded title and ignores non-excluded titles.
      expect(
        service.recordDetails(
          _details(id: 'us-hero', country: 'آمریکا', genre: 'اکشن'),
        ),
        isFalse,
      );
      expect(
        service.recordDetails(
          _details(id: 'kr-new', country: 'کره جنوبی'),
        ),
        isTrue,
      );
      expect(service.isExcluded('kr-new'), isTrue);
      expect(store.loadExcludedIds(), contains('kr-new'));

      service.resetSessionCursors();
    });

    test('coalesces overlapping warmUp and expandForPage probes without duplicate POSTs', () async {
      final api = _TrackingExclusionApi();
      final service = ApiContentExclusionService(
        api: api,
        store: InMemoryContentExclusionStore(),
        excludedCountryIds: const <String>{'10'},
        excludedGenreIds: const <String>{},
      );

      await Future.wait(<Future<bool>>[
        service.warmUp(depth: 1),
        service.expandForPage(1, isMovie: false, sortBy: 'LastUpdatedSerie'),
      ]);

      final overlapCalls = api.searchCalls.where(
        (q) =>
            q.country == '10' &&
            q.mediaType == 'serie' &&
            q.sortBy == 'LastUpdatedSerie' &&
            q.page == 1,
      );
      expect(overlapCalls.length, 1);
    });
  });

  group('config & backup exclusion preference', () {
    test('defaults to true, persists false/true, and round-trips through backup JSON', () {
      final tmpDir = Directory.systemTemp.createTempSync('delfan_cfg_excl_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });
      final cfgStore = FileConfigStore(
        filePath: p.join(tmpDir.path, 'config.json'),
      );
      final initial = cfgStore.load();
      expect(initial.excludeAsianAndAnime, isTrue);

      cfgStore.save(initial.copyWith(excludeAsianAndAnime: false));
      expect(cfgStore.load().excludeAsianAndAnime, isFalse);

      const backupService = DelfanBackupService();
      final libStore = InMemoryLibraryStore();
      final histStore = InMemoryHistoryStore();
      final jsonText = backupService.exportJson(
        config: cfgStore.load(),
        libraryStore: libStore,
        historyStore: histStore,
      );
      expect(jsonText, contains('"exclude_asian_and_anime": false'));

      final targetCfgStore = InMemoryConfigStore();
      expect(targetCfgStore.load().excludeAsianAndAnime, isTrue);
      backupService.importJson(
        jsonText,
        configStore: targetCfgStore,
        libraryStore: InMemoryLibraryStore(),
        historyStore: InMemoryHistoryStore(),
      );
      expect(targetCfgStore.load().excludeAsianAndAnime, isFalse);
    });
  });
}
