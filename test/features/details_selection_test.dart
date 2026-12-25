import 'package:delfan_linux/core/api/delfan_api_interface.dart';
import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/models/media_item.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/player/external_player_interface.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/history_store_interface.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class StubApi implements DelfanApiInterface {
  StubApi({UserSession? initialSession}) : _session = initialSession;

  UserSession? _session;

  @override
  UserSession? get session => _session;

  @override
  String get activeBaseUrl => 'http://127.0.0.1:8080';

  @override
  String get androidId => '0123456789abcdef';

  @override
  bool get isUsingEnvOverride => true;

  @override
  Future<UserSession> bootstrap() async =>
      _session ??= const UserSession(loggedIn: true, steteAccount: 'T');

  @override
  Future<UserSession> login(String phone, String password) async =>
      _session = UserSession(
        loggedIn: true,
        userName: phone,
        steteAccount: 'T',
      );

  @override
  Future<void> logout() async => _session = const UserSession(loggedIn: false);

  @override
  Future<UserSession> refreshAccount() async => _session!;

  @override
  Future<UserSession> setTitleLanguage(String lang) async => _session!;

  @override
  Future<VitrinData> getVitrin() async => const VitrinData();

  @override
  Future<MediaPage> getMediaList({
    required bool isMovie,
    String origin = '2',
    String dub = '',
    int page = 1,
  }) async => const MediaPage(items: [], isEnd: true);

  @override
  Future<FilterOptionsData> getFilterOptions() async =>
      const FilterOptionsData(genres: [], countries: []);

  @override
  Future<MediaPage> search(SearchQuery query) async =>
      const MediaPage(items: [], isEnd: true);

  @override
  Future<CollectionPage> getCollections({int page = 1}) async =>
      const CollectionPage(items: [], isEnd: true);

  @override
  Future<MediaPage> getCollectionMovies(String collectionId, {int page = 1}) async =>
      const MediaPage(items: [], isEnd: true);

  @override
  Future<VideoDetails> getDetails(String videoId) async => VideoDetails(
    videoId: videoId,
    title: 'Sample',
    isMovie: false,
    cdn: const CdnRewriteParts(),
  );

  @override
  Future<List<MediaItem>> getFavorites({int page = 1}) async => const [];

  @override
  Future<bool> toggleFavorite(String videoId, {required bool add}) async => add;

  @override
  void close() {}
}

class InMemoryConfigStore implements ConfigStoreInterface {
  DelfanConfig current = const DelfanConfig(androidId: '0123456789abcdef');

  @override
  DelfanConfig load() => current;

  @override
  void save(DelfanConfig config) => current = config;
}

class InMemoryHistoryStore implements HistoryStoreInterface {
  final List<WatchProgressEntry> entries = [];
  final Map<String, Set<String>> watched = {};

  @override
  List<WatchProgressEntry> loadContinueWatching() => List.unmodifiable(entries);

  @override
  WatchProgressEntry? getEntry(String mediaId) {
    for (final e in entries) {
      if (e.mediaId == mediaId) return e;
    }
    return null;
  }

  @override
  void saveProgress(WatchProgressEntry entry, {bool markWatched = false}) {
    entries.removeWhere((e) => e.mediaId == entry.mediaId);
    if (!markWatched && !entry.isCompleted) {
      entries.insert(0, entry);
    }
    if (markWatched || entry.isCompleted) {
      watched.putIfAbsent(entry.mediaId, () => <String>{}).add(entry.linkId);
    }
  }

  @override
  void markLinkWatched(String mediaId, String linkId) {
    watched.putIfAbsent(mediaId, () => <String>{}).add(linkId);
  }

  @override
  void unmarkLinkWatched(String mediaId, String linkId) {
    final set = watched[mediaId];
    if (set == null) return;
    set.remove(linkId);
    if (set.isEmpty) {
      watched.remove(mediaId);
    }
  }

  @override
  void markLinksWatched(String mediaId, Iterable<String> linkIds) {
    final clean = linkIds.where((id) => id.isNotEmpty).toList();
    if (clean.isEmpty) return;
    watched.putIfAbsent(mediaId, () => <String>{}).addAll(clean);
  }

  @override
  void unmarkLinksWatched(String mediaId, Iterable<String> linkIds) {
    final set = watched[mediaId];
    if (set == null) return;
    for (final id in linkIds) {
      set.remove(id);
    }
    if (set.isEmpty) {
      watched.remove(mediaId);
    }
  }

  @override
  bool isLinkWatched(String mediaId, String linkId) =>
      watched[mediaId]?.contains(linkId) ?? false;

  @override
  Set<String> watchedLinksFor(String mediaId) => watched[mediaId] ?? <String>{};

  @override
  Map<String, Set<String>> loadAllWatchedLinks() => watched.map(
        (k, v) => MapEntry<String, Set<String>>(k, Set<String>.from(v)),
      );

  @override
  void replaceAll({
    required List<WatchProgressEntry> continueWatching,
    required Map<String, Set<String>> watchedLinks,
  }) {
    entries
      ..clear()
      ..addAll(continueWatching);
    watched.clear();
    watchedLinks.forEach((k, v) {
      if (v.isNotEmpty) {
        watched[k] = Set<String>.from(v);
      }
    });
  }

  @override
  void removeEntry(String mediaId) =>
      entries.removeWhere((e) => e.mediaId == mediaId);

  @override
  void clear() {
    entries.clear();
    watched.clear();
  }
}

class StubExternalPlayer implements ExternalPlayerInterface {
  ExternalPlayerTarget? lastTarget;
  String? lastCustomPath;
  int calls = 0;
  Set<String> validExecutables = <String>{'/stub/bin/celluloid'};

  @override
  String? resolveExecutable(String executableName) {
    final clean = executableName.trim();
    return validExecutables.contains(clean) ? clean : null;
  }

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
    calls++;
    lastTarget = target;
    lastCustomPath = customExecutablePath;
    return ExternalLaunchResult(
      executable: '/usr/bin/vlc',
      args: ['--', link.link],
      resolvedStreamUrl: link.link,
    );
  }

  @override
  void close() {}
}

class _FailingFavApi extends StubApi {
  _FailingFavApi()
    : super(
        initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
      );

  @override
  Future<List<MediaItem>> getFavorites({int page = 1}) async => const [
    MediaItem(videoId: 'f1', title: 'Existing Fav', isMovie: true),
  ];

  @override
  Future<bool> toggleFavorite(String videoId, {required bool add}) async {
    throw const DelfanNetworkException('Toggle failed');
  }
}

class _RacyDetailsApi extends StubApi {
  _RacyDetailsApi()
    : super(
        initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
      );

  @override
  Future<VideoDetails> getDetails(String videoId) async {
    if (videoId == 'slow') {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return VideoDetails(
      videoId: videoId,
      title: 'Title $videoId',
      isMovie: true,
      cdn: const CdnRewriteParts(),
    );
  }
}

void main() {
  group('Details season clamping, link selection & access gating', () {
    test('clamps season index and syncs season/link/subtitle on episode selection', () {
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      const multiSeasonSerie = VideoDetails(
        videoId: '900',
        title: 'Multi Season Serie',
        isMovie: false,
        cdn: CdnRewriteParts(
          htt: 'https://',
          videoSizer: 'cdn.',
          searchPlay: 'delfan',
          ply: '.ir',
          haveHd: '/dl/',
        ),
        subtitles: [
          SubtitleItem(title: 'Global Sub', link: 'https://sub.test/g.srt'),
        ],
        seasons: [
          Season(
            sessionTitle: 'Season 1',
            links: [
              MediaLink(
                id: 's1e1',
                name: 'S01E01',
                link: 'http://old.host/v/s1e1.mkv',
                btnPlayOnline: 'FTT', // disabled
              ),
              MediaLink(
                id: 's1e2',
                name: 'S01E02',
                link: 'http://old.host/v/s1e2.mkv',
                end: '?k=2',
                btnPlayOnline: 'TFT',
              ),
            ],
          ),
          Season(
            sessionTitle: 'Season 2',
            links: [
              MediaLink(
                id: 's2e1',
                name: 'S02E01',
                link: 'http://old.host/v/s2e1.mkv',
                subtitle: 'https://sub.test/s2e1.srt',
                end: '?k=3',
                btnPlayOnline: 'TFT',
              ),
            ],
          ),
        ],
      );

      controller.setActiveDetails(multiSeasonSerie);
      // Skips disabled s1e1 and picks s1e2 by default
      expect(controller.selectedSeasonIndex, 0);
      expect(controller.selectedLinkId, 's1e2');

      // Out-of-range season selection clamps safely to last season (index 1)
      controller.selectSeason(99);
      expect(controller.selectedSeasonIndex, 1);
      expect(controller.selectedLinkId, 's2e1');
      expect(controller.currentAvailableSubtitles.length, 2);

      // Launching link from Season 1 syncs season index back to 0
      controller.startBuiltinPlayback(
        linkOverride: multiSeasonSerie.seasons[0].links[1],
      );
      expect(controller.selectedSeasonIndex, 0);
      expect(controller.selectedLinkId, 's1e2');
      expect(
        controller.activePlayback?.streamUrl,
        'https://cdn.delfan.ir/dl/v/s1e2.mkv?k=2&s=mpp',
      );
    });

    test('blocks VIP link when user is not VIP and sets errorMessage', () {
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'F'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      const vipMovie = VideoDetails(
        videoId: '901',
        title: 'VIP Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        movieLinks: [
          MediaLink(
            id: 'vip1',
            name: '1080p VIP',
            link: 'https://cdn.test/vip.mkv',
            btnPlayOnline: 'TTT',
          ),
        ],
      );

      controller.setActiveDetails(vipMovie);
      controller.startBuiltinPlayback();

      expect(controller.activePlayback, isNull);
      expect(controller.errorMessage, contains('subscription'));
    });

    test('playWithDefaultPlayer dispatches to builtin, vlc, mpv, or custom', () async {
      final ext = StubExternalPlayer();
      final cfgStore = InMemoryConfigStore();
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: cfgStore,
        historyStore: InMemoryHistoryStore(),
        externalPlayer: ext,
      );

      const movie = VideoDetails(
        videoId: '902',
        title: 'Default Player Test',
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
      expect(controller.activePlayback, isNotNull);
      expect(ext.calls, 0);
      controller.closePlayer();

      controller.setDefaultPlayer('vlc');
      await controller.playWithDefaultPlayer();
      expect(ext.calls, 1);
      expect(ext.lastTarget, ExternalPlayerTarget.vlc);
      expect(controller.activePlayback, isNull);

      controller.setDefaultPlayer('mpv');
      await controller.playWithDefaultPlayer();
      expect(ext.calls, 2);
      expect(ext.lastTarget, ExternalPlayerTarget.mpv);

      controller.setDefaultPlayer('custom', customPath: '/usr/bin/celluloid');
      await controller.playWithDefaultPlayer();
      expect(ext.calls, 3);
      expect(ext.lastTarget, ExternalPlayerTarget.custom);
      expect(ext.lastCustomPath, '/usr/bin/celluloid');
    });

    test('toggleFavoriteFor persists local-first like even if remote sync fails', () async {
      final controller = AppStateController(
        api: _FailingFavApi(),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      await controller.loadFavorites();
      expect(controller.filteredFavorites.map((e) => e.videoId), ['f1']);

      const newItem = MediaItem(videoId: 'f2', title: 'New Fav', isMovie: true);
      await controller.toggleFavoriteFor(newItem);

      expect(controller.isFavorite('f2'), isTrue);
      expect(controller.filteredFavorites.map((e) => e.videoId), ['f2', 'f1']);
      expect(controller.errorMessage, isNull);
    });

    test('masks androidId, clears state on logout, and ignores stale openDetails responses', () async {
      final controller = AppStateController(
        api: _RacyDetailsApi(),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      expect(controller.maskedAndroidId, '••••••••cdef');

      final slowFuture = controller.openDetails('slow');
      final fastFuture = controller.openDetails('fast');
      await Future.wait(<Future<void>>[slowFuture, fastFuture]);

      expect(controller.activeDetails?.videoId, 'fast');

      await controller.logout();
      expect(controller.activeDetails, isNull);
      expect(controller.activePlayback, isNull);
      expect(controller.filteredFavorites, isEmpty);
    });

    test('openCollection, loadMoreCollection, and closeCollection paginate cleanly', () async {
      final api = _PagedCollectionApi();
      final controller = AppStateController(
        api: api,
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      await controller.openCollection(
        const CollectionItem(id: 'col-99', title: 'Top Picks'),
      );
      expect(controller.activeCollection?.id, 'col-99');
      expect(controller.collectionItems.map((e) => e.videoId), ['c1']);
      expect(controller.collectionIsEnd, isFalse);

      await controller.loadMoreCollection();
      expect(controller.collectionItems.map((e) => e.videoId), ['c1', 'c2']);
      expect(controller.collectionIsEnd, isTrue);

      controller.closeCollection();
      expect(controller.activeCollection, isNull);
      expect(controller.collectionItems, isEmpty);
    });

    test('startBuiltinPlayback distinguishes embedded-auto from explicit Off', () {
      final controller = AppStateController(
        api: StubApi(
          initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
        ),
        configStore: InMemoryConfigStore(),
        historyStore: InMemoryHistoryStore(),
        externalPlayer: StubExternalPlayer(),
      );

      const embeddedOnlyMovie = VideoDetails(
        videoId: '950',
        title: 'Embedded Sub Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Zip Pack', link: 'https://sub.test/subs.zip'),
        ],
        movieLinks: [
          MediaLink(
            id: 'm1',
            name: '1080p',
            link: 'https://cdn.test/movie.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      );

      controller.setActiveDetails(embeddedOnlyMovie);
      controller.startBuiltinPlayback();
      expect(controller.activePlayback?.subtitles, isEmpty);
      expect(controller.activePlayback?.initialSubtitle, isNull);
      expect(controller.activePlayback?.disableSubtitlesInitially, isFalse);

      const externalSubMovie = VideoDetails(
        videoId: '951',
        title: 'External Sub Movie',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Persian', link: 'https://sub.test/fa.srt'),
        ],
        movieLinks: [
          MediaLink(
            id: 'm2',
            name: '1080p',
            link: 'https://cdn.test/movie2.mkv',
            btnPlayOnline: 'TFF',
          ),
        ],
      );

      controller.setActiveDetails(externalSubMovie);
      controller.selectSubtitle('');
      controller.startBuiltinPlayback();
      expect(controller.activePlayback?.subtitles.length, 1);
      expect(controller.activePlayback?.initialSubtitle, isNull);
      expect(controller.activePlayback?.disableSubtitlesInitially, isTrue);
    });
  });
}

class _PagedCollectionApi extends StubApi {
  _PagedCollectionApi()
    : super(
        initialSession: const UserSession(loggedIn: true, steteAccount: 'T'),
      );

  @override
  Future<MediaPage> getCollectionMovies(String collectionId, {int page = 1}) async {
    if (page == 1) {
      return const MediaPage(
        items: [MediaItem(videoId: 'c1', title: 'Item 1')],
        isEnd: false,
      );
    }
    return const MediaPage(
      items: [MediaItem(videoId: 'c2', title: 'Item 2')],
      isEnd: true,
    );
  }
}
