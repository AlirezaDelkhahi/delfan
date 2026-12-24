import 'dart:math' show Random;

import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/player/download_handoff.dart';
import 'package:delfan_linux/core/player/stream_url_resolver.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:delfan_linux/core/update/external_url_launcher.dart';
import 'package:delfan_linux/features/details/details_screen.dart';
import 'package:delfan_linux/features/home/home_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart'
    show InMemoryConfigStore, InMemoryHistoryStore, StubApi, StubExternalPlayer;

const _savedSeriesItem = MediaItem(
  videoId: 's200',
  title: 'Severance',
  year: '2025',
  imdb: '8.8',
  isMovie: false,
);

const _likedSeriesItem = MediaItem(
  videoId: 's201',
  title: 'Slow Horses',
  year: '2025',
  imdb: '8.4',
  isMovie: false,
);

const _featuredMovieItem = MediaItem(
  videoId: 'm100',
  title: 'Dune: Part Two',
  year: '2024',
  imdb: '8.6',
  isMovie: true,
);

const _secondMovieItem = MediaItem(
  videoId: 'm101',
  title: 'Arrival',
  year: '2016',
  imdb: '7.9',
  isMovie: true,
);

class _DiscoveryApi extends StubApi {
  _DiscoveryApi({this.longContent = false})
    : super(initialSession: const UserSession(loggedIn: false));

  final bool longContent;
  final List<SearchQuery> searchQueries = <SearchQuery>[];

  SearchQuery get lastSearchQuery => searchQueries.last;

  static const _genres = <GenreOption>[
    GenreOption(id: '42', name: 'علمي تخيلي'),
    GenreOption(id: '7', name: 'كمدي'),
  ];

  static const _countries = <CountryOption>[
    CountryOption(id: '1', name: 'آمريكا'),
    CountryOption(id: '98', name: 'ايران'),
  ];

  @override
  Future<VitrinData> getVitrin() async => VitrinData(
    homeMsg: longContent
        ? 'High quality streaming with Persian subtitles and multi-track audio'
        : 'Stream free titles locally',
    genres: _genres,
    countries: _countries,
    vige: [
      longContent
          ? const MediaItem(
              videoId: 'm100',
              title:
                  'Very Long Featured Movie Title For Compact Mobile Layout Verification',
              year: '2024',
              imdb: '8.6',
              isMovie: true,
            )
          : _featuredMovieItem,
    ],
    updatedSerie: [
      longContent
          ? const MediaItem(
              videoId: 's200',
              title:
                  'Very Long Updated Series Title For Compact 360x740 Overflow Checks',
              year: '2025',
              imdb: '8.8',
              isMovie: false,
            )
          : _savedSeriesItem,
      _likedSeriesItem,
      const MediaItem(
        videoId: 's999',
        title: 'Unsaved Show',
        year: '2025',
        imdb: '7.5',
        isMovie: false,
      ),
    ],
    newMovies: const [_secondMovieItem],
    newSeries: const [
      MediaItem(
        videoId: 's202',
        title: 'Andor',
        year: '2025',
        imdb: '8.6',
        isMovie: false,
      ),
    ],
  );

  @override
  Future<FilterOptionsData> getFilterOptions() async =>
      const FilterOptionsData(genres: _genres, countries: _countries);

  @override
  Future<MediaPage> search(SearchQuery query) async {
    searchQueries.add(query);
    return const MediaPage(
      items: [_featuredMovieItem, _secondMovieItem],
      isEnd: true,
    );
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    if (videoId == 's200' || videoId == 's201' || videoId == 's202' || videoId == 's999') {
      final title = longContent
          ? 'Very Long Series Title For 360x740 Responsive Details Header Testing'
          : switch (videoId) {
              's200' => 'Severance',
              's201' => 'Slow Horses',
              's202' => 'Andor',
              _ => 'Unsaved Show',
            };
      return VideoDetails(
        videoId: videoId,
        title: title,
        year: '2025',
        imdb: '8.8',
        genre: 'علمی تخیلی، کمدی',
        country: 'آمریکا، ایران',
        stateSerie: longContent ? 'در حال پخش' : 'Ongoing',
        description: longContent
            ? 'Extended synopsis text verifying that compact phone layouts wrap cleanly without horizontal or vertical RenderFlex overflow in LTR and RTL.'
            : 'Mark leads a team whose memories have been surgically divided.',
        isMovie: false,
        cdn: const CdnRewriteParts(),
        casts: [
          CastItem(
            id: 'c1',
            name: longContent
                ? 'Adam Scott With Very Long Display Name'
                : 'Adam Scott',
            actionUser: 'Mark S.',
          ),
          const CastItem(
            id: 'c2',
            name: 'Britt Lower',
            actionUser: 'Helly R.',
          ),
        ],
        seasons: [
          Season(
            sessionTitle: longContent ? 'فصل اول' : 'Season 1',
            links: [
              MediaLink(
                id: 'ep1',
                name: longContent
                    ? 'Episode 1 - 1080p Full HD Subtitled Extended Label'
                    : 'Ep 1 - 1080p',
                videoSize: '1.2 GB',
                link: 'https://origin.test/play.php?id=ep1',
                btnPlayOnline: 'TFF',
              ),
              MediaLink(
                id: 'ep2',
                name: longContent
                    ? 'Episode 2 - 1080p Full HD Subtitled Extended Label'
                    : 'Ep 2 - 1080p',
                videoSize: '1.3 GB',
                link: 'https://origin.test/play.php?id=ep2',
                btnPlayOnline: 'TFF',
              ),
            ],
          ),
        ],
      );
    }

    return VideoDetails(
      videoId: videoId,
      title: videoId == 'm101' ? 'Arrival' : 'Dune: Part Two',
      year: videoId == 'm101' ? '2016' : '2024',
      imdb: videoId == 'm101' ? '7.9' : '8.6',
      genre: 'علمی تخیلی، کمدی',
      country: 'آمریکا',
      description: 'Feature film synopsis.',
      isMovie: true,
      cdn: const CdnRewriteParts(),
      casts: const [
        CastItem(
          id: 'c1',
          name: 'Timothee Chalamet',
          actionUser: 'Paul Atreides',
        ),
      ],
      movieLinks: const [
        MediaLink(
          id: 'mv_free',
          name: '720p Free',
          videoSize: '900 MB',
          link: 'https://origin.test/play.php?id=mv_free',
          btnPlayOnline: 'TFF',
        ),
        MediaLink(
          id: 'mv_vip',
          name: '1080p VIP',
          videoSize: '2.1 GB',
          link: 'https://origin.test/play.php?id=mv_vip',
          btnPlayOnline: 'TTT',
        ),
      ],
    );
  }
}

class _FakeUrlLauncher implements ExternalUrlLauncherInterface {
  final List<String> openedUrls = <String>[];
  final List<String> openedImdbUrls = <String>[];
  final List<({String url, String? title})> openedDownloadUrls =
      <({String url, String? title})>[];

  @override
  Future<bool> openUrl(String url) async {
    openedUrls.add(url);
    return true;
  }

  @override
  Future<bool> openImdbUrl(String url) async {
    openedImdbUrls.add(url);
    return true;
  }

  @override
  Future<bool> openDownloadUrl(String url, {String? title}) async {
    openedDownloadUrls.add((url: url, title: title));
    return true;
  }
}

Future<AppStateController> _pumpApp(
  WidgetTester tester, {
  required _DiscoveryApi api,
  required InMemoryLibraryStore libraryStore,
  required InMemoryHistoryStore historyStore,
  required _FakeUrlLauncher urlLauncher,
  String uiLocale = 'en',
  StreamUrlResolver? streamUrlResolver,
}) async {
  final configStore = InMemoryConfigStore()
    ..current = DelfanConfig(androidId: 'id123456', uiLocale: uiLocale);
  final controller = AppStateController(
    api: api,
    configStore: configStore,
    historyStore: historyStore,
    libraryStore: libraryStore,
    externalPlayer: StubExternalPlayer(),
    externalUrlLauncher: urlLauncher,
    streamUrlResolver: streamUrlResolver,
  );
  await controller.initialize();
  await tester.pumpWidget(
    ChangeNotifierProvider<AppStateController>.value(
      value: controller,
      child: const DelfanApp(enableNativePlayerEngine: false),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _scrollDetailsTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byType(DetailsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(finder, 250, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'New Episode Alerts shelf shows saved/liked updated series, dismisses, and auto-acknowledges on Details open',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final library = InMemoryLibraryStore()
        ..setSaved(_savedSeriesItem, saved: true)
        ..setLiked(_likedSeriesItem, liked: true);
      final controller = await _pumpApp(
        tester,
        api: _DiscoveryApi(),
        libraryStore: library,
        historyStore: InMemoryHistoryStore(),
        urlLauncher: _FakeUrlLauncher(),
      );

      final shelf = find.byKey(const ValueKey('home_new_episodes_shelf'));
      expect(shelf, findsOneWidget);
      expect(
        find.byKey(const ValueKey('dismiss_episode_alert_s200')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('dismiss_episode_alert_s201')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('dismiss_episode_alert_s999')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('dismiss_episode_alert_s200')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dismiss_episode_alert_s200')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('dismiss_episode_alert_s201')),
        findsOneWidget,
      );

      await controller.openDetails('s201');
      await tester.pumpAndSettle();
      expect(controller.watchlistUpdatedSeries, isEmpty);

      await tester.tap(find.byKey(const ValueKey('details_back_btn')));
      await tester.pumpAndSettle();
      expect(shelf, findsNothing);
    },
  );

  testWidgets(
    'Clickable genre, country, cast, and IMDb pills on Details run normalized searches and open IMDb',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = _DiscoveryApi();
      final urlLauncher = _FakeUrlLauncher();
      final controller = await _pumpApp(
        tester,
        api: api,
        libraryStore: InMemoryLibraryStore(),
        historyStore: InMemoryHistoryStore(),
        urlLauncher: urlLauncher,
      );

      // Genre pill 0: Persian 'علمی تخیلی' matches Arabic 'علمي تخيلي' (id '42').
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      final genrePill0 = find.byKey(const ValueKey('details_genre_pill_0'));
      await _scrollDetailsTo(tester, genrePill0);
      await tester.tap(genrePill0);
      await tester.pumpAndSettle();
      expect(controller.currentSection, AppSection.search);
      expect(controller.activeDetails, isNull);
      expect(api.lastSearchQuery.genre, '42');

      // Genre pill 1: Persian 'کمدی' matches Arabic 'كمدي' (id '7').
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      final genrePill1 = find.byKey(const ValueKey('details_genre_pill_1'));
      await _scrollDetailsTo(tester, genrePill1);
      await tester.tap(genrePill1);
      await tester.pumpAndSettle();
      expect(api.lastSearchQuery.genre, '7');

      // Country pill 0: Persian 'آمریکا' matches Arabic 'آمريكا' (id '1').
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      final countryPill0 = find.byKey(const ValueKey('details_country_pill_0'));
      await _scrollDetailsTo(tester, countryPill0);
      await tester.tap(countryPill0);
      await tester.pumpAndSettle();
      expect(controller.currentSection, AppSection.search);
      expect(api.lastSearchQuery.country, '1');

      // Cast tap 0 searches by actor name.
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      final castTap0 = find.byKey(const ValueKey('details_cast_tap_0'));
      await _scrollDetailsTo(tester, castTap0);
      await tester.tap(castTap0);
      await tester.pumpAndSettle();
      expect(controller.currentSection, AppSection.search);
      expect(api.lastSearchQuery.query, 'Adam Scott');

      // IMDb badge launches strict IMDb /find/ URL.
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      final imdbBadge = find.byKey(const ValueKey('details_imdb_badge'));
      await _scrollDetailsTo(tester, imdbBadge);
      await tester.tap(imdbBadge);
      await tester.pumpAndSettle();
      expect(urlLauncher.openedImdbUrls, const <String>[
        'https://www.imdb.com/find/?q=Severance+2025',
      ]);
    },
  );

  testWidgets(
    'Pick for Me prefers unwatched items and opens Details from Home, Library, and Search',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final history = InMemoryHistoryStore()
        ..markLinkWatched('m100', 'mv_free');
      final library = InMemoryLibraryStore()
        ..setSaved(_featuredMovieItem, saved: true)
        ..setSaved(_secondMovieItem, saved: true);
      final controller = await _pumpApp(
        tester,
        api: _DiscoveryApi(),
        libraryStore: library,
        historyStore: history,
        urlLauncher: _FakeUrlLauncher(),
      );

      // pickRandomFrom prefers unwatched over watched items.
      const pool = <MediaItem>[_featuredMovieItem, _secondMovieItem];
      for (var seed = 0; seed < 10; seed++) {
        final picked = controller.pickRandomFrom(pool, random: Random(seed));
        expect(picked?.videoId, 'm101');
      }

      // Home Pick for Me opens Details.
      final homeSurprise = find.byKey(const ValueKey('home_surprise_btn'));
      expect(homeSurprise, findsOneWidget);
      await tester.tap(homeSurprise);
      await tester.pumpAndSettle();
      expect(controller.activeDetails, isNotNull);
      expect(find.byType(DetailsScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('details_back_btn')));
      await tester.pumpAndSettle();

      // Library Pick for Me opens Details.
      controller.selectSection(AppSection.favorites);
      await tester.pumpAndSettle();
      final librarySurprise = find.byKey(
        const ValueKey('library_surprise_btn'),
      );
      expect(librarySurprise, findsOneWidget);
      await tester.tap(librarySurprise);
      await tester.pumpAndSettle();
      expect(controller.activeDetails, isNotNull);
      expect(find.byType(DetailsScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('details_back_btn')));
      await tester.pumpAndSettle();

      // Search Pick for Me opens Details.
      controller.selectSection(AppSection.search);
      await tester.pumpAndSettle();
      await controller.runSearch(reset: true);
      await tester.pumpAndSettle();
      final searchSurprise = find.byKey(const ValueKey('search_surprise_btn'));
      expect(searchSurprise, findsOneWidget);
      await tester.tap(searchSurprise);
      await tester.pumpAndSettle();
      expect(controller.activeDetails, isNotNull);
      expect(find.byType(DetailsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Series progress persists episode count, renders Details and Library badges, and quick-plays next unwatched episode',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final library = InMemoryLibraryStore()
        ..setSaved(_savedSeriesItem, saved: true);
      final controller = await _pumpApp(
        tester,
        api: _DiscoveryApi(),
        libraryStore: library,
        historyStore: InMemoryHistoryStore(),
        urlLauncher: _FakeUrlLauncher(),
      );

      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      expect(library.getSeriesEpisodeCount('s200'), 2);

      // Mark ep1 watched.
      final ep1Toggle = find.byKey(const ValueKey('link_toggle_watched_ep1'));
      await _scrollDetailsTo(tester, ep1Toggle);
      await tester.tap(ep1Toggle);
      await tester.pumpAndSettle();
      expect(controller.isLinkWatched('s200', 'ep1'), isTrue);
      expect(controller.isLinkWatched('s200', 'ep2'), isFalse);

      // Details progress badge displays "1 / 2 watched".
      final detailsProgress = find.byKey(
        const ValueKey('details_series_progress_badge'),
      );
      await _scrollDetailsTo(tester, detailsProgress);
      expect(detailsProgress, findsOneWidget);
      expect(
        find.descendant(
          of: detailsProgress,
          matching: find.text('1 / 2 watched'),
        ),
        findsOneWidget,
      );

      // Library card displays progress badge "1/2".
      controller.selectSection(AppSection.favorites);
      await tester.pumpAndSettle();
      final cardProgress = find.byKey(const ValueKey('card_progress_s200'));
      expect(cardProgress, findsOneWidget);
      expect(
        find.descendant(of: cardProgress, matching: find.text('1/2')),
        findsOneWidget,
      );

      // Back on Details, tapping Next Unwatched starts playback of ep2.
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      final nextBtn = find.byKey(
        const ValueKey('details_play_next_unwatched_btn'),
      );
      await _scrollDetailsTo(tester, nextBtn);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();
      expect(controller.activePlayback, isNotNull);
      expect(controller.activePlayback!.linkId, 'ep2');
      expect(
        controller.activePlayback!.streamUrl,
        'https://origin.test/play.php?id=ep2',
      );
    },
  );

  testWidgets(
    'Download handoff dialog resolves direct URL, copies URL/aria2c/curl, opens downloader, and gates VIP TTT links',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final clipboardEntries = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments;
          if (args is Map && args['text'] is String) {
            clipboardEntries.add(args['text'] as String);
          }
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      const resolvedDirectUrl = 'https://cdn.example.com/direct/Dune_720p.mkv';
      final expectedFilename = sanitizeDownloadFilename(
        'Dune: Part Two',
        streamUrl: resolvedDirectUrl,
      );
      final resolverCalls = <String>[];
      final urlLauncher = _FakeUrlLauncher();

      final controller = await _pumpApp(
        tester,
        api: _DiscoveryApi(),
        libraryStore: InMemoryLibraryStore(),
        historyStore: InMemoryHistoryStore(),
        urlLauncher: urlLauncher,
        streamUrlResolver: (rawUrl) async {
          resolverCalls.add(rawUrl);
          return resolvedDirectUrl;
        },
      );

      await controller.openDetails('m100');
      await tester.pumpAndSettle();

      // Playable TFF link opens dialog, resolves direct URL, copies commands, opens downloader.
      final freeDownloadBtn = find.byKey(
        const ValueKey('link_download_mv_free'),
      );
      await _scrollDetailsTo(tester, freeDownloadBtn);
      await tester.tap(freeDownloadBtn);
      await tester.pumpAndSettle();

      expect(resolverCalls, const <String>[
        'https://origin.test/play.php?id=mv_free',
      ]);
      expect(find.textContaining(resolvedDirectUrl), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('download_copy_url_btn')));
      await tester.pump();
      expect(clipboardEntries.last, resolvedDirectUrl);

      await tester.tap(find.byKey(const ValueKey('download_copy_aria2_btn')));
      await tester.pump();
      expect(
        clipboardEntries.last,
        buildAria2cDownloadCommand(
          resolvedDirectUrl,
          filename: expectedFilename,
        ),
      );

      await tester.tap(find.byKey(const ValueKey('download_copy_curl_btn')));
      await tester.pump();
      expect(
        clipboardEntries.last,
        buildCurlDownloadCommand(
          resolvedDirectUrl,
          filename: expectedFilename,
        ),
      );

      await tester.tap(find.byKey(const ValueKey('download_open_btn')));
      await tester.pumpAndSettle();
      expect(urlLauncher.openedDownloadUrls.length, 1);
      expect(urlLauncher.openedDownloadUrls.single.url, resolvedDirectUrl);

      final openDialog = find.byType(Dialog);
      if (openDialog.evaluate().isNotEmpty) {
        Navigator.of(tester.element(openDialog.first)).pop();
        await tester.pumpAndSettle();
      }

      // VIP-locked TTT link while logged out shows error and never displays download_open_btn.
      resolverCalls.clear();
      urlLauncher.openedDownloadUrls.clear();
      final vipDownloadBtn = find.byKey(const ValueKey('link_download_mv_vip'));
      await _scrollDetailsTo(tester, vipDownloadBtn);
      await tester.tap(vipDownloadBtn);
      await tester.pumpAndSettle();

      expect(resolverCalls, isEmpty);
      expect(
        find.textContaining('This link requires an account. Please log in first.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('download_open_btn')), findsNothing);
      expect(urlLauncher.openedDownloadUrls, isEmpty);
    },
  );

  for (final locale in const <String>['en', 'fa']) {
    testWidgets(
      'Phone 360x740 zero-overflow check in ${locale.toUpperCase()} (${locale == 'fa' ? 'RTL' : 'LTR'}) across Home, Library, Search, and Details',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final library = InMemoryLibraryStore()
          ..setSaved(_savedSeriesItem, saved: true)
          ..setSeriesEpisodeCount('s200', 2);
        final history = InMemoryHistoryStore()
          ..markLinkWatched('s200', 'ep1');
        final controller = await _pumpApp(
          tester,
          api: _DiscoveryApi(longContent: true),
          libraryStore: library,
          historyStore: history,
          urlLauncher: _FakeUrlLauncher(),
          uiLocale: locale,
        );

        // Home: New Episode Alerts + Hero Pick for Me.
        expect(
          Directionality.of(tester.element(find.byType(HomeScreen))),
          locale == 'fa' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(
          find.byKey(const ValueKey('home_new_episodes_shelf')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('home_surprise_btn')), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Library: progress badge + Pick for Me.
        controller.selectSection(AppSection.favorites);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('library_surprise_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('card_progress_s200')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Search: Pick for Me.
        controller.selectSection(AppSection.search);
        await tester.pumpAndSettle();
        await controller.runSearch(reset: true);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('search_surprise_btn')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Details: clickable pills, progress badge, Next Unwatched button, 3-icon link row, clickable cast.
        await controller.openDetails('s200');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('details_imdb_badge')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('details_genre_pill_0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('details_country_pill_0')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('details_series_progress_badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('details_play_next_unwatched_btn')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await _scrollDetailsTo(
          tester,
          find.byKey(const ValueKey('link_download_ep1')),
        );
        expect(
          find.byKey(const ValueKey('link_toggle_watched_ep1')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('link_download_ep1')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const ValueKey('link_download_ep1')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('download_open_btn')), findsOneWidget);
        expect(tester.takeException(), isNull);
        Navigator.of(
          tester.element(find.byKey(const ValueKey('download_open_btn'))),
        ).pop();
        await tester.pumpAndSettle();

        await _scrollDetailsTo(
          tester,
          find.byKey(const ValueKey('details_cast_tap_0')),
        );
        expect(find.byKey(const ValueKey('details_cast_tap_0')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  test(
    'watchlistUpdatedSeries includes remote favorites and failed openDetails preserves alert',
    () async {
      final api = _RemoteFavAndFailDetailsApi();
      final controller = AppStateController(
        api: api,
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      await controller.initialize();
      await controller.loadFavorites();

      expect(controller.watchlistUpdatedSeries.map((e) => e.videoId), ['s201']);

      // Failed openDetails must NOT dismiss the episode alert.
      await controller.openDetails('s201');
      expect(controller.watchlistUpdatedSeries.map((e) => e.videoId), ['s201']);

      // Succeeding openDetails acknowledges and removes the alert.
      api.failDetails = false;
      await controller.openDetails('s201');
      expect(controller.watchlistUpdatedSeries, isEmpty);
    },
  );
}

class _RemoteFavAndFailDetailsApi extends _DiscoveryApi {
  bool failDetails = true;

  @override
  UserSession? get session =>
      const UserSession(loggedIn: true, userName: '09120000000', steteAccount: 'T');

  @override
  Future<List<MediaItem>> getFavorites({int page = 1}) async =>
      page == 1 ? const [_likedSeriesItem] : const [];

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    if (failDetails) {
      throw Exception('Network timeout');
    }
    return super.getDetails(videoId);
  }
}
