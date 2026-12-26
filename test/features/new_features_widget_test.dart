import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:delfan_linux/core/update/external_url_launcher.dart';
import 'package:delfan_linux/core/update/update_checker_interface.dart';
import 'package:delfan_linux/features/details/details_screen.dart';
import 'package:delfan_linux/features/player/player_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart'
    show InMemoryConfigStore, InMemoryHistoryStore, StubApi, StubExternalPlayer;
import 'player_screen_widget_test.dart' show FakePlatformPlayer;

class _GuestFeatureApi extends StubApi {
  _GuestFeatureApi()
    : super(initialSession: const UserSession(loggedIn: false));

  String lastSearchQuery = '';

  @override
  Future<VitrinData> getVitrin() async => const VitrinData(
    vige: [
      MediaItem(
        videoId: 'm100',
        title: 'Guest Movie',
        year: '2026',
        imdb: '8.5',
        isMovie: true,
      ),
    ],
    newSeries: [
      MediaItem(
        videoId: 's200',
        title: 'Guest Series',
        year: '2026',
        imdb: '8.9',
        isMovie: false,
      ),
    ],
  );

  @override
  Future<MediaPage> search(SearchQuery query) async {
    lastSearchQuery = query.query;
    return const MediaPage(
      items: [MediaItem(videoId: 'm100', title: 'Guest Movie', isMovie: true)],
      isEnd: true,
    );
  }

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    if (videoId == 's200') {
      return const VideoDetails(
        videoId: 's200',
        title: 'Guest Series',
        description:
            'نام اصلی : The Lord of the Rings: The Return of the King\n'
            'بازیگران : Robert Downey Jr., Pedro Pascal, Chris Hemsworth\n'
            'خلاصه داستان : قهرمانان باید متحد شوند\n'
            'Literal <br> kept once',
        isMovie: false,
        cdn: CdnRewriteParts(),
        seasons: [
          Season(
            sessionTitle: 'Season 1',
            links: [
              MediaLink(
                id: 'ep1',
                name: 'Ep 1 - 720p Sub',
                link: 'https://cdn.test/ep1.mkv',
                btnPlayOnline: 'TFF',
              ),
              MediaLink(
                id: 'ep2',
                name: 'Ep 2 - 720p Sub',
                link: 'https://cdn.test/ep2.mkv',
                btnPlayOnline: 'TFF',
              ),
            ],
          ),
        ],
        comments: [
          CommentItem(
            id: '1',
            name: 'Sara',
            comment: 'Secret ending twist!',
            adminReply: 'Spoiler admin note!',
            date: '1405/09/30',
            isSpoiler: true,
          ),
          CommentItem(
            id: '2',
            name: 'Reza',
            comment: 'Great show.',
            date: '1405/09/29',
            adminReply: 'Thanks for watching!',
          ),
        ],
      );
    }
    return const VideoDetails(
      videoId: 'm100',
      title: 'Guest Movie',
      isMovie: true,
      cdn: CdnRewriteParts(),
      movieLinks: [
        MediaLink(
          id: 'mv1',
          name: '1080p',
          link: 'https://cdn.test/mv1.mkv',
          btnPlayOnline: 'TFF',
        ),
      ],
    );
  }
}

class _FakeUpdateChecker implements UpdateCheckerInterface {
  _FakeUpdateChecker(this.info);
  final AppUpdateInfo? info;

  @override
  String get currentVersion => '1.0.5';

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => info;

  @override
  void close() {}
}

class _FakeUrlLauncher implements ExternalUrlLauncherInterface {
  final List<String> opened = <String>[];

  @override
  Future<bool> openUrl(String url) async {
    opened.add(url);
    return true;
  }

  @override
  Future<bool> openImdbUrl(String url) async {
    opened.add(url);
    return true;
  }

  @override
  Future<bool> openDownloadUrl(String url, {String? title}) async {
    opened.add(url);
    return true;
  }
}

void main() {
  testWidgets(
    'guest has no topbar login CTA, can save/like locally, view spoilers/admin replies, toggle watched, and remove continue watching',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final api = _GuestFeatureApi();
      final history = InMemoryHistoryStore();
      history.saveProgress(
        WatchProgressEntry(
          mediaId: 'm100',
          title: 'Guest Movie',
          isMovie: true,
          linkId: 'mv1',
          positionSeconds: 30,
          durationSeconds: 300,
          updatedAt: DateTime.utc(2026, 12, 25),
        ),
      );
      final cfg = InMemoryConfigStore()
        ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'en');
      final urlLauncher = _FakeUrlLauncher();
      final controller = AppStateController(
        api: api,
        configStore: cfg,
        historyStore: history,
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
        updateChecker: _FakeUpdateChecker(
          const AppUpdateInfo(
            currentVersion: '1.1.0',
            latestVersion: '1.2.0',
            tagName: 'v1.2.0',
            releaseUrl:
                'https://github.com/AlirezaDelkhahi/fanoos/releases/tag/v1.2.0',
            recommendedAssetName: 'Fanoos-Linux-x86_64.AppImage',
            recommendedDownloadUrl:
                'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.2.0/Fanoos-Linux-x86_64.AppImage',
          ),
        ),
        externalUrlLauncher: urlLauncher,
      );
      await controller.initialize();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: const DelfanApp(enableNativePlayerEngine: false),
        ),
      );
      await tester.pumpAndSettle();

      // No confusing top-bar Login button for guests.
      expect(find.byKey(const ValueKey('topbar_login_btn')), findsNothing);

      // Update banner shown and dismissible.
      expect(find.byKey(const ValueKey('update_available_banner')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('update_banner_download_btn')));
      await tester.pump();
      expect(urlLauncher.opened, contains(
        'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.2.0/Fanoos-Linux-x86_64.AppImage',
      ));
      await tester.tap(find.byKey(const ValueKey('update_banner_dismiss_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('update_available_banner')), findsNothing);

      // Remove Continue Watching card on Home.
      expect(
        find.byKey(const ValueKey('continue_watching_remove_m100')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('continue_watching_remove_m100')));
      await tester.pumpAndSettle();
      expect(controller.continueWatching, isEmpty);

      // Save to Watchlist & Like from Home card without login.
      await tester.tap(find.byKey(const ValueKey('card_save_m100')));
      await tester.tap(find.byKey(const ValueKey('card_fav_m100')));
      await tester.pumpAndSettle();
      expect(controller.isSaved('m100'), isTrue);
      expect(controller.isFavorite('m100'), isTrue);

      // Verify My Library screen shows saved & liked items for guests.
      controller.selectSection(AppSection.favorites);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('library_tab_watchlist')), findsOneWidget);
      expect(find.byKey(const ValueKey('card_open_m100')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('library_tab_liked')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('card_open_m100')), findsOneWidget);

      // Verify Search recent chips.
      controller.selectSection(AppSection.search);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('search_input_field')),
        'Batman',
      );
      await tester.tap(find.byKey(const ValueKey('search_submit_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recent_search_chip_0')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('recent_searches_clear_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recent_searches_bar')), findsNothing);

      // Open series Details: verify no double-cleaning, first-strong Persian RTL metadata lines, Mark Season Watched, Spoiler reveal & Admin Reply.
      await controller.openDetails('s200');
      await tester.pumpAndSettle();
      expect(find.text('Literal <br> kept once'), findsOneWidget);
      final longEnMeta = tester.widget<Text>(
        find.text('نام اصلی : The Lord of the Rings: The Return of the King'),
      );
      expect(longEnMeta.textDirection, TextDirection.rtl);
      final castMeta = tester.widget<Text>(
        find.text('بازیگران : Robert Downey Jr., Pedro Pascal, Chris Hemsworth'),
      );
      expect(castMeta.textDirection, TextDirection.rtl);
      final descLine = tester.widget<Text>(
        find.text('خلاصه داستان : قهرمانان باید متحد شوند'),
      );
      expect(descLine.textDirection, TextDirection.rtl);
      await tester.tap(find.byKey(const ValueKey('season_toggle_watched_btn')));
      await tester.pumpAndSettle();
      expect(controller.isLinkWatched('s200', 'ep1'), isTrue);
      expect(controller.isLinkWatched('s200', 'ep2'), isTrue);

      final commentsFinder = find.byKey(const ValueKey('details_comments_section'));
      final detailsScrollable = find
          .descendant(
            of: find.byType(DetailsScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        commentsFinder,
        300,
        scrollable: detailsScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('Secret ending twist!'), findsNothing);
      expect(find.text('Spoiler admin note!'), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('comment_spoiler_reveal_0')),
      );
      await tester.tap(find.byKey(const ValueKey('comment_spoiler_reveal_0')));
      await tester.pumpAndSettle();
      expect(find.text('Secret ending twist!'), findsOneWidget);
      expect(find.text('Spoiler admin note!'), findsOneWidget);
      expect(find.byKey(const ValueKey('comment_admin_reply_1')), findsOneWidget);
      expect(find.text('Thanks for watching!'), findsOneWidget);
    },
  );

  testWidgets(
    'PlayerScreen forces LTR controls in Persian RTL mode, keeps Persian subtitles RTL, supports G/H sub-delay, and shows Up Next prompt',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late FakePlatformPlayer fakePlatform;
      final cfg = InMemoryConfigStore()
        ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'fa');
      final controller = AppStateController(
        api: _GuestFeatureApi(),
        configStore: cfg,
        historyStore: InMemoryHistoryStore(),
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      await controller.openDetails('s200');
      controller.startBuiltinPlayback();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PlayerScreen(
                  session: controller.activePlayback!,
                  enableNativeEngine: false,
                  playerFactory: () {
                    fakePlatform = FakePlatformPlayer();
                    return Player(platformPlayer: fakePlatform);
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Player controls MUST be LTR even inside an RTL app!
      final sliderContext = tester.element(
        find.byKey(const ValueKey('player_seek_slider')),
      );
      expect(Directionality.of(sliderContext), TextDirection.ltr);

      // Persian subtitle lines keep RTL text direction.
      fakePlatform.emitTracks(
        Tracks(subtitle: [const SubtitleTrack('1', 'Persian', 'fa')]),
      );
      await tester.pump();
      fakePlatform.emitSubtitle(const ['سلام دنیا']);
      await tester.pump();
      await tester.pump();
      final subText = tester.widget<Text>(find.text('سلام دنیا'));
      expect(subText.textDirection, TextDirection.rtl);

      // G / H keyboard shortcuts adjust subtitle delay by ±0.5s with subtitle icon.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.pump();
      expect(find.text('+0.5s'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
      await tester.pump();
      expect(find.text('-0.5s'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('player_seek_feedback')),
          matching: find.byIcon(Icons.subtitles_rounded),
        ),
        findsOneWidget,
      );

      // Subtitle tune sheet opens in LTR mode and updates delay & size.
      await tester.tap(find.byKey(const ValueKey('player_subtitle_menu_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('player_subtitle_tune_item')));
      await tester.pumpAndSettle();
      final sheetPlus = find.byKey(const ValueKey('player_sub_delay_plus'));
      expect(
        Directionality.of(tester.element(sheetPlus)),
        TextDirection.ltr,
      );
      await tester.tap(sheetPlus);
      await tester.pump();
      expect(find.textContaining('0.0s'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('player_sub_size_large')));
      await tester.pump();
      expect(controller.config.subtitleSize, 'large');
      Navigator.of(tester.element(sheetPlus)).pop();
      await tester.pumpAndSettle();

      // Up Next card appears when remaining time <= 25s.
      fakePlatform.emitDuration(const Duration(seconds: 600));
      await tester.pump();
      fakePlatform.emitPosition(const Duration(seconds: 580));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_up_next_card')), findsOneWidget);

      // Dismiss hides Up Next card.
      await tester.tap(find.byKey(const ValueKey('player_up_next_dismiss_btn')));
      await tester.pump();
      expect(find.byKey(const ValueKey('player_up_next_card')), findsNothing);

      // Early EOF completion auto-advances Continue Watching to ep2 and Back must NOT revert it.
      fakePlatform.emitPosition(const Duration(seconds: 120));
      fakePlatform.emitCompleted(true);
      await tester.pump();
      await tester.pump();
      expect(controller.continueWatching.first.linkId, 'ep2');
      await tester.tap(find.byKey(const ValueKey('player_back_btn')));
      await tester.pumpAndSettle();
      expect(controller.continueWatching.first.linkId, 'ep2');
    },
  );
}
