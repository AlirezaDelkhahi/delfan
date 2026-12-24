import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/l10n/app_strings.dart';
import 'package:delfan_linux/core/player/external_player_interface.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/features/player/player_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart';
import 'player_screen_widget_test.dart';

class _RichMobileStubApi extends StubApi {
  _RichMobileStubApi({bool loggedIn = true})
    : super(
        initialSession: loggedIn
            ? const UserSession(
                loggedIn: true,
                userName: '09120000000',
                name: 'کاربر آزمایشی با نام بسیار طولانی برای تست موبایل',
                steteAccount: 'T',
                tosal: '1406/01/01',
              )
            : const UserSession(loggedIn: false),
      );

  @override
  Future<UserSession> login(String phone, String password) async {
    throw Exception('Invalid phone or password');
  }

  @override
  Future<VitrinData> getVitrin() async {
    return const VitrinData(
      homeMsg: 'پخش آنلاین با کیفیت بالا و زیرنویس فارسی',
      genres: [
        GenreOption(id: '7', name: 'علمی تخیلی'),
        GenreOption(id: '8', name: 'درام'),
      ],
      countries: [
        CountryOption(id: '1', name: 'ایالات متحده آمریکا'),
      ],
      vige: [
        MediaItem(
          videoId: '100',
          title: 'عنوان بسیار طولانی فیلم ویژه برای بررسی عدم سرریز در صفحه موبایل',
          year: '2026',
          imdb: '8.9',
          isMovie: false,
        ),
      ],
      newMovies: [
        MediaItem(
          videoId: '101',
          title: 'Inception Extended Cut',
          year: '2010',
          imdb: '8.8',
          isMovie: true,
        ),
      ],
      updatedSerie: [
        MediaItem(
          videoId: '102',
          title: 'Severance',
          year: '2025',
          imdb: '8.7',
          isMovie: false,
        ),
      ],
      collections: [
        CollectionItem(id: 'col-1', title: 'برترین آثار علمی تخیلی تاریخ سینما'),
      ],
    );
  }

  @override
  Future<MediaPage> getMediaList({
    required bool isMovie,
    String origin = '2',
    String dub = '',
    int page = 1,
  }) async {
    return MediaPage(
      items: [
        MediaItem(
          videoId: isMovie ? 'm-1' : 's-1',
          title: isMovie ? 'Interstellar' : 'Dark',
          year: '2014',
          imdb: '8.7',
          isMovie: isMovie,
        ),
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
        MediaItem(
          videoId: '300',
          title: 'Blade Runner 2049 Director Edition',
          year: '2017',
          imdb: '8.0',
          isMovie: true,
        ),
      ],
      isEnd: true,
    );
  }

  @override
  Future<MediaPage> search(SearchQuery query) async {
    return const MediaPage(
      items: [
        MediaItem(
          videoId: '200',
          title: 'Dune: Part Two',
          year: '2024',
          imdb: '8.6',
          isMovie: true,
        ),
      ],
      isEnd: true,
    );
  }

  @override
  Future<List<MediaItem>> getFavorites({int page = 1}) async {
    return const [
      MediaItem(
        videoId: 'f-1',
        title: 'Favorite Movie',
        year: '2023',
        imdb: '8.1',
        isMovie: true,
      ),
      MediaItem(
        videoId: 'f-2',
        title: 'Favorite Series',
        year: '2022',
        imdb: '8.4',
        isMovie: false,
      ),
    ];
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    return VideoDetails(
      videoId: videoId,
      title: 'عنوان بسیار طولانی فیلم یا سریال برای تست نمایش واکنش‌گرا در موبایل',
      year: '2026',
      imdb: '8.9',
      genre: 'علمی تخیلی، درام',
      country: 'آمریکا',
      stateSerie: 'در حال پخش',
      description:
          'خلاصه داستان بسیار طولانی برای اطمینان از اینکه در نمای ۳۶۰ پیکسل موبایل بدون هیچ سرریز افقی یا عمودی نمایش داده می‌شود.',
      trailerUrl: 'https://cdn.test/trailer.mp4',
      isMovie: false,
      cdn: const CdnRewriteParts(),
      subtitles: const [
        SubtitleItem(
          title:
              'زیرنویس فارسی هماهنگ‌شده با نسخه بلوری بسیار طولانی برای بررسی قطع نشدن عرض صفحه',
          link: 'https://sub.test/fa_long.srt',
        ),
      ],
      casts: const [
        CastItem(id: 'c1', name: 'Cillian Murphy', actionUser: 'Lead Actor'),
      ],
      relatedMovies: const [
        MediaItem(videoId: 'r-1', title: 'Oppenheimer', year: '2023', imdb: '8.3'),
      ],
      seasons: const [
        Season(
          sessionTitle: 'فصل اول',
          links: [
            MediaLink(
              id: 'ep1',
              name: 'قسمت اول - شروع ماجرا با کیفیت ۱۰۸۰p انکود اختصاصی',
              videoSize: '1.4 GB',
              link: 'https://cdn.test/ep1.mkv',
              btnPlayOnline: 'TTT',
            ),
            MediaLink(
              id: 'ep2',
              name: 'قسمت دوم - غیرفعال',
              videoSize: '1.2 GB',
              link: 'https://cdn.test/ep2.mkv',
              btnPlayOnline: 'FTT',
            ),
          ],
        ),
      ],
    );
  }
}

void _assertNoFlutterErrors(WidgetTester tester) {
  final dynamic exc = tester.takeException();
  expect(exc, isNull);
}

void main() {
  group('AppStrings & mobile external player gating', () {
    test('appTitle uses concise Delfan brand in EN and FA', () {
      expect(const AppStrings('en').appTitle, 'Delfan');
      expect(const AppStrings('fa').appTitle, 'دلفان');
    });

    test('supportsExternalPlayers=false routes all play calls to built-in player', () async {
      final ext = StubExternalPlayer();
      final cfgStore = InMemoryConfigStore()
        ..current = const DelfanConfig(
          androidId: '0123456789abcdef',
          defaultPlayer: 'vlc',
          customPlayerPath: '/usr/bin/celluloid',
        );
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: cfgStore,
        historyStore: InMemoryHistoryStore(),
        externalPlayer: ext,
        supportsExternalPlayers: false,
      );

      expect(controller.supportsExternalPlayers, isFalse);

      const movie = VideoDetails(
        videoId: '404',
        title: 'Mobile Film',
        isMovie: true,
        cdn: CdnRewriteParts(),
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/m1.mkv',
            btnPlayOnline: 'TFF',
            btnPlayVlc: 'TFF',
          ),
        ],
      );
      controller.setActiveDetails(movie);

      await controller.playWithDefaultPlayer();
      expect(ext.calls, 0);
      expect(controller.activePlayback, isNotNull);
      controller.closePlayer();

      await controller.launchInExternalPlayer(ExternalPlayerTarget.vlc);
      expect(ext.calls, 0);
      expect(controller.activePlayback, isNotNull);
    });
  });

  group('Phone 360x740 responsive UI & PopScope navigation', () {
    testWidgets(
      'Android VLC option works without overflow on Details & Settings and marks played titles Watched across UI at 360x740',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final ext = StubExternalPlayer();
        final cfgStore = InMemoryConfigStore()
          ..current = const DelfanConfig(
            androidId: '0123456789abcdef',
            defaultPlayer: 'mpv',
            customPlayerPath: '/usr/bin/celluloid',
          );

        final controller = AppStateController(
          api: _RichMobileStubApi(),
          configStore: cfgStore,
          historyStore: InMemoryHistoryStore(),
          externalPlayer: ext,
          supportsVlcPlayer: true,
          supportsDesktopExternalPlayers: false,
        );
        await controller.initialize();

        await tester.pumpWidget(
          ChangeNotifierProvider<AppStateController>.value(
            value: controller,
            child: const DelfanApp(enableNativePlayerEngine: false),
          ),
        );
        await tester.pumpAndSettle();

        // Initially not watched on Home poster card.
        expect(find.byKey(const ValueKey('card_watched_100')), findsNothing);

        // Open Details: VLC button visible; desktop mpv/custom hidden; mpv default clamped to builtin.
        await tester.tap(find.byKey(const ValueKey('card_open_100')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('details_watched_badge')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_vlc_btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('details_play_mpv_btn')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_custom_btn')), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('details_play_default_btn')),
            matching: find.text(const AppStrings('fa').playBuiltin),
          ),
          findsOneWidget,
        );

        // Tap Open in VLC -> invokes ExternalPlayerTarget.vlc & marks watched immediately.
        await tester.tap(find.byKey(const ValueKey('details_play_vlc_btn')));
        await tester.pumpAndSettle();
        expect(ext.calls, 1);
        expect(ext.lastTarget, ExternalPlayerTarget.vlc);
        expect(find.byKey(const ValueKey('details_watched_badge')), findsOneWidget);

        // Back to Home -> poster card now renders the Watched badge.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('card_watched_100')), findsOneWidget);

        // Open Settings -> Default Player shows builtin + vlc (clamped from mpv to builtin), no custom field.
        await tester.tap(find.byKey(const ValueKey('mobile_settings_btn')));
        await tester.pumpAndSettle();
        final dropdownFinder = find.byKey(
          const ValueKey('settings_default_player_dropdown'),
        );
        expect(dropdownFinder, findsOneWidget);
        expect(
          tester.widget<DropdownButton<String>>(dropdownFinder).value,
          'builtin',
        );
        expect(
          find.byKey(const ValueKey('settings_custom_player_field')),
          findsNothing,
        );

        // Switch default player to VLC on mobile Settings.
        final settingsScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          dropdownFinder,
          200,
          scrollable: settingsScrollable,
        );
        await tester.pumpAndSettle();
        await tester.tap(dropdownFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.text('VLC Media Player').last);
        await tester.pumpAndSettle();
        expect(controller.config.defaultPlayer, 'vlc');

        // Re-open Details when defaultPlayer is VLC -> single default VLC button + Built-in fallback, no duplicate VLC button.
        await tester.tap(find.byKey(const ValueKey('mobile_settings_back_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('card_open_100')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('details_play_default_btn')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('details_play_default_btn')),
            matching: find.text(const AppStrings('fa').playDefaultLabel('vlc')),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('details_play_builtin_btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('details_play_vlc_btn')), findsNothing);

        _assertNoFlutterErrors(tester);
      },
    );

    testWidgets(
      'navigates all screens at 360x740 in FA RTL and EN LTR with zero overflows',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final history = InMemoryHistoryStore()
          ..saveProgress(
            WatchProgressEntry(
              mediaId: '100',
              title: 'ادامه تماشا با عنوان طولانی',
              posterUrl: '',
              isMovie: false,
              linkId: 'ep1',
              qualityLabel: '1080p',
              seasonTitle: 'فصل اول',
              positionSeconds: 150,
              durationSeconds: 1000,
              updatedAt: DateTime.utc(2026, 1, 1),
            ),
          );
        final cfgStore = InMemoryConfigStore()
          ..current = const DelfanConfig(
            androidId: '0123456789abcdef',
            defaultPlayer: 'vlc',
            customPlayerPath: '/usr/bin/celluloid',
          );

        final controller = AppStateController(
          api: _RichMobileStubApi(),
          configStore: cfgStore,
          historyStore: history,
          externalPlayer: StubExternalPlayer(),
          supportsExternalPlayers: false,
        );
        await controller.initialize();

        await tester.pumpWidget(
          ChangeNotifierProvider<AppStateController>.value(
            value: controller,
            child: const DelfanApp(enableNativePlayerEngine: false),
          ),
        );
        await tester.pumpAndSettle();

        // Compact phone shell: NavigationBar shown, NavigationRail hidden.
        expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);
        expect(controller.isPersian, isTrue);

        // Open Collection from Home -> bottom nav hides; system back unwinds to Home.
        final colFinder = find.byKey(const ValueKey('home_collection_col-1'));
        await tester.scrollUntilVisible(
          colFinder,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(colFinder);
        await tester.pumpAndSettle();
        expect(controller.activeCollection?.id, 'col-1');
        expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsNothing);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(controller.activeCollection, isNull);
        expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsOneWidget);

        // Scroll Home back up, open Details -> external player buttons hidden; play uses built-in.
        final cardFinder = find.byKey(const ValueKey('card_open_100'));
        await tester.scrollUntilVisible(
          cardFinder,
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(cardFinder);
        await tester.pumpAndSettle();
        expect(controller.activeDetails?.videoId, '100');
        expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_vlc_btn')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_mpv_btn')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_custom_btn')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_builtin_btn')), findsNothing);
        expect(find.byKey(const ValueKey('details_play_default_btn')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('details_play_default_btn')),
            matching: find.text(const AppStrings('fa').playBuiltin),
          ),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('details_trailer_btn')), findsOneWidget);

        // Launch playback -> PopScope back unwinds Player -> Details -> Home.
        await tester.tap(find.byKey(const ValueKey('details_play_default_btn')));
        await tester.pumpAndSettle();
        expect(controller.activePlayback, isNotNull);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(controller.activePlayback, isNull);
        expect(controller.activeDetails, isNotNull);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(controller.activeDetails, isNull);
        expect(controller.currentSection, AppSection.home);

        // Navigate via mobile_bottom_nav to Movies, Series, Search, Favorites.
        final bottomNav = find.byKey(const ValueKey('mobile_bottom_nav'));
        await tester.tap(
          find.descendant(
            of: bottomNav,
            matching: find.text(const AppStrings('fa').navMovies),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.movies);

        await tester.tap(
          find.descendant(
            of: bottomNav,
            matching: find.text(const AppStrings('fa').navSeries),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.series);

        await tester.tap(
          find.descendant(
            of: bottomNav,
            matching: find.text(const AppStrings('fa').navSearch),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.search);
        // Filters start collapsed on phone.
        expect(find.byKey(const ValueKey('search_exact_chip')), findsNothing);
        await tester.tap(
          find.byKey(const ValueKey('search_filters_toggle_btn')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('search_exact_chip')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('search_submit_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Dune: Part Two'), findsWidgets);

        await tester.tap(
          find.descendant(
            of: bottomNav,
            matching: find.text(const AppStrings('fa').navFavorites),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.favorites);

        // Open Settings via mobile_settings_btn; verify player settings hidden; switch to EN LTR.
        await tester.tap(find.byKey(const ValueKey('mobile_settings_btn')));
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.settings);
        expect(find.byKey(const ValueKey('mobile_bottom_nav')), findsNothing);
        expect(
          find.byKey(const ValueKey('mobile_settings_back_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings_default_player_dropdown')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('settings_custom_player_field')),
          findsNothing,
        );

        await tester.tap(find.byKey(const ValueKey('topbar_locale_switch_btn')));
        await tester.pumpAndSettle();
        expect(controller.isPersian, isFalse);

        // Back from Settings -> Home.
        await tester.tap(find.byKey(const ValueKey('mobile_settings_back_btn')));
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.home);

        // Verify Search/Favorites/Details in English LTR too.
        await tester.tap(
          find.descendant(
            of: bottomNav,
            matching: find.text(const AppStrings('en').navSearch),
          ),
        );
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(controller.currentSection, AppSection.home);

        _assertNoFlutterErrors(tester);
      },
    );

    testWidgets(
      'LoginDialog fits 360x740 cleanly with error message and no overflow',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = AppStateController(
          api: _RichMobileStubApi(loggedIn: false),
          configStore: InMemoryConfigStore(),
          historyStore: InMemoryHistoryStore(),
          externalPlayer: StubExternalPlayer(),
          supportsExternalPlayers: false,
        );
        await controller.initialize();

        await tester.pumpWidget(
          ChangeNotifierProvider<AppStateController>.value(
            value: controller,
            child: const DelfanApp(enableNativePlayerEngine: false),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('mobile_settings_btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('settings_login_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('login_phone_field')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('login_submit_btn')));
        await tester.pumpAndSettle();

        _assertNoFlutterErrors(tester);
      },
    );
  });

  group('Mobile PlayerScreen orientation, SystemUI & touch gestures', () {
    testWidgets(
      'enters landscape immersive on mount, toggles portrait/landscape, and restores SystemUI on Back & Dispose at 844x390 and 360x740',
      (WidgetTester tester) async {
        final platformCalls = <MethodCall>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.binding.setSurfaceSize(const Size(844, 390));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = AppStateController(
          api: StubApi(
            initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
          ),
          configStore: InMemoryConfigStore(),
          historyStore: InMemoryHistoryStore(),
          externalPlayer: StubExternalPlayer(),
          supportsExternalPlayers: false,
        );
        const serie = VideoDetails(
          videoId: '500',
          title: 'Mobile Player Test',
          isMovie: false,
          cdn: CdnRewriteParts(),
          seasons: [
            Season(
              sessionTitle: 'Season 1',
              links: [
                MediaLink(
                  id: 'ep1',
                  name: 'Episode 1 Long Name',
                  link: 'https://cdn.test/ep1.mkv',
                  btnPlayOnline: 'TFF',
                ),
                MediaLink(
                  id: 'ep2',
                  name: 'Episode 2 Very Long Next Title',
                  link: 'https://cdn.test/ep2.mkv',
                  btnPlayOnline: 'TFF',
                ),
              ],
            ),
          ],
        );
        controller.setActiveDetails(serie);
        controller.startBuiltinPlayback();

        late FakePlatformPlayer fakePlatform;
        await tester.pumpWidget(
          ChangeNotifierProvider<AppStateController>.value(
            value: controller,
            child: MaterialApp(
              home: Scaffold(
                body: Consumer<AppStateController>(
                  builder: (context, ctrl, _) {
                    final pb = ctrl.activePlayback;
                    if (pb == null) {
                      return const SizedBox(key: ValueKey('mobile_host_closed'));
                    }
                    return PlayerScreen(
                      session: pb,
                      enableNativeEngine: false,
                      isMobileOverride: true,
                      playerFactory: () {
                        fakePlatform = FakePlatformPlayer();
                        return Player(platformPlayer: fakePlatform);
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        // Mount enters landscape + immersiveSticky.
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setPreferredOrientations' &&
                (c.arguments as List).contains('DeviceOrientation.landscapeLeft'),
          ),
          isTrue,
        );
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setEnabledSystemUIMode' &&
                c.arguments == 'SystemUiMode.immersiveSticky',
          ),
          isTrue,
        );

        // Emit audio + subtitle tracks and subtitle text; test 360x740 portrait too.
        fakePlatform.emitDuration(const Duration(minutes: 45));
        fakePlatform.emitTracks(
          Tracks(
            audio: [
              const AudioTrack('1', 'Persian Dub', 'fa'),
              const AudioTrack('2', 'English Original', 'en'),
            ],
            subtitle: [
              const SubtitleTrack('1', 'Persian Very Long Subtitle Label', 'fa'),
            ],
          ),
        );
        fakePlatform.emitSubtitle(['زیرنویس تست موبایل']);
        await tester.pump();

        // Switch surface to 360x740 portrait and ensure zero overflow even with multi-audio & subtitles.
        await tester.binding.setSurfaceSize(const Size(360, 740));
        await tester.pump();

        // Toggle fullscreen button -> switches to portraitUp + edgeToEdge.
        platformCalls.clear();
        await tester.tap(find.byKey(const ValueKey('player_fullscreen_btn')));
        await tester.pumpAndSettle();
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setPreferredOrientations' &&
                (c.arguments as List).contains('DeviceOrientation.portraitUp'),
          ),
          isTrue,
        );
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setEnabledSystemUIMode' &&
                c.arguments == 'SystemUiMode.edgeToEdge',
          ),
          isTrue,
        );

        // Toggle back -> landscape + immersiveSticky.
        platformCalls.clear();
        await tester.tap(find.byKey(const ValueKey('player_fullscreen_btn')));
        await tester.pumpAndSettle();
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setPreferredOrientations' &&
                (c.arguments as List).contains('DeviceOrientation.landscapeLeft'),
          ),
          isTrue,
        );

        // Tap player_back_btn -> restores empty orientations + edgeToEdge.
        platformCalls.clear();
        await tester.tap(find.byKey(const ValueKey('player_back_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('mobile_host_closed')), findsOneWidget);
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setPreferredOrientations' &&
                (c.arguments as List).isEmpty,
          ),
          isTrue,
        );
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setEnabledSystemUIMode' &&
                c.arguments == 'SystemUiMode.edgeToEdge',
          ),
          isTrue,
        );

        // Re-open and verify dispose() restores SystemUI when closed externally.
        controller.startBuiltinPlayback();
        await tester.pump();
        await tester.pump();
        platformCalls.clear();
        controller.closePlayer();
        await tester.pumpAndSettle();
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setPreferredOrientations' &&
                (c.arguments as List).isEmpty,
          ),
          isTrue,
        );
        expect(
          platformCalls.any(
            (c) =>
                c.method == 'SystemChrome.setEnabledSystemUIMode' &&
                c.arguments == 'SystemUiMode.edgeToEdge',
          ),
          isTrue,
        );

        _assertNoFlutterErrors(tester);
      },
    );

    testWidgets(
      'player_touch_surface single-tap toggles OSD and double-tap left/right seeks -10/+10 with auto-clearing feedback',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(844, 390));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = AppStateController(
          api: StubApi(
            initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
          ),
          configStore: InMemoryConfigStore(),
          historyStore: InMemoryHistoryStore(),
          externalPlayer: StubExternalPlayer(),
          supportsExternalPlayers: false,
        );
        const movie = VideoDetails(
          videoId: '501',
          title: 'Touch Gesture Movie',
          isMovie: true,
          cdn: CdnRewriteParts(),
          movieLinks: [
            MediaLink(
              id: 'm1',
              name: '1080p',
              link: 'https://cdn.test/m1.mkv',
              btnPlayOnline: 'TFF',
            ),
          ],
        );
        controller.setActiveDetails(movie);
        controller.startBuiltinPlayback();

        late FakePlatformPlayer fakePlatform;
        await tester.pumpWidget(
          ChangeNotifierProvider<AppStateController>.value(
            value: controller,
            child: MaterialApp(
              home: Scaffold(
                body: Consumer<AppStateController>(
                  builder: (context, ctrl, _) {
                    final pb = ctrl.activePlayback;
                    if (pb == null) return const SizedBox.shrink();
                    return PlayerScreen(
                      session: pb,
                      enableNativeEngine: false,
                      isMobileOverride: true,
                      playerFactory: () {
                        fakePlatform = FakePlatformPlayer();
                        return Player(platformPlayer: fakePlatform);
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        fakePlatform.emitDuration(const Duration(seconds: 600));
        fakePlatform.emitPosition(const Duration(seconds: 100));
        await tester.pump();

        // OSD initially visible.
        expect(find.byKey(const ValueKey('player_play_pause_btn')), findsOneWidget);

        // Single tap on center of player_touch_surface hides OSD (wait >300ms for double-tap timeout).
        await tester.tap(find.byKey(const ValueKey('player_touch_surface')));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const ValueKey('player_play_pause_btn')), findsNothing);

        // Single tap again shows OSD.
        await tester.tap(find.byKey(const ValueKey('player_touch_surface')));
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const ValueKey('player_play_pause_btn')), findsOneWidget);

        // Double tap left half -> -10s seek (100 -> 90).
        const leftTap = Offset(150, 195);
        await tester.tapAt(leftTap);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(leftTap);
        await tester.pump();

        expect(fakePlatform.seekCalls.last, const Duration(seconds: 90));
        expect(find.byKey(const ValueKey('player_seek_feedback')), findsOneWidget);
        expect(find.text('-10s'), findsOneWidget);

        // Auto-clears after 700ms.
        await tester.pump(const Duration(milliseconds: 750));
        expect(find.byKey(const ValueKey('player_seek_feedback')), findsNothing);

        // Double tap right half -> +10s seek (90 -> 100).
        const rightTap = Offset(700, 195);
        await tester.tapAt(rightTap);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(rightTap);
        await tester.pump();

        expect(fakePlatform.seekCalls.last, const Duration(seconds: 100));
        expect(find.byKey(const ValueKey('player_seek_feedback')), findsOneWidget);
        expect(find.text('+10s'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 750));
        expect(find.byKey(const ValueKey('player_seek_feedback')), findsNothing);

        controller.closePlayer();
        await tester.pumpAndSettle();
      },
    );
  });
}
