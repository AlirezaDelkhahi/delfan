import 'dart:async';

import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/l10n/app_strings.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/features/player/player_screen.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart';

class FakePlatformPlayer extends PlatformPlayer {
  FakePlatformPlayer() : super(configuration: const PlayerConfiguration()) {
    completer.complete();
  }

  final List<String> openUrls = <String>[];
  final List<SubtitleTrack> subtitleCalls = <SubtitleTrack>[];
  final List<Duration> seekCalls = <Duration>[];
  Completer<void>? openGate;
  int stopCalls = 0;
  int disposeCalls = 0;
  bool disposed = false;

  void emitPosition(Duration pos) {
    state = state.copyWith(position: pos);
    if (!positionController.isClosed) {
      positionController.add(pos);
    }
  }

  void emitDuration(Duration dur) {
    state = state.copyWith(duration: dur);
    if (!durationController.isClosed) {
      durationController.add(dur);
    }
  }

  void emitPlaying(bool playing) {
    state = state.copyWith(playing: playing);
    if (!playingController.isClosed) {
      playingController.add(playing);
    }
  }

  void emitCompleted(bool completed) {
    state = state.copyWith(completed: completed);
    if (!completedController.isClosed) {
      completedController.add(completed);
    }
  }

  void emitError(String message) {
    if (!errorController.isClosed) {
      errorController.add(message);
    }
  }

  void emitLog(PlayerLog log) {
    if (!logController.isClosed) {
      logController.add(log);
    }
  }

  void emitTracks(Tracks tracks) {
    state = state.copyWith(tracks: tracks);
    if (!tracksController.isClosed) {
      tracksController.add(tracks);
    }
  }

  void emitTrack(Track track) {
    state = state.copyWith(track: track);
    if (!trackController.isClosed) {
      trackController.add(track);
    }
  }

  void emitSubtitle(List<String> lines) {
    state = state.copyWith(subtitle: lines);
    if (!subtitleController.isClosed) {
      subtitleController.add(lines);
    }
  }

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    if (playable is Media) {
      openUrls.add(playable.uri);
    } else if (playable is Playlist && playable.medias.isNotEmpty) {
      openUrls.add(playable.medias[playable.index].uri);
    }
    if (openGate != null && !openGate!.isCompleted) {
      await openGate!.future;
    }
    state = state.copyWith(playing: play, buffering: false);
    if (!playingController.isClosed) {
      playingController.add(play);
    }
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    state = state.copyWith(playing: false);
    if (!playingController.isClosed) {
      playingController.add(false);
    }
  }

  @override
  Future<void> play() async => emitPlaying(true);

  @override
  Future<void> pause() async => emitPlaying(false);

  @override
  Future<void> playOrPause() async => emitPlaying(!state.playing);

  @override
  Future<void> seek(Duration duration) async {
    seekCalls.add(duration);
    emitPosition(duration);
  }

  @override
  Future<void> setVolume(double volume) async {
    state = state.copyWith(volume: volume);
  }

  @override
  Future<void> setRate(double rate) async {
    state = state.copyWith(rate: rate);
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    subtitleCalls.add(track);
  }

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    disposeCalls++;
    return super.dispose();
  }
}

Widget _wrapPlayerHost({
  required AppStateController controller,
  required Player Function() playerFactory,
}) {
  return ChangeNotifierProvider<AppStateController>.value(
    value: controller,
    child: MaterialApp(
      home: Scaffold(
        body: Consumer<AppStateController>(
          builder: (context, ctrl, _) {
            final pb = ctrl.activePlayback;
            if (pb == null) {
              return const SizedBox(key: ValueKey('host_unmounted'));
            }
            return PlayerScreen(
              session: pb,
              enableNativeEngine: false,
              playerFactory: playerFactory,
            );
          },
        ),
      ),
    ),
  );
}

void main() {
  const serieDetails = VideoDetails(
    videoId: '500',
    title: 'Lifecycle Test Series',
    isMovie: false,
    cdn: CdnRewriteParts(),
    seasons: [
      Season(
        sessionTitle: 'Season 1',
        links: [
          MediaLink(
            id: 'ep1',
            name: 'Episode 1',
            link: 'https://cdn.test/ep1.mkv',
            btnPlayOnline: 'TFF',
          ),
          MediaLink(
            id: 'ep2',
            name: 'Episode 2',
            link: 'https://cdn.test/ep2.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      ),
    ],
  );

  testWidgets(
    'stopping and disposing Player on Back with non-zero progress stops audio without throwing',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final history = InMemoryHistoryStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      fakePlatform.emitDuration(const Duration(seconds: 3600));
      fakePlatform.emitPosition(const Duration(seconds: 185));
      await tester.pump();

      // Clicking Back unmounts PlayerScreen cleanly and persists progress.
      await tester.tap(find.byKey(const ValueKey('player_back_btn')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('host_unmounted')), findsOneWidget);
      expect(fakePlatform.stopCalls, greaterThanOrEqualTo(1));
      expect(fakePlatform.disposeCalls, 1);
      expect(history.getEntry('500')?.linkId, 'ep1');
      expect(history.getEntry('500')?.positionSeconds, 185);
    },
  );

  testWidgets(
    'external closePlayer() during playback disposes Player cleanly and saves progress',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final history = InMemoryHistoryStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      fakePlatform.emitDuration(const Duration(seconds: 1200));
      fakePlatform.emitPosition(const Duration(seconds: 245));
      await tester.pump();

      controller.closePlayer();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakePlatform.stopCalls, greaterThanOrEqualTo(1));
      expect(fakePlatform.disposeCalls, 1);
      expect(history.getEntry('500')?.positionSeconds, 245);
    },
  );

  testWidgets(
    'switching to Next Episode attributes previous progress to old episode before opening new one',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final history = InMemoryHistoryStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      fakePlatform.emitDuration(const Duration(seconds: 1000));
      fakePlatform.emitPosition(const Duration(seconds: 950));
      await tester.pump();

      expect(history.isLinkWatched('500', 'ep2'), isFalse);

      await tester.tap(find.byKey(const ValueKey('player_next_episode_btn')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(history.isLinkWatched('500', 'ep1'), isTrue);
      expect(history.isLinkWatched('500', 'ep2'), isTrue);
      expect(fakePlatform.openUrls, [
        'https://cdn.test/ep1.mkv',
        'https://cdn.test/ep2.mkv',
      ]);

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'displays error overlay with Retry and marks episode watched on stream completion',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final history = InMemoryHistoryStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      fakePlatform.emitError('Failed to open media stream');
      await tester.pump();

      expect(find.byKey(const ValueKey('player_error_overlay')), findsOneWidget);
      expect(
        find.text(const AppStrings('fa').playbackErrorTitle),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('player_retry_btn')));
      await tester.pump();
      expect(fakePlatform.openUrls.length, 2);
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      fakePlatform.emitDuration(const Duration(seconds: 1000));
      fakePlatform.emitPosition(const Duration(seconds: 1000));
      fakePlatform.emitCompleted(true);
      await tester.pump();

      expect(history.isLinkWatched('500', 'ep1'), isTrue);

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'embedded MKV subtitles auto-enable Persian track, populate menu, switch tracks, and turn Off',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      // Primary regression check: opening an MKV without external API subtitles
      // must NOT call SubtitleTrack.no(); it uses SubtitleTrack.auto().
      expect(fakePlatform.subtitleCalls.length, 1);
      expect(fakePlatform.subtitleCalls.first.id, 'auto');

      // When libmpv discovers embedded container subtitle tracks (plus auto/no
      // placeholders), PlayerScreen picks Persian ('fa') automatically.
      fakePlatform.emitTracks(
        Tracks(
          video: [VideoTrack.auto(), VideoTrack.no(), const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('1', 'English SDH', 'en'),
            const SubtitleTrack('2', 'Persian', 'fa'),
          ],
        ),
      );
      await tester.pump();

      expect(fakePlatform.subtitleCalls.length, 2);
      expect(fakePlatform.subtitleCalls.last.id, '2');
      expect(fakePlatform.subtitleCalls.last.language, 'fa');

      // Subtitle menu button is visible and opens both embedded tracks + Off.
      final menuBtn = find.byKey(const ValueKey('player_subtitle_menu_btn'));
      expect(menuBtn, findsOneWidget);
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();

      expect(find.text('English SDH'), findsOneWidget);
      expect(find.text('Persian'), findsWidgets);
      expect(find.text(const AppStrings('fa').subtitleOff), findsOneWidget);

      // Switch to English embedded track.
      await tester.tap(find.text('English SDH'));
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.id, '1');

      // Turn subtitles Off.
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text(const AppStrings('fa').subtitleOff).last);
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.id, 'no');

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'external subtitles wait until stream loads and reuse mapped mpv ID without duplicate calls',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      const movieWithExtSub = VideoDetails(
        videoId: '501',
        title: 'External Sub Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Farsi WebSRT', link: 'https://sub.test/fa.srt'),
        ],
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/m1.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      );
      controller.setActiveDetails(movieWithExtSub);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      // Must NOT fire sub-add before libmpv finishes loading the stream.
      expect(fakePlatform.subtitleCalls, isEmpty);

      // Once stream tracks arrive (with an existing embedded track #1),
      // pending external subtitle fires SubtitleTrack.uri once.
      fakePlatform.emitTracks(
        Tracks(
          video: [const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('1', 'English', 'en'),
          ],
        ),
      );
      await tester.pump();

      expect(fakePlatform.subtitleCalls.length, 1);
      expect(fakePlatform.subtitleCalls.last.uri, isTrue);
      expect(fakePlatform.subtitleCalls.last.id, 'https://sub.test/fa.srt');

      // When mpv assigns track ID '2' to the newly added external sub, it is
      // mapped and NOT duplicated as an embedded entry in the menu.
      fakePlatform.emitTracks(
        Tracks(
          video: [const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('1', 'English', 'en'),
            const SubtitleTrack('2', 'Farsi WebSRT', 'auto'),
          ],
        ),
      );
      await tester.pump();

      final menuBtn = find.byKey(const ValueKey('player_subtitle_menu_btn'));
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();

      // External entry shows with '(خارجی)' once; embedded entry does not duplicate it.
      final extItemText = 'Farsi WebSRT (${const AppStrings('fa').externalSubtitleTag})';
      expect(find.text(extItemText), findsOneWidget);
      expect(find.text('Farsi WebSRT'), findsOneWidget); // chip label only

      // Switch to Off, then back to external subtitle: reuses ID '2' instead of new sub-add URI!
      await tester.tap(find.text(const AppStrings('fa').subtitleOff));
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.id, 'no');

      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text(extItemText));
      await tester.pumpAndSettle();

      expect(fakePlatform.subtitleCalls.last.uri, isFalse);
      expect(fakePlatform.subtitleCalls.last.id, '2');

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'subtitle overlay detects RTL/LTR directionality in English UI and clears on Off',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cfgStore = InMemoryConfigStore()
        ..current = const DelfanConfig(
          androidId: '0123456789abcdef',
          uiLocale: 'en',
        );
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: cfgStore,
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      fakePlatform.emitTracks(
        Tracks(
          subtitle: [const SubtitleTrack('1', 'Persian', 'fa')],
        ),
      );
      await tester.pump();

      fakePlatform.emitSubtitle(['سلام دنیا!\nHello world!']);
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const ValueKey('player_subtitle_overlay')), findsOneWidget);
      final faText = tester.widget<Text>(find.text('سلام دنیا!'));
      final enText = tester.widget<Text>(find.text('Hello world!'));
      expect(faText.textDirection, TextDirection.rtl);
      expect(faText.style?.fontFamily, 'Vazirmatn');
      expect(enText.textDirection, TextDirection.ltr);

      // Turning subtitles Off clears the overlay even if stale cues existed.
      await tester.tap(find.byKey(const ValueKey('player_subtitle_menu_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('player_subtitle_overlay')), findsNothing);

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'pressing C shortcut cycles through subtitle tracks',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      fakePlatform.emitTracks(
        Tracks(
          subtitle: [
            const SubtitleTrack('1', 'English', 'en'),
            const SubtitleTrack('2', 'Persian', 'fa'),
          ],
        ),
      );
      await tester.pump();

      // Auto-picked Persian ('2'). Cycle order: [off, mpv:1, mpv:2].
      expect(fakePlatform.subtitleCalls.last.id, '2');

      // Press C -> wraps to Off ('no')
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(fakePlatform.subtitleCalls.last.id, 'no');

      // Press C -> advances to English ('1')
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(fakePlatform.subtitleCalls.last.id, '1');

      // Press C -> advances to Persian ('2')
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(fakePlatform.subtitleCalls.last.id, '2');

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'rapid external subtitle switching before sub-add completes preserves FIFO mapping without duplicates',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      const twoSubsMovie = VideoDetails(
        videoId: '502',
        title: 'Two Subs Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Sub Alpha', link: 'https://sub.test/a.srt'),
          SubtitleItem(title: 'Sub Beta', link: 'https://sub.test/b.srt'),
        ],
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/m1.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      );
      controller.setActiveDetails(twoSubsMovie);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      // Trigger pending Sub Alpha via duration event.
      fakePlatform.emitDuration(const Duration(minutes: 90));
      await tester.pump();
      expect(fakePlatform.subtitleCalls.length, 1);
      expect(fakePlatform.subtitleCalls.last.id, 'https://sub.test/a.srt');

      // Rapidly switch to Sub Beta BEFORE Sub Alpha's track-list arrives.
      final menuBtn = find.byKey(const ValueKey('player_subtitle_menu_btn'));
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Sub Beta (${const AppStrings('fa').externalSubtitleTag})'),
      );
      await tester.pumpAndSettle();

      expect(fakePlatform.subtitleCalls.length, 2);
      expect(fakePlatform.subtitleCalls.last.id, 'https://sub.test/b.srt');

      // Switch Off and back to Sub Beta while still pending: no duplicate sub-add URI!
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text(const AppStrings('fa').subtitleOff));
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.id, 'no');

      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Sub Beta (${const AppStrings('fa').externalSubtitleTag})'),
      );
      await tester.pumpAndSettle();
      // Count of URI calls for sub B remains 1.
      expect(
        fakePlatform.subtitleCalls
            .where((t) => t.uri && t.id == 'https://sub.test/b.srt')
            .length,
        1,
      );

      // Sub Alpha finishes loading first -> mapped to ID '2'; Sub Beta still active!
      fakePlatform.emitTracks(
        Tracks(
          video: [const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('2', 'Sub Alpha', 'auto'),
          ],
        ),
      );
      await tester.pump();

      // Sub Beta finishes loading next -> mapped to ID '3'.
      fakePlatform.emitTracks(
        Tracks(
          video: [const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('2', 'Sub Alpha', 'auto'),
            const SubtitleTrack('3', 'Sub Beta', 'auto'),
          ],
        ),
      );
      await tester.pump();

      // Menu shows each external subtitle only once (neither '2' nor '3' leaks into embedded).
      await tester.tap(menuBtn);
      await tester.pumpAndSettle();
      expect(
        find.text('Sub Alpha (${const AppStrings('fa').externalSubtitleTag})'),
        findsOneWidget,
      );
      expect(
        find.text('Sub Beta (${const AppStrings('fa').externalSubtitleTag})'),
        findsOneWidget,
      );
      expect(find.text('Sub Alpha'), findsNothing);

      // Switching back to Sub Alpha reuses mapped mpv ID '2' instead of new URI.
      await tester.tap(
        find.text('Sub Alpha (${const AppStrings('fa').externalSubtitleTag})'),
      );
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.uri, isFalse);
      expect(fakePlatform.subtitleCalls.last.id, '2');

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'user selection or disableSubtitlesInitially prevents SubtitleTrack.auto overwrite and auto-enable',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Case A: disableSubtitlesInitially == true keeps subtitles Off even when MKV tracks arrive.
      final controllerA = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      const movieWithOptSub = VideoDetails(
        videoId: '503',
        title: 'Disabled Sub Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Persian', link: 'https://sub.test/fa.srt'),
        ],
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/m1.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      );
      controllerA.setActiveDetails(movieWithOptSub);
      controllerA.selectSubtitle('');
      controllerA.startBuiltinPlayback();

      late FakePlatformPlayer fakeA;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controllerA,
          playerFactory: () {
            fakeA = FakePlatformPlayer();
            return Player(platformPlayer: fakeA);
          },
        ),
      );
      await tester.pump();
      expect(fakeA.subtitleCalls.length, 1);
      expect(fakeA.subtitleCalls.single.id, 'no');

      fakeA.emitTracks(
        Tracks(subtitle: [const SubtitleTrack('1', 'Persian', 'fa')]),
      );
      await tester.pump();
      expect(fakeA.subtitleCalls.length, 1);

      controllerA.closePlayer();
      await tester.pumpAndSettle();

      // Case B: User switches track during pending player.open() -> open completion does NOT call auto().
      final gate = Completer<void>();
      final controllerB = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      controllerB.setActiveDetails(serieDetails);
      controllerB.startBuiltinPlayback();

      late FakePlatformPlayer fakeB;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controllerB,
          playerFactory: () {
            fakeB = FakePlatformPlayer()..openGate = gate;
            return Player(platformPlayer: fakeB);
          },
        ),
      );
      await tester.pump();

      // Embedded tracks arrive while open() is still awaiting; disabled button isn't shown once tracks arrive.
      fakeB.emitTracks(
        Tracks(
          subtitle: [
            const SubtitleTrack('1', 'English', 'en'),
            const SubtitleTrack('2', 'Persian', 'fa'),
          ],
        ),
      );
      await tester.pump();

      // User explicitly picks English before open() finishes (step finite frames
      // because buffering spinner animates continuously while open awaits).
      await tester.tap(find.byKey(const ValueKey('player_subtitle_menu_btn')));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('English'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(fakeB.subtitleCalls.last.id, '1');

      // Complete open(); must NOT call auto() or auto-pick Persian over user's English choice.
      gate.complete();
      await tester.pumpAndSettle();
      expect(fakeB.subtitleCalls.map((t) => t.id), ['1']);

      controllerB.closePlayer();
      await tester.pumpAndSettle();

      // Case C: On disableSubtitlesInitially: true, user picking an external
      // subtitle while open() awaits must NOT be overwritten with SubtitleTrack.no().
      final gateC = Completer<void>();
      final controllerC = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      controllerC.setActiveDetails(movieWithOptSub);
      controllerC.selectSubtitle('');
      controllerC.startBuiltinPlayback();

      late FakePlatformPlayer fakeC;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controllerC,
          playerFactory: () {
            fakeC = FakePlatformPlayer()..openGate = gateC;
            return Player(platformPlayer: fakeC);
          },
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('player_subtitle_menu_btn')));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(
        find.text('Persian (${const AppStrings('fa').externalSubtitleTag})'),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(fakeC.subtitleCalls.length, 1);
      expect(fakeC.subtitleCalls.single.uri, isTrue);

      gateC.complete();
      await tester.pumpAndSettle();
      expect(fakeC.subtitleCalls.map((t) => t.id), ['https://sub.test/fa.srt']);

      controllerC.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'duration-triggered external sub-add does not hijack late container track and suppresses pre-map cues',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      const movieWithPersianSub = VideoDetails(
        videoId: '504',
        title: 'Container + External Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Persian', link: 'https://sub.test/fa.srt'),
        ],
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/m1.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      );
      controller.setActiveDetails(movieWithPersianSub);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      await tester.pumpWidget(
        _wrapPlayerHost(
          controller: controller,
          playerFactory: () {
            fakePlatform = FakePlatformPlayer();
            return Player(platformPlayer: fakePlatform);
          },
        ),
      );
      await tester.pump();

      // Any stray cue emitted before the external subtitle finishes loading & mapping
      // must be suppressed so wrong-language embedded cues never flash on screen.
      fakePlatform.emitSubtitle(['Wrong language cue']);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_subtitle_overlay')), findsNothing);

      // Duration arrives first (before tracks), triggering external sub-add for 'Persian'.
      fakePlatform.emitDuration(const Duration(minutes: 100));
      await tester.pump();
      expect(fakePlatform.subtitleCalls.length, 1);
      expect(fakePlatform.subtitleCalls.last.uri, isTrue);
      expect(fakePlatform.subtitleCalls.last.id, 'https://sub.test/fa.srt');

      // Still unmapped while container's embedded 'Persian' ('fa', SAME TITLE!)
      // and 'English' ('en') tracks arrive first: embedded cues remain suppressed,
      // AND neither Pass 1 nor Pass 2 may hijack container track '1' or '2'.
      fakePlatform.emitTracks(
        Tracks(
          video: [const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('1', 'Persian', 'fa'),
            const SubtitleTrack('2', 'English', 'en'),
          ],
        ),
      );
      fakePlatform.emitSubtitle(['Embedded cue before srt load']);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_subtitle_overlay')), findsNothing);

      // Now external 'Persian' finishes loading as track '3' ('auto'):
      // maps cleanly to '3', both embedded tracks stay visible in menu,
      // and cues render cleanly after mapping.
      fakePlatform.emitTracks(
        Tracks(
          video: [const VideoTrack('1', null, null)],
          subtitle: [
            SubtitleTrack.auto(),
            SubtitleTrack.no(),
            const SubtitleTrack('1', 'Persian', 'fa'),
            const SubtitleTrack('2', 'English', 'en'),
            const SubtitleTrack('3', 'Persian', 'auto'),
          ],
        ),
      );
      await tester.pump();

      fakePlatform.emitSubtitle(['زیرنویس فارسی']);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_subtitle_overlay')), findsOneWidget);
      expect(find.text('زیرنویس فارسی'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('player_subtitle_menu_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Persian'), findsWidgets); // chip + embedded menu item
      expect(find.text('English'), findsOneWidget);
      expect(
        find.text('Persian (${const AppStrings('fa').externalSubtitleTag})'),
        findsOneWidget,
      );

      // Switching away to English ('2') and back to External Persian reuses mapped ID '3'
      // (proving same-title container track '1' was never hijacked).
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.id, '2');

      await tester.tap(find.byKey(const ValueKey('player_subtitle_menu_btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Persian (${const AppStrings('fa').externalSubtitleTag})'),
      );
      await tester.pumpAndSettle();
      expect(fakePlatform.subtitleCalls.last.uri, isFalse);
      expect(fakePlatform.subtitleCalls.last.id, '3');

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ignores non-fatal hardware codec fallback messages, auto-clears transient error on playback progress, and pre-resolves redirect URLs',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      String? resolvedInput;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer<AppStateController>(
                builder: (context, ctrl, _) {
                  final pb = ctrl.activePlayback;
                  if (pb == null) {
                    return const SizedBox(key: ValueKey('host_unmounted'));
                  }
                  return PlayerScreen(
                    session: pb,
                    enableNativeEngine: false,
                    streamUrlResolver: (raw) async {
                      resolvedInput = raw;
                      return 'https://direct.cdn.test/resolved_ep1.mkv';
                    },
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

      expect(resolvedInput, 'https://cdn.test/ep1.mkv');
      expect(
        fakePlatform.openUrls.last,
        'https://direct.cdn.test/resolved_ep1.mkv',
      );

      // Non-fatal hwdec fallback errors must never block active playback.
      fakePlatform.emitError('Could not open codec.');
      fakePlatform.emitError('Failed setup for format vulkan');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      // Genuine fatal error displays the error overlay in Persian RTL with LTR BiDi error text,
      // and advancing playback auto-clears it.
      fakePlatform.emitError('Network connection reset');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_error_overlay')), findsOneWidget);
      final errorTextWidget = tester.widget<Text>(
        find.text('Network connection reset'),
      );
      expect(errorTextWidget.textDirection, TextDirection.ltr);

      fakePlatform.emitPlaying(true);
      fakePlatform.emitPosition(const Duration(seconds: 2));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'retries raw stream URL once on pre-resolved open failure and surfaces FFmpeg HTTP log detail on compact landscape',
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
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      late FakePlatformPlayer fakePlatform;
      var resolverCalls = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer<AppStateController>(
                builder: (context, ctrl, _) {
                  final pb = ctrl.activePlayback;
                  if (pb == null) {
                    return const SizedBox(key: ValueKey('host_unmounted'));
                  }
                  return PlayerScreen(
                    session: pb,
                    enableNativeEngine: false,
                    isMobileOverride: true,
                    streamUrlResolver: (raw) async {
                      resolverCalls++;
                      return 'http://jcloud.cihamrah.ir/token.mkv';
                    },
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

      expect(resolverCalls, 1);
      expect(fakePlatform.openUrls, ['http://jcloud.cihamrah.ir/token.mkv']);

      // Opening the pre-resolved URL fails before playback starts -> automatic direct fallback.
      fakePlatform.emitError(
        'Failed to open http://jcloud.cihamrah.ir/token.mkv.',
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(resolverCalls, 1);
      expect(fakePlatform.openUrls, [
        'http://jcloud.cihamrah.ir/token.mkv',
        'https://cdn.test/ep1.mkv',
      ]);
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      // Direct fallback fails too -> shows error overlay with appended FFmpeg HTTP detail, no loop.
      fakePlatform.emitLog(
        const PlayerLog(
          prefix: 'ffmpeg',
          level: 'error',
          text: 'http: HTTP error 403 Forbidden',
        ),
      );
      await tester.pump();
      fakePlatform.emitError('Failed to open https://cdn.test/ep1.mkv.');
      await tester.pump();
      await tester.pump();

      expect(fakePlatform.openUrls.length, 2);
      expect(find.byKey(const ValueKey('player_error_overlay')), findsOneWidget);
      expect(
        find.text(
          'Failed to open https://cdn.test/ep1.mkv.\nhttp: HTTP error 403 Forbidden',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ignores stale logs/errors while resolving or from previous episode, surfaces fail-open redirect errors, clears stale log on recovery, and wraps 255-char token URLs at 844x390',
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
      );
      controller.setActiveDetails(serieDetails);
      controller.startBuiltinPlayback();

      final resolveEp1 = Completer<String>();
      final resolveEp2 = Completer<String>();
      final longToken = 'A' * 255;
      final longRedirectUrl = 'http://jcloud.cihamrah.ir/$longToken.mkv';
      var resolveCall = 0;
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
                    return const SizedBox(key: ValueKey('host_unmounted'));
                  }
                  return PlayerScreen(
                    session: pb,
                    enableNativeEngine: false,
                    isMobileOverride: true,
                    streamUrlResolver: (_) {
                      resolveCall++;
                      return resolveCall == 1
                          ? resolveEp1.future
                          : resolveEp2.future;
                    },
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

      // Stale log and error while resolver is pending must be ignored.
      fakePlatform.emitLog(
        const PlayerLog(
          prefix: 'ffmpeg',
          level: 'error',
          text: 'http: HTTP error 502 Bad Gateway',
        ),
      );
      fakePlatform.emitError('Failed to open https://stale.cdn.test/old.mkv.');
      await tester.pump();
      await tester.pump();
      expect(fakePlatform.openUrls, isEmpty);
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      // Fail-open: resolver returns raw ep1 URL, then libmpv follows redirect and fails on the 255-char token URL.
      // This error MUST be surfaced (not swallowed) and wrap cleanly at 844x390.
      resolveEp1.complete('https://cdn.test/ep1.mkv');
      await tester.pump();
      await tester.pump();
      expect(fakePlatform.openUrls, ['https://cdn.test/ep1.mkv']);

      fakePlatform.emitLog(
        const PlayerLog(
          prefix: 'ffmpeg',
          level: 'fatal',
          text: 'http: Connection reset by peer',
        ),
      );
      await tester.pump();
      fakePlatform.emitError('Failed to open $longRedirectUrl.');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_error_overlay')), findsOneWidget);
      expect(
        find.text(
          'Failed to open $longRedirectUrl.\nhttp: Connection reset by peer',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('502 Bad Gateway'), findsNothing);
      expect(tester.takeException(), isNull);

      // Playback recovers -> clears both error overlay and _lastNetworkLogDetail.
      fakePlatform.emitPlaying(true);
      fakePlatform.emitPosition(const Duration(seconds: 3));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      // Later unrelated error must not carry the cleared "Connection reset by peer" detail.
      fakePlatform.emitError('Demuxer read error');
      await tester.pump();
      await tester.pump();
      expect(find.text('Demuxer read error'), findsOneWidget);
      expect(find.textContaining('Connection reset by peer'), findsNothing);

      // Switch to ep2 -> late error naming retired ep1 URL must be ignored (no overlay, no false fallback).
      controller.playNextEpisode();
      await tester.pump();
      await tester.pump();
      resolveEp2.complete('https://resolved.cdn.test/ep2.mkv');
      await tester.pump();
      await tester.pump();
      expect(fakePlatform.openUrls.last, 'https://resolved.cdn.test/ep2.mkv');

      fakePlatform.emitError('Failed to open https://cdn.test/ep1.mkv.');
      await tester.pump();
      await tester.pump();
      expect(fakePlatform.openUrls.length, 2);
      expect(find.byKey(const ValueKey('player_error_overlay')), findsNothing);

      controller.closePlayer();
      await tester.pumpAndSettle();
    },
  );
}
