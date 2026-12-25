import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/content_exclusion_service.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/content_exclusion_store.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:delfan_linux/features/home/category_list_screen.dart';
import 'package:delfan_linux/features/home/collection_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart'
    show InMemoryConfigStore, InMemoryHistoryStore, StubApi, StubExternalPlayer;

class _SeeAllAndExclusionApi extends StubApi {
  final List<SearchQuery> categorySearches = <SearchQuery>[];
  final List<int> collectionPagesRequested = <int>[];

  @override
  Future<VitrinData> getVitrin() async => const VitrinData(
    newMediaYearFrom: '2025',
    newMediaYearTo: '2026',
    vige: [
      MediaItem(videoId: 'kr-hero', title: 'Korean Hero Show', year: '2026'),
      MediaItem(videoId: 'us-feat', title: 'US Featured Movie', year: '2026'),
    ],
    updatedSerie: [
      MediaItem(videoId: 'jp-ser', title: 'Tokyo Anime Series', year: '2026'),
      MediaItem(videoId: 'uk-ser', title: 'UK Updated Series', year: '2026'),
    ],
    newMovies: [
      MediaItem(videoId: 'us-mov', title: 'US New Movie', year: '2026'),
    ],
    newSeries: [
      MediaItem(videoId: 'us-ser', title: 'US New Series', year: '2026'),
    ],
    nostalgy: [
      MediaItem(videoId: 'us-old', title: 'Classic US Film', year: '1999'),
    ],
    collections: [
      CollectionItem(id: 'col-1', title: 'Action Pack'),
    ],
    genres: [
      GenreOption(id: '2', name: 'اکشن'),
      GenreOption(id: '883', name: 'انیمه'),
      GenreOption(id: '38', name: 'هندی'),
    ],
    countries: [
      CountryOption(id: '1', name: 'آمریکا'),
      CountryOption(id: '10', name: 'کره جنوبی'),
      CountryOption(id: '9', name: 'ژاپن'),
    ],
  );

  @override
  Future<MediaPage> getMediaList({
    required bool isMovie,
    String origin = '2',
    String dub = '',
    int page = 1,
  }) async {
    if (isMovie) {
      if (page == 1) {
        return const MediaPage(
          items: [
            MediaItem(videoId: 'kr-mov-1', title: 'Korean Movie 1'),
            MediaItem(videoId: 'us-mov-p1', title: 'US Catalog Movie P1'),
          ],
          isEnd: false,
        );
      }
      return const MediaPage(
        items: [
          MediaItem(videoId: 'us-mov-p2', title: 'US Catalog Movie P2'),
        ],
        isEnd: true,
      );
    }
    return const MediaPage(
      items: [
        MediaItem(videoId: 'jp-ser', title: 'Tokyo Anime Series'),
        MediaItem(videoId: 'uk-ser', title: 'UK Updated Series'),
      ],
      isEnd: true,
    );
  }

  @override
  Future<CollectionPage> getCollections({int page = 1}) async {
    collectionPagesRequested.add(page);
    if (page == 1) {
      return const CollectionPage(
        items: [
          CollectionItem(id: 'col-1', title: 'Action Pack'),
          CollectionItem(id: 'col-2', title: 'Sci-Fi Vault'),
        ],
        isEnd: false,
      );
    }
    return const CollectionPage(
      items: [
        CollectionItem(id: 'col-3', title: 'Oscar Winners'),
      ],
      isEnd: true,
    );
  }

  @override
  Future<MediaPage> getCollectionMovies(
    String collectionId, {
    int page = 1,
  }) async {
    return const MediaPage(
      items: [
        MediaItem(videoId: 'kr-hero', title: 'Korean Hero Show'),
        MediaItem(videoId: 'us-feat', title: 'US Featured Movie'),
      ],
      isEnd: true,
    );
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    return VideoDetails(
      videoId: videoId,
      title: 'Details $videoId',
      isMovie: true,
      country: 'آمریکا',
      genre: 'اکشن',
      cdn: const CdnRewriteParts(),
      relatedMovies: const [
        MediaItem(videoId: 'kr-hero', title: 'Korean Hero Show'),
        MediaItem(videoId: 'us-old', title: 'Classic US Film'),
      ],
    );
  }

  @override
  Future<MediaPage> search(SearchQuery query) async {
    // Track user/category searches separately from exclusion index probes.
    final isExclusionProbe =
        query.country == '10' ||
        query.country == '9' ||
        query.country == '6' ||
        query.country == '13' ||
        query.genre == '883' ||
        query.genre == '38';
    if (!isExclusionProbe) {
      categorySearches.add(query);
    }

    if (query.country == '10' && query.page == 1) {
      return const MediaPage(
        items: [
          MediaItem(videoId: 'kr-hero', title: 'Korean Hero Show'),
          MediaItem(videoId: 'kr-mov-1', title: 'Korean Movie 1'),
        ],
        isEnd: true,
      );
    }
    if (query.genre == '883' && query.page == 1) {
      return const MediaPage(
        items: [
          MediaItem(videoId: 'jp-ser', title: 'Tokyo Anime Series'),
        ],
        isEnd: true,
      );
    }
    if (isExclusionProbe) {
      return const MediaPage(items: [], isEnd: true);
    }
    if (query.query.toLowerCase().contains('korean')) {
      return const MediaPage(
        items: [
          MediaItem(videoId: 'kr-hero', title: 'Korean Hero Show'),
          MediaItem(videoId: 'kr-mov-1', title: 'Korean Movie 1'),
        ],
        isEnd: true,
      );
    }
    if (query.genre == '851') {
      return MediaPage(
        items: query.page == 1
            ? const [
                MediaItem(videoId: 'us-feat', title: 'US Featured Movie'),
                MediaItem(videoId: 'us-bf-1', title: 'US Backfill 1'),
              ]
            : const [
                MediaItem(videoId: 'us-feat-p2', title: 'US Featured P2'),
              ],
        isEnd: query.page >= 2,
      );
    }
    if (query.sortBy == 'LastUpdatedSerie') {
      return const MediaPage(
        items: [
          MediaItem(videoId: 'jp-ser', title: 'Tokyo Anime Series'),
          MediaItem(videoId: 'uk-ser', title: 'UK Updated Series'),
          MediaItem(videoId: 'ca-ser', title: 'Canada Updated Series'),
        ],
        isEnd: true,
      );
    }
    return const MediaPage(
      items: [
        MediaItem(videoId: 'cat-item-1', title: 'Category Item 1'),
      ],
      isEnd: true,
    );
  }
}

AppStateController _makeController({
  required _SeeAllAndExclusionApi api,
  required InMemoryConfigStore cfgStore,
  ContentExclusionStoreInterface? exclStore,
}) {
  final exclusionService = ApiContentExclusionService(
    api: api,
    store: exclStore ?? InMemoryContentExclusionStore(),
  );
  return AppStateController(
    api: api,
    configStore: cfgStore,
    historyStore: InMemoryHistoryStore(),
    contentExclusionService: exclusionService,
    externalPlayer: StubExternalPlayer(),
  );
}

Widget _wrapApp(AppStateController controller) {
  return ChangeNotifierProvider<AppStateController>.value(
    value: controller,
    child: const DelfanApp(),
  );
}

void main() {
  testWidgets(
    'See All buttons open every Home category with exact queries, paginate, and support nested back stack',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _SeeAllAndExclusionApi();
      final cfgStore = InMemoryConfigStore()
        ..save(
          const DelfanConfig(
            androidId: '0123456789abcdef',
            uiLocale: 'en',
            excludeAsianAndAnime: true,
          ),
        );
      final controller = _makeController(api: api, cfgStore: cfgStore);
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_wrapApp(controller));
      await tester.pumpAndSettle();

      // Verify all 6 See All buttons map to exact API calls.
      final cases = <(HomeCategoryKind, String)>[
        (HomeCategoryKind.featured, 'genre:851'),
        (HomeCategoryKind.updatedSeries, 'sort:LastUpdatedSerie'),
        (HomeCategoryKind.newMovies, 'movie:2025-2026'),
        (HomeCategoryKind.newSeries, 'serie:2025-2026'),
        (HomeCategoryKind.nostalgia, 'genre:881'),
      ];

      Finder verticalHomeList() => find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;

      for (final (kind, expectedTag) in cases) {
        api.categorySearches.clear();
        final btn = find.byKey(ValueKey('home_see_all_${kind.name}'));
        await tester.scrollUntilVisible(
          btn,
          250,
          scrollable: verticalHomeList(),
        );
        await tester.pumpAndSettle();
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(CategoryListScreen), findsOneWidget);
        expect(api.categorySearches, isNotEmpty);
        final last = api.categorySearches.first;
        switch (expectedTag) {
          case 'genre:851':
            expect(last.genre, '851');
            expect(last.sortBy, 'NewMovie');
          case 'sort:LastUpdatedSerie':
            expect(last.mediaType, 'serie');
            expect(last.sortBy, 'LastUpdatedSerie');
          case 'movie:2025-2026':
            expect(last.mediaType, 'movie');
            expect(last.yearFrom, '2025');
            expect(last.yearTo, '2026');
            expect(last.sortBy, 'NewMovie');
          case 'serie:2025-2026':
            expect(last.mediaType, 'serie');
            expect(last.yearFrom, '2025');
            expect(last.yearTo, '2026');
            expect(last.sortBy, 'NewMovie');
          case 'genre:881':
            expect(last.genre, '881');
            expect(last.sortBy, 'NewMovie');
        }

        await tester.tap(find.byKey(const ValueKey('category_back_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(CategoryListScreen), findsNothing);
      }

      // Collections See All -> Load More -> Open Collection -> Open Details -> Back chain.
      final colBtn = find.byKey(
        ValueKey('home_see_all_${HomeCategoryKind.collections.name}'),
      );
      await tester.scrollUntilVisible(
        colBtn,
        250,
        scrollable: verticalHomeList(),
      );
      await tester.pumpAndSettle();
      await tester.tap(colBtn);
      await tester.pumpAndSettle();

      expect(api.collectionPagesRequested, [1]);
      expect(find.text('Action Pack'), findsOneWidget);
      expect(find.text('Sci-Fi Vault'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('category_load_more_btn')));
      await tester.pumpAndSettle();
      expect(api.collectionPagesRequested, [1, 2]);
      expect(find.text('Oscar Winners'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('category_collection_col-2')));
      await tester.pumpAndSettle();
      expect(find.byType(CollectionScreen), findsOneWidget);
      // Excluded title hidden inside Collection; non-excluded shown.
      expect(find.byKey(const ValueKey('card_open_us-feat')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_open_kr-hero')), findsNothing);

      // Tap movie inside Collection -> Details hides excluded related movie.
      await tester.tap(find.byKey(const ValueKey('card_open_us-feat')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('card_open_us-old')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_open_kr-hero')), findsNothing);

      // Back: Details -> Collection -> All Collections -> Home.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CollectionScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('collection_back_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(CategoryListScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('category_back_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(CategoryListScreen), findsNothing);
    },
  );

  testWidgets(
    'exclusion hides Korean/Japanese/Anime across Home/Movies/Series/Backfill, leaves Search unfiltered, and toggles in Settings',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _SeeAllAndExclusionApi();
      final cfgStore = InMemoryConfigStore()
        ..save(
          const DelfanConfig(
            androidId: '0123456789abcdef',
            uiLocale: 'en',
            excludeAsianAndAnime: true,
          ),
        );
      final controller = _makeController(api: api, cfgStore: cfgStore);
      await controller.initialize();
      await tester.pump();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_wrapApp(controller));
      await tester.pumpAndSettle();

      // Home excludes Korean/Japanese items and Anime/Indian genre chips.
      expect(find.text('Korean Hero Show'), findsNothing);
      expect(find.text('Tokyo Anime Series'), findsNothing);
      expect(find.byKey(const ValueKey('home_genre_chip_883')), findsNothing);
      expect(find.byKey(const ValueKey('home_genre_chip_38')), findsNothing);
      expect(find.byKey(const ValueKey('home_genre_chip_2')), findsOneWidget);
      // Backfill filled Featured & Updated Series shelves cleanly.
      expect(find.byKey(const ValueKey('card_open_us-bf-1')), findsOneWidget);
      final caCard = find.byKey(const ValueKey('card_open_ca-ser'));
      await tester.scrollUntilVisible(
        caCard,
        250,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(caCard, findsOneWidget);

      // Movies tab auto-tops-up across page 1 & page 2 because page 1 had an excluded item.
      controller.selectSection(AppSection.movies);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('card_open_kr-mov-1')), findsNothing);
      expect(find.byKey(const ValueKey('card_open_us-mov-p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_open_us-mov-p2')), findsOneWidget);

      // Search STILL returns excluded Korean items unfiltered!
      await controller.runSearch(reset: true, quickText: 'korean');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('card_open_kr-hero')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_open_kr-mov-1')), findsOneWidget);

      // Search filter options still retain Korea/Japan/Anime.
      expect(
        controller.filterOptions.countries.any((c) => c.id == '10'),
        isTrue,
      );
      expect(
        controller.filterOptions.genres.any((g) => g.id == '883'),
        isTrue,
      );

      // Toggle OFF in Settings -> excluded titles reappear immediately.
      controller.selectSection(AppSection.settings);
      await tester.pumpAndSettle();
      final sw = find.byKey(
        const ValueKey('settings_exclude_asian_anime_switch'),
      );
      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(controller.excludeAsianAndAnime, isFalse);

      controller.selectSection(AppSection.home);
      await tester.pumpAndSettle();
      expect(find.text('Korean Hero Show'), findsWidgets);
      expect(find.byKey(const ValueKey('home_genre_chip_883')), findsOneWidget);

      // Toggle back ON -> hidden again.
      controller.setExcludeAsianAndAnime(true);
      await tester.pumpAndSettle();
      expect(find.text('Korean Hero Show'), findsNothing);
    },
  );

  for (final locale in const ['en', 'fa']) {
    testWidgets('zero overflow at 360x740 ($locale) on Home, CategoryListScreen, and Settings', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _SeeAllAndExclusionApi();
      final cfgStore = InMemoryConfigStore()
        ..save(
          DelfanConfig(
            androidId: '0123456789abcdef',
            uiLocale: locale,
            excludeAsianAndAnime: true,
          ),
        );
      final controller = _makeController(api: api, cfgStore: cfgStore);
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_wrapApp(controller));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await controller.openHomeCategory(HomeCategoryKind.collections);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      controller.closeCategory();
      controller.selectSection(AppSection.settings);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('empty filtered page with !isEnd shows Load More on Category, Catalog, and Collection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = _AllExcludedFirstFourPagesApi();
    final exclStore = InMemoryContentExclusionStore(<String>{
      'ex-1',
      'ex-2',
      'ex-3',
      'ex-4',
    });
    final cfgStore = InMemoryConfigStore()
      ..save(
        const DelfanConfig(
          androidId: '0123456789abcdef',
          uiLocale: 'en',
          excludeAsianAndAnime: true,
        ),
      );
    final controller = AppStateController(
      api: api,
      configStore: cfgStore,
      historyStore: InMemoryHistoryStore(),
      libraryStore: InMemoryLibraryStore(),
      contentExclusionService: ApiContentExclusionService(
        api: api,
        store: exclStore,
        excludedCountryIds: const <String>{},
        excludedGenreIds: const <String>{},
      ),
      externalPlayer: StubExternalPlayer(),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrapApp(controller));
    await tester.pumpAndSettle();

    // CategoryListScreen: pages 1-4 excluded -> shows Load More button -> tap reveals page 5.
    await controller.openHomeCategory(HomeCategoryKind.featured);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('category_load_more_btn')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('category_load_more_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card_open_ok-cat-5')), findsOneWidget);
    controller.closeCategory();

    // CatalogScreen (Movies): pages 1-4 excluded -> Load More -> page 5.
    controller.selectSection(AppSection.movies);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('movies_load_more_empty_btn')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('movies_load_more_empty_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card_open_ok-mov-5')), findsOneWidget);

    // CollectionScreen: pages 1-4 excluded -> Load More -> page 5.
    await controller.openCollection(
      const CollectionItem(id: 'col-ex', title: 'Mixed Collection'),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('collection_load_more_empty_btn')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('collection_load_more_empty_btn')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('card_open_ok-col-5')), findsOneWidget);
  });
}

class _AllExcludedFirstFourPagesApi extends StubApi {
  @override
  Future<VitrinData> getVitrin() async => const VitrinData();

  MediaPage _paged(int page, String okId) {
    if (page <= 4) {
      return MediaPage(
        items: [MediaItem(videoId: 'ex-$page', title: 'Excluded $page')],
        isEnd: false,
      );
    }
    return MediaPage(
      items: [MediaItem(videoId: okId, title: 'Visible $okId')],
      isEnd: true,
    );
  }

  @override
  Future<MediaPage> search(SearchQuery query) async =>
      _paged(query.page, 'ok-cat-${query.page}');

  @override
  Future<MediaPage> getMediaList({
    required bool isMovie,
    String origin = '2',
    String dub = '',
    int page = 1,
  }) async => _paged(page, 'ok-mov-$page');

  @override
  Future<MediaPage> getCollectionMovies(
    String collectionId, {
    int page = 1,
  }) async => _paged(page, 'ok-col-$page');
}
