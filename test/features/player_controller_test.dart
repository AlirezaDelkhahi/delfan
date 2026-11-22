import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/player/external_player_interface.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'details_selection_test.dart';

class _FailingExternalPlayer extends StubExternalPlayer {
  @override
  Future<ExternalLaunchResult> launch({
    required ExternalPlayerTarget target,
    required MediaLink link,
    required CdnRewriteParts cdn,
    String? subtitleUrl,
    String? mediaTitle,
    String? customExecutablePath,
    bool isLoggedIn = false,
    bool isVip = false,
  }) async {
    throw const DelfanException('VLC for Android is not installed.');
  }
}

void main() {
  group('Player resume persistence & trailer isolation', () {
    test('records episode progress to HistoryStore and advances next episode', () {
      final history = InMemoryHistoryStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: StubExternalPlayer(),
      );

      const serie = VideoDetails(
        videoId: '777',
        title: 'Test Serie',
        isMovie: false,
        trailerUrl: 'https://cdn.test/trailer777.mp4',
        cdn: CdnRewriteParts(),
        seasons: [
          Season(
            sessionTitle: 'Season 1',
            links: [
              MediaLink(
                id: 'ep1',
                name: 'Episode 1',
                link: 'https://cdn.test/ep1.mp4',
                btnPlayOnline: 'TFF',
              ),
              MediaLink(
                id: 'ep2',
                name: 'Episode 2',
                link: 'https://cdn.test/ep2.mp4',
                btnPlayOnline: 'TFF',
              ),
            ],
          ),
        ],
      );

      controller.setActiveDetails(serie);
      expect(controller.isMediaWatched('777'), isFalse);
      controller.startBuiltinPlayback();
      expect(controller.activePlayback?.linkId, 'ep1');
      expect(controller.activePlayback?.recordHistory, isTrue);
      // Immediately marked watched upon first play, while progress resumes separately.
      expect(controller.isLinkWatched('777', 'ep1'), isTrue);
      expect(controller.isMediaWatched('777'), isTrue);

      controller.recordPlaybackProgress(
        positionSeconds: 300,
        durationSeconds: 1200,
      );
      expect(controller.continueWatching.length, 1);
      expect(controller.continueWatching.first.positionSeconds, 300);

      // Next episode button advances to ep2 and marks it watched too
      expect(controller.findNextEpisodeLink()?.id, 'ep2');
      controller.playNextEpisode();
      expect(controller.activePlayback?.linkId, 'ep2');
      expect(controller.isLinkWatched('777', 'ep2'), isTrue);
    });

    test('trailer playback sets recordHistory=false and never overwrites watch history', () {
      final history = InMemoryHistoryStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: StubExternalPlayer(),
      );

      const movie = VideoDetails(
        videoId: '888',
        title: 'Movie With Trailer',
        isMovie: true,
        trailerUrl: 'https://cdn.test/trailer888.mp4',
        cdn: CdnRewriteParts(),
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/movie888.mp4',
            btnPlayOnline: 'TFF',
          ),
        ],
      );

      controller.setActiveDetails(movie);
      controller.startTrailerPlayback();
      expect(controller.activePlayback, isNotNull);
      expect(controller.activePlayback!.recordHistory, isFalse);

      controller.recordPlaybackProgress(
        positionSeconds: 45,
        durationSeconds: 90,
      );
      expect(controller.continueWatching, isEmpty);
      expect(controller.isMediaWatched('888'), isFalse);
      expect(controller.isLinkWatched('888', 'm1'), isFalse);
    });

    test('rejects non-HTTP/HTTPS stream and trailer URLs before opening built-in player', () {
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      const unsafeMovie = VideoDetails(
        videoId: '890',
        title: 'Unsafe URL Movie',
        isMovie: true,
        trailerUrl: 'file:///etc/shadow',
        cdn: CdnRewriteParts(),
        movieLinks: [
          MediaLink(
            id: 'm890',
            name: '1080p',
            link: 'file:///etc/passwd',
            btnPlayOnline: 'TFF',
          ),
        ],
      );

      controller.setActiveDetails(unsafeMovie);
      controller.startBuiltinPlayback();
      expect(controller.activePlayback, isNull);
      expect(controller.errorMessage, contains('HTTP'));

      controller.startTrailerPlayback();
      expect(controller.activePlayback, isNull);
      expect(controller.errorMessage, isNotEmpty);
    });

    test('external player launch marks link watched and sets resume notice', () async {
      final history = InMemoryHistoryStore();
      final ext = StubExternalPlayer();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: history,
        externalPlayer: ext,
      );

      const movie = VideoDetails(
        videoId: '889',
        title: 'External Play Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        movieLinks: [
          MediaLink(
            id: 'm889',
            name: '1080p',
            link: 'https://cdn.test/movie889.mp4',
            btnPlayOnline: 'TFF',
            btnPlayVlc: 'TFF',
          ),
        ],
      );

      controller.setActiveDetails(movie);
      await controller.launchInExternalPlayer(ExternalPlayerTarget.vlc);

      expect(ext.lastTarget, ExternalPlayerTarget.vlc);
      expect(controller.isLinkWatched('889', 'm889'), isTrue);
      expect(controller.statusMessage, isNotEmpty);
    });

    test('failed external player launch sets errorMessage and does not mark link watched', () async {
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: _FailingExternalPlayer(),
      );

      const movie = VideoDetails(
        videoId: '891',
        title: 'Failed External Play',
        isMovie: true,
        cdn: CdnRewriteParts(),
        movieLinks: [
          MediaLink(
            id: 'm891',
            name: '1080p',
            link: 'https://cdn.test/movie891.mp4',
            btnPlayOnline: 'TFF',
            btnPlayVlc: 'TFF',
          ),
        ],
      );

      controller.setActiveDetails(movie);
      await controller.launchInExternalPlayer(ExternalPlayerTarget.vlc);

      expect(controller.errorMessage, isNotEmpty);
      expect(controller.isLinkWatched('891', 'm891'), isFalse);
      expect(controller.isMediaWatched('891'), isFalse);
    });
  });
}
