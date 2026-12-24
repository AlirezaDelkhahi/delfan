import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

import '../../core/api/delfan_api_interface.dart';
import '../../core/api/delfan_exceptions.dart';
import '../../core/api/models/account_info.dart';
import '../../core/api/models/filter_options.dart';
import '../../core/api/models/media_details.dart';
import '../../core/api/models/media_item.dart';
import '../../core/api/models/search_query.dart';
import '../../core/api/models/vitrin_data.dart';
import '../../core/api/protocol.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/player/details_tags.dart';
import '../../core/player/download_handoff.dart';
import '../../core/player/external_player_interface.dart';
import '../../core/player/link_preference.dart';
import '../../core/player/stream_url_resolver.dart';
import '../../core/storage/backup_service.dart';
import '../../core/storage/config_store.dart';
import '../../core/storage/config_store_interface.dart';
import '../../core/storage/history_store_interface.dart';
import '../../core/storage/library_store_interface.dart';
import '../../core/update/app_updater_interface.dart';
import '../../core/update/external_url_launcher.dart';
import '../../core/update/update_checker_interface.dart';

enum AppSection {
  home,
  movies,
  series,
  search,
  favorites,
  settings,
}

enum LibraryMode { watchlist, liked }

enum LibraryMediaFilter { all, movies, series }

class ActivePlaybackSession {
  const ActivePlaybackSession({
    required this.mediaId,
    required this.title,
    required this.posterUrl,
    required this.isMovie,
    required this.streamUrl,
    required this.linkId,
    required this.qualityLabel,
    this.seasonTitle = '',
    this.subtitles = const [],
    this.initialSubtitle,
    this.disableSubtitlesInitially = false,
    this.initialPositionSeconds = 0,
    this.recordHistory = true,
  });

  final String mediaId;
  final String title;
  final String posterUrl;
  final bool isMovie;
  final String streamUrl;
  final String linkId;
  final String qualityLabel;
  final String seasonTitle;
  final List<SubtitleItem> subtitles;
  final SubtitleItem? initialSubtitle;
  final bool disableSubtitlesInitially;
  final int initialPositionSeconds;
  final bool recordHistory;
}

class AppStateController extends ChangeNotifier {
  AppStateController({
    required DelfanApiInterface api,
    required ConfigStoreInterface configStore,
    required HistoryStoreInterface historyStore,
    required ExternalPlayerInterface externalPlayer,
    LibraryStoreInterface? libraryStore,
    UpdateCheckerInterface? updateChecker,
    AppUpdaterInterface? appUpdater,
    ExternalUrlLauncherInterface? externalUrlLauncher,
    StreamUrlResolver? streamUrlResolver,
    String? configFilePath,
    String? initialWarning,
    bool? supportsExternalPlayers,
    bool? supportsVlcPlayer,
    bool? supportsDesktopExternalPlayers,
  }) : _api = api,
       _configStore = configStore,
       _historyStore = historyStore,
       _libraryStore = libraryStore ?? InMemoryLibraryStore(),
       _externalPlayer = externalPlayer,
       _updateChecker = updateChecker ?? const NoopUpdateChecker(),
       _appUpdater = appUpdater ?? const NoopAppUpdater(),
       _externalUrlLauncher =
           externalUrlLauncher ?? const PlatformExternalUrlLauncher(),
       _streamUrlResolver = streamUrlResolver ?? _identityStreamUrlResolver,
       _configFilePath = configFilePath ?? defaultConfigFilePath(),
       _supportsVlcPlayer =
           supportsVlcPlayer ?? supportsExternalPlayers ?? (!Platform.isIOS),
       _supportsDesktopExternalPlayers = supportsDesktopExternalPlayers ??
           supportsExternalPlayers ??
           (!Platform.isAndroid && !Platform.isIOS) {
    _config = _configStore.load();
    _continueWatching = _historyStore.loadContinueWatching();
    _syncLibraryFromStore();
    if (initialWarning != null && initialWarning.isNotEmpty) {
      _errorMessage = initialWarning;
    }
  }

  final DelfanApiInterface _api;
  final ConfigStoreInterface _configStore;
  final HistoryStoreInterface _historyStore;
  final LibraryStoreInterface _libraryStore;
  final ExternalPlayerInterface _externalPlayer;
  final UpdateCheckerInterface _updateChecker;
  final AppUpdaterInterface _appUpdater;
  final ExternalUrlLauncherInterface _externalUrlLauncher;
  final StreamUrlResolver _streamUrlResolver;
  final String _configFilePath;
  final Set<String> _dismissedEpisodeAlertIds = <String>{};

  static Future<String> _identityStreamUrlResolver(String url) async => url;
  final DelfanBackupService _backupService = const DelfanBackupService();
  final bool _supportsVlcPlayer;
  final bool _supportsDesktopExternalPlayers;

  late DelfanConfig _config;
  AppSection _currentSection = AppSection.home;
  bool _isBootstrapping = false;
  bool _isLoadingMovies = false;
  bool _isLoadingSeries = false;
  bool _isLoadingSearch = false;
  bool _isLoadingFavorites = false;
  bool _isLoadingDetails = false;
  bool _isLoadingCollection = false;

  int _moviesReqId = 0;
  int _seriesReqId = 0;
  int _searchReqId = 0;
  int _detailsReqId = 0;
  int _favoritesReqId = 0;
  int _collectionReqId = 0;
  int _sessionEpoch = 0;
  final Map<String, int> _favToggleSeq = <String, int>{};

  String? _errorMessage;
  String? _statusMessage;
  bool _isVpnBlocked = false;

  VitrinData? _vitrin;
  FilterOptionsData _filterOptions = const FilterOptionsData(
    genres: [],
    countries: [],
  );

  // Movies & Series catalog state
  String _movieOrigin = '2';
  String _movieDub = '';
  int _moviePage = 1;
  bool _movieIsEnd = false;
  List<MediaItem> _movies = const [];

  String _seriesOrigin = '2';
  String _seriesDub = '';
  int _seriesPage = 1;
  bool _seriesIsEnd = false;
  List<MediaItem> _series = const [];

  // Search state
  SearchQuery _searchQuery = const SearchQuery();
  bool _searchIsEnd = false;
  List<MediaItem> _searchResults = const [];

  // Local Library & Favorites state
  List<MediaItem> _savedItems = const [];
  final Set<String> _savedIds = <String>{};
  List<MediaItem> _likedItems = const [];
  final Set<String> _likedIds = <String>{};
  List<MediaItem> _remoteFavorites = const [];
  final Set<String> _remoteFavoriteIds = <String>{};
  final Set<String> _locallyUnlikedIds = <String>{};
  LibraryMode _libraryMode = LibraryMode.watchlist;
  LibraryMediaFilter _libraryMediaFilter = LibraryMediaFilter.all;
  int _favoritesPage = 1;
  bool _favoritesIsEnd = true;

  // Recent searches
  List<String> _recentSearches = const [];

  // In-memory catalog title index for the active API title language.
  final Map<String, String> _knownTitlesById = <String, String>{};
  int _languageReloadSeq = 0;
  String? _pendingDetailsVideoId;

  // Watch history
  List<WatchProgressEntry> _continueWatching = const [];

  // In-app update state
  AppUpdateInfo? _latestReleaseInfo;
  bool _isCheckingUpdates = false;
  bool _hasCheckedUpdates = false;
  String? _updateCheckError;
  UpdateInstallProgress _updateInstallProgress = const UpdateInstallProgress();
  UpdateCancellationToken? _updateCancelToken;
  bool _isDisposed = false;

  // Collection state
  CollectionItem? _activeCollection;
  List<MediaItem> _collectionItems = const [];
  int _collectionPage = 1;
  bool _collectionIsEnd = false;

  // Details & selection state
  VideoDetails? _activeDetails;
  int _selectedSeasonIndex = 0;
  String _selectedLinkId = '';
  String _selectedSubtitleUrl = '';

  // Active embedded playback
  ActivePlaybackSession? _activePlayback;

  DelfanConfig get config => _config;
  bool get supportsVlcPlayer => _supportsVlcPlayer;
  bool get supportsDesktopExternalPlayers => _supportsDesktopExternalPlayers;
  bool get supportsExternalPlayers =>
      _supportsVlcPlayer || _supportsDesktopExternalPlayers;
  AppStrings get strings => AppStrings(_config.uiLocale);
  bool get isPersian => strings.isFa;
  AppSection get currentSection => _currentSection;
  UserSession? get session => _api.session;
  String get activeBaseUrl => _api.activeBaseUrl;
  String get androidId => _api.androidId;

  String get maskedAndroidId {
    final id = androidId;
    if (id.isEmpty) return '';
    if (id.length <= 4) return '••••';
    return '••••••••${id.substring(id.length - 4)}';
  }

  bool get isBootstrapping => _isBootstrapping;
  bool get isLoadingMovies => _isLoadingMovies;
  bool get isLoadingSeries => _isLoadingSeries;
  bool get isLoadingCatalog => _isLoadingMovies || _isLoadingSeries;
  bool get isLoadingSearch => _isLoadingSearch;
  bool get isLoadingFavorites => _isLoadingFavorites;
  bool get isLoadingDetails => _isLoadingDetails;
  bool get isLoadingCollection => _isLoadingCollection;
  bool get isVpnBlocked => _isVpnBlocked;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;

  VitrinData? get vitrin => _vitrin;
  FilterOptionsData get filterOptions => _filterOptions;
  List<WatchProgressEntry> get continueWatching => _continueWatching;

  String get movieOrigin => _movieOrigin;
  String get movieDub => _movieDub;
  bool get movieIsEnd => _movieIsEnd;
  List<MediaItem> get movies => _movies;

  String get seriesOrigin => _seriesOrigin;
  String get seriesDub => _seriesDub;
  bool get seriesIsEnd => _seriesIsEnd;
  List<MediaItem> get series => _series;

  SearchQuery get searchQuery => _searchQuery;
  bool get searchIsEnd => _searchIsEnd;
  List<MediaItem> get searchResults => _searchResults;

  LibraryMode get libraryMode => _libraryMode;
  LibraryMediaFilter get libraryMediaFilter => _libraryMediaFilter;
  bool get favoritesMoviesTab =>
      _libraryMediaFilter == LibraryMediaFilter.movies;
  bool get favoritesIsEnd => _favoritesIsEnd;
  List<MediaItem> get savedItems => _savedItems;
  List<MediaItem> get likedItems => _mergedLikedItems();
  List<String> get recentSearches => _recentSearches;

  List<MediaItem> get watchlistUpdatedSeries {
    final updated = _vitrin?.updatedSerie ?? const <MediaItem>[];
    if (updated.isEmpty ||
        (_savedIds.isEmpty &&
            _likedIds.isEmpty &&
            _remoteFavoriteIds.isEmpty)) {
      return const <MediaItem>[];
    }
    final seen = <String>{};
    final result = <MediaItem>[];
    for (final item in updated) {
      final cleanId = item.videoId.trim();
      if (cleanId.isEmpty || _dismissedEpisodeAlertIds.contains(cleanId)) {
        continue;
      }
      final isTracked =
          _savedIds.contains(cleanId) ||
          _likedIds.contains(cleanId) ||
          (_remoteFavoriteIds.contains(cleanId) &&
              !_locallyUnlikedIds.contains(cleanId));
      if (isTracked && seen.add(cleanId)) {
        result.add(item);
      }
    }
    return result;
  }

  void dismissEpisodeAlert(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return;
    if (_dismissedEpisodeAlertIds.add(cleanId)) {
      notifyListeners();
    }
  }

  MediaItem? pickRandomFrom(
    List<MediaItem> pool, {
    bool preferUnwatched = true,
    Random? random,
  }) {
    final seen = <String>{};
    final deduped = <MediaItem>[];
    for (final item in pool) {
      final cleanId = item.videoId.trim();
      if (cleanId.isNotEmpty && seen.add(cleanId)) {
        deduped.add(item);
      }
    }
    if (deduped.isEmpty) return null;
    final candidates = preferUnwatched
        ? deduped.where((e) => !isMediaWatched(e.videoId.trim())).toList()
        : deduped;
    final source = candidates.isNotEmpty ? candidates : deduped;
    final rng = random ?? Random();
    return source[rng.nextInt(source.length)];
  }

  Future<MediaItem?> surpriseMeFromLibrary({Random? random}) async {
    final picked = pickRandomFrom(filteredLibraryItems, random: random);
    if (picked != null) {
      await openDetails(picked.videoId);
    }
    return picked;
  }

  Future<MediaItem?> surpriseMeFromSearch({Random? random}) async {
    final picked = pickRandomFrom(_searchResults, random: random);
    if (picked != null) {
      await openDetails(picked.videoId);
    }
    return picked;
  }

  Future<MediaItem?> surpriseMeFromHome({Random? random}) async {
    final v = _vitrin;
    if (v == null) return null;
    final pool = <MediaItem>[
      ...v.vige,
      ...v.newMovies,
      ...v.newSeries,
      ...v.updatedSerie,
      ...v.nostalgy,
    ];
    final picked = pickRandomFrom(pool, random: random);
    if (picked != null) {
      await openDetails(picked.videoId);
    }
    return picked;
  }

  Future<void> _navigateToSearchQuery(SearchQuery query) async {
    _searchQuery = query.copyWith(page: 1);
    _currentSection = AppSection.search;
    _detailsReqId++;
    _collectionReqId++;
    _isLoadingDetails = false;
    _isLoadingCollection = false;
    _activeDetails = null;
    _activeCollection = null;
    _collectionItems = const [];
    _collectionPage = 1;
    _collectionIsEnd = false;
    _activePlayback = null;
    await runSearch(reset: true);
  }

  Future<void> searchByActor(String actorName) async {
    final clean = actorName.trim();
    if (clean.isEmpty) return;
    await _navigateToSearchQuery(SearchQuery(query: clean));
  }

  Future<void> searchByGenreLabel(String label) async {
    final clean = label.trim();
    if (clean.isEmpty) return;
    final id = matchGenreId(clean, _filterOptions.genres) ??
        matchGenreId(clean, _vitrin?.genres ?? const []);
    await _navigateToSearchQuery(
      id != null ? SearchQuery(genre: id) : SearchQuery(query: clean),
    );
  }

  Future<void> searchByCountryLabel(String label) async {
    final clean = label.trim();
    if (clean.isEmpty) return;
    final id = matchCountryId(clean, _filterOptions.countries) ??
        matchCountryId(clean, _vitrin?.countries ?? const []);
    await _navigateToSearchQuery(
      id != null ? SearchQuery(country: id) : SearchQuery(query: clean),
    );
  }

  Future<bool> openImdbFor(String title, {String year = ''}) {
    final url = buildImdbSearchUrl(title: title, year: year);
    return _externalUrlLauncher.openImdbUrl(url);
  }

  ({int watched, int total}) getSeriesProgress(
    String videoId, {
    VideoDetails? detailsOverride,
  }) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) return (watched: 0, total: 0);
    final details = detailsOverride ??
        (_activeDetails?.videoId.trim() == cleanId ? _activeDetails : null);
    if (details != null && !details.isMovie) {
      var total = 0;
      var watched = 0;
      for (final season in details.seasons) {
        for (final link in season.links) {
          total++;
          if (_historyStore.isLinkWatched(cleanId, link.id)) {
            watched++;
          }
        }
      }
      return (watched: watched, total: total);
    }
    return (
      watched: _historyStore.watchedLinksFor(cleanId).length,
      total: _libraryStore.getSeriesEpisodeCount(cleanId) ?? 0,
    );
  }

  ({int seasonIndex, String seasonTitle, MediaLink link})?
      findNextUnwatchedEpisode(VideoDetails details) {
    if (details.isMovie) return null;
    final cleanId = details.videoId.trim();
    for (var sIdx = 0; sIdx < details.seasons.length; sIdx++) {
      final season = details.seasons[sIdx];
      for (final link in season.links) {
        if (!link.isOnlineDisabled &&
            !_historyStore.isLinkWatched(cleanId, link.id)) {
          return (
            seasonIndex: sIdx,
            seasonTitle: season.sessionTitle,
            link: link,
          );
        }
      }
    }
    return null;
  }

  Future<void> playNextUnwatchedEpisode() async {
    final d = _activeDetails;
    if (d == null || d.isMovie) return;
    final next = findNextUnwatchedEpisode(d);
    if (next == null) return;
    _selectedSeasonIndex = next.seasonIndex;
    _selectedLinkId = next.link.id;
    notifyListeners();
    await playWithDefaultPlayer(linkOverride: next.link);
  }

  Future<ResolvedDownloadInfo> resolveDirectDownloadLink(MediaLink link) async {
    final d = _activeDetails;
    if (d == null) {
      throw const DelfanApiException('No active media details available.');
    }
    final rawUrl = resolvePlayUrl(
      link,
      d.cdn,
      mode: 'mpp',
      isLoggedIn: session?.loggedIn ?? false,
      isVip: session?.isVip ?? false,
    ).trim();
    if (!isSafeExternalHttpUrl(rawUrl)) {
      throw const DelfanApiException(
        'Resolved download URL must be a valid HTTP or HTTPS URL.',
      );
    }
    var directUrl = rawUrl;
    try {
      final resolved = (await _streamUrlResolver(rawUrl)).trim();
      if (isSafeExternalHttpUrl(resolved)) {
        directUrl = resolved;
      }
    } on Object {
      // Fail open to raw play URL if redirect pre-resolution fails.
    }
    final filename = sanitizeDownloadFilename(
      d.isMovie ? d.title : '${d.title}_${link.name}',
      streamUrl: directUrl,
    );
    return ResolvedDownloadInfo(
      directUrl: directUrl,
      fallbackUrl: rawUrl,
      filename: filename,
      curlCommand: buildCurlDownloadCommand(directUrl, filename: filename),
      aria2Command: buildAria2cDownloadCommand(directUrl, filename: filename),
    );
  }

  Future<bool> openDownloadUrl(String url, {String? title}) =>
      _externalUrlLauncher.openDownloadUrl(url, title: title);

  String get appVersion => _updateChecker.currentVersion;
  AppUpdateInfo? get latestReleaseInfo => _latestReleaseInfo;
  bool get isCheckingUpdates => _isCheckingUpdates;
  bool get hasCheckedUpdates => _hasCheckedUpdates;
  String? get updateCheckError => _updateCheckError;
  UpdateInstallProgress get updateInstallProgress => _updateInstallProgress;
  bool get isInstallingUpdate {
    final phase = _updateInstallProgress.phase;
    return phase == UpdateInstallPhase.downloading ||
        phase == UpdateInstallPhase.verifying ||
        phase == UpdateInstallPhase.installing;
  }

  bool get canInstallUpdateInApp {
    final info = _latestReleaseInfo;
    return info != null && _appUpdater.canUpdateFrom(info);
  }

  bool get hasVisibleUpdateBanner {
    final info = _latestReleaseInfo;
    if (info == null || !info.hasUpdate) return false;
    return _config.dismissedUpdateVersion != info.latestVersion;
  }

  List<MediaItem> _mergedLikedItems() {
    final seen = <String>{};
    final merged = <MediaItem>[];
    for (final item in _likedItems) {
      if (item.videoId.isNotEmpty && seen.add(item.videoId)) {
        merged.add(item);
      }
    }
    for (final item in _remoteFavorites) {
      if (item.videoId.isNotEmpty &&
          !_locallyUnlikedIds.contains(item.videoId) &&
          seen.add(item.videoId)) {
        merged.add(item);
      }
    }
    return merged;
  }

  List<MediaItem> _applyMediaFilter(List<MediaItem> items) {
    switch (_libraryMediaFilter) {
      case LibraryMediaFilter.all:
        return items;
      case LibraryMediaFilter.movies:
        return items.where((item) => item.isMovie ?? true).toList();
      case LibraryMediaFilter.series:
        return items.where((item) => !(item.isMovie ?? true)).toList();
    }
  }

  List<MediaItem> get filteredFavorites =>
      _applyMediaFilter(_mergedLikedItems());

  List<MediaItem> get filteredLibraryItems {
    final source =
        _libraryMode == LibraryMode.watchlist ? _savedItems : _mergedLikedItems();
    return _applyMediaFilter(source);
  }

  void _syncLibraryFromStore() {
    _savedItems = _libraryStore.loadSaved();
    _savedIds
      ..clear()
      ..addAll(_savedItems.map((e) => e.videoId));
    _likedItems = _libraryStore.loadLiked();
    _likedIds
      ..clear()
      ..addAll(_likedItems.map((e) => e.videoId));
    _recentSearches = _libraryStore.loadRecentSearches();
  }

  CollectionItem? get activeCollection => _activeCollection;
  List<MediaItem> get collectionItems => _collectionItems;
  bool get collectionIsEnd => _collectionIsEnd;

  VideoDetails? get activeDetails => _activeDetails;
  int get selectedSeasonIndex => _selectedSeasonIndex;
  String get selectedLinkId => _selectedLinkId;
  String get selectedSubtitleUrl => _selectedSubtitleUrl;
  ActivePlaybackSession? get activePlayback => _activePlayback;

  @override
  void dispose() {
    _isDisposed = true;
    _updateCancelToken?.cancel();
    _updateCancelToken = null;
    _api.close();
    _externalPlayer.close();
    _updateChecker.close();
    _appUpdater.close();
    super.dispose();
  }

  List<MediaLink> get currentDetailsLinks {
    final d = _activeDetails;
    if (d == null) return const [];
    if (d.isMovie) return d.movieLinks;
    if (d.seasons.isEmpty) return const [];
    final clampedIdx = _selectedSeasonIndex.clamp(0, d.seasons.length - 1);
    return d.seasons[clampedIdx].links;
  }

  MediaLink? get currentSelectedLink {
    final links = currentDetailsLinks;
    if (links.isEmpty) return null;
    for (final link in links) {
      if (link.id == _selectedLinkId) {
        return link;
      }
    }
    return links.first;
  }

  List<SubtitleItem> get currentAvailableSubtitles {
    final d = _activeDetails;
    if (d == null) return const [];
    return collectSubtitles(d, currentSelectedLink);
  }

  bool isSaved(String videoId) => _savedIds.contains(videoId);

  bool isFavorite(String videoId) {
    if (_locallyUnlikedIds.contains(videoId)) {
      return false;
    }
    if (_likedIds.contains(videoId) || _remoteFavoriteIds.contains(videoId)) {
      return true;
    }
    if (_activeDetails?.videoId == videoId) {
      return _activeDetails!.isFavorite;
    }
    return false;
  }

  void toggleSavedFor(MediaItem item) {
    final cleanId = item.videoId.trim();
    if (cleanId.isEmpty) return;
    final nextSaved = !isSaved(cleanId);
    _libraryStore.setSaved(item, saved: nextSaved);
    _syncLibraryFromStore();
    notifyListeners();
  }

  bool isLinkWatched(String mediaId, String linkId) {
    return _historyStore.isLinkWatched(mediaId, linkId);
  }

  bool isMediaWatched(String mediaId) {
    return _historyStore.watchedLinksFor(mediaId).isNotEmpty;
  }

  bool isSeasonFullyWatched(String mediaId, List<MediaLink> links) {
    if (links.isEmpty) return false;
    return links.every((l) => _historyStore.isLinkWatched(mediaId, l.id));
  }

  void toggleLinkWatched(String mediaId, String linkId) {
    if (mediaId.isEmpty || linkId.isEmpty) return;
    if (_historyStore.isLinkWatched(mediaId, linkId)) {
      _historyStore.unmarkLinkWatched(mediaId, linkId);
    } else {
      _historyStore.markLinkWatched(mediaId, linkId);
    }
    notifyListeners();
  }

  void setSeasonWatched(
    String mediaId,
    List<MediaLink> links, {
    required bool watched,
  }) {
    if (mediaId.isEmpty || links.isEmpty) return;
    final ids = links.map((l) => l.id).where((id) => id.isNotEmpty);
    if (watched) {
      _historyStore.markLinksWatched(mediaId, ids);
    } else {
      _historyStore.unmarkLinksWatched(mediaId, ids);
    }
    notifyListeners();
  }

  void toggleMediaLinksWatched(String mediaId, List<MediaLink> links) {
    if (mediaId.isEmpty) return;
    if (isMediaWatched(mediaId)) {
      final existing = _historyStore.watchedLinksFor(mediaId);
      _historyStore.unmarkLinksWatched(mediaId, existing);
      _historyStore.removeEntry(mediaId);
      _continueWatching = _historyStore.loadContinueWatching();
    } else if (links.isNotEmpty) {
      final preferred = pickPreferredLink(
        links,
        preferredQuality: _config.preferredQuality,
        preferredTrack: _config.preferredTrack,
      );
      if (preferred != null) {
        _historyStore.markLinkWatched(mediaId, preferred.id);
      }
    }
    notifyListeners();
  }

  bool isExecutableAvailable(String executableName) {
    return _externalPlayer.resolveExecutable(executableName) != null;
  }

  void clearMessages() {
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();
  }

  void _handleError(Object error) {
    if (error is VpnBlockedException) {
      _isVpnBlocked = true;
      _errorMessage = error.message;
    } else if (error is DelfanException) {
      _errorMessage = error.message;
    } else {
      _errorMessage = error.toString();
    }
  }

  Future<void> _hydrateFavoritesQuietly() async {
    if (session?.loggedIn != true) {
      return;
    }
    final reqId = ++_favoritesReqId;
    final epoch = _sessionEpoch;
    try {
      final items = await _api.getFavorites(page: 1);
      if (reqId != _favoritesReqId || epoch != _sessionEpoch) {
        return;
      }
      _remoteFavorites = items;
      _remoteFavoriteIds
        ..clear()
        ..addAll(items.map((e) => e.videoId));
      _favoritesPage = items.isEmpty ? 1 : 2;
      _favoritesIsEnd = items.isEmpty;
      notifyListeners();
    } on Object {
      // Quiet background hydration; local likes/library still work offline.
    }
  }

  Future<void> initialize() async {
    _isBootstrapping = true;
    _errorMessage = null;
    _isVpnBlocked = false;
    notifyListeners();

    try {
      await _api.bootstrap();
      final vitrinData = await _api.getVitrin();
      _vitrin = vitrinData;
      _indexVitrin(vitrinData);
      if (vitrinData.genres.isNotEmpty || vitrinData.countries.isNotEmpty) {
        _filterOptions = FilterOptionsData(
          genres: vitrinData.genres,
          countries: vitrinData.countries,
        );
      } else {
        _filterOptions = await _api.getFilterOptions();
      }
      if (session?.loggedIn == true) {
        unawaited(_hydrateFavoritesQuietly());
      }
    } on Object catch (err) {
      _handleError(err);
    } finally {
      _isBootstrapping = false;
      notifyListeners();
      unawaited(checkForUpdates(userInitiated: false));
    }
  }

  Future<void> checkForUpdates({bool userInitiated = false}) async {
    if (_isCheckingUpdates) return;
    _isCheckingUpdates = true;
    if (userInitiated) {
      _updateCheckError = null;
      _statusMessage = null;
    }
    notifyListeners();

    try {
      final info = await _updateChecker.checkForUpdate();
      _hasCheckedUpdates = true;
      if (info == null) {
        if (userInitiated) {
          _updateCheckError = strings.updateCheckFailed;
        }
      } else {
        _latestReleaseInfo = info;
        _updateCheckError = null;
        if (userInitiated) {
          if (info.hasUpdate) {
            _statusMessage = strings.updateAvailableBanner(info.latestVersion);
          } else {
            _statusMessage = strings.upToDateMessage;
          }
        }
      }
    } on Object {
      if (userInitiated) {
        _updateCheckError = strings.updateCheckFailed;
      }
    } finally {
      _isCheckingUpdates = false;
      notifyListeners();
    }
  }

  void dismissUpdateBanner() {
    final version = _latestReleaseInfo?.latestVersion ?? '';
    if (version.isEmpty) return;
    _config = _config.copyWith(dismissedUpdateVersion: version);
    _configStore.save(_config);
    notifyListeners();
  }

  Future<bool> openUpdateUrl(String url) => _externalUrlLauncher.openUrl(url);

  Future<void> installAvailableUpdate() async {
    final info = _latestReleaseInfo;
    if (info == null || !canInstallUpdateInApp || isInstallingUpdate) {
      return;
    }
    final token = UpdateCancellationToken();
    _updateCancelToken = token;
    _updateInstallProgress = const UpdateInstallProgress(
      phase: UpdateInstallPhase.downloading,
    );
    notifyListeners();

    try {
      await _appUpdater.downloadAndInstall(
        info,
        onProgress: (progress) {
          if (_isDisposed || !identical(_updateCancelToken, token)) return;
          _updateInstallProgress = progress;
          notifyListeners();
        },
        cancelToken: token,
      );
      if (!_isDisposed && identical(_updateCancelToken, token)) {
        if (_updateInstallProgress.phase != UpdateInstallPhase.completed) {
          _updateInstallProgress = const UpdateInstallProgress(
            phase: UpdateInstallPhase.completed,
          );
        }
      }
    } on UpdateCancelledException {
      if (!_isDisposed && identical(_updateCancelToken, token)) {
        _updateInstallProgress = const UpdateInstallProgress();
      }
    } on Object catch (err) {
      if (!_isDisposed && identical(_updateCancelToken, token)) {
        final detail = err is DelfanException ? err.message : err.toString();
        _updateInstallProgress = UpdateInstallProgress(
          phase: UpdateInstallPhase.error,
          errorMessage: detail,
        );
      }
    } finally {
      if (identical(_updateCancelToken, token)) {
        _updateCancelToken = null;
        if (!_isDisposed) {
          notifyListeners();
        }
      }
    }
  }

  void cancelUpdateInstall() {
    _updateCancelToken?.cancel();
  }

  void selectSection(AppSection section) {
    _currentSection = section;
    _detailsReqId++;
    _collectionReqId++;
    _isLoadingDetails = false;
    _isLoadingCollection = false;
    _activeDetails = null;
    _activeCollection = null;
    _collectionItems = const [];
    _collectionPage = 1;
    _collectionIsEnd = false;
    _activePlayback = null;
    _errorMessage = null;
    notifyListeners();

    if (section == AppSection.movies && _movies.isEmpty) {
      loadMovies(reset: true);
    } else if (section == AppSection.series && _series.isEmpty) {
      loadSeries(reset: true);
    } else if (section == AppSection.favorites) {
      loadFavorites(reset: true);
    }
  }

  void _indexMediaItems(Iterable<MediaItem> items) {
    for (final item in items) {
      final id = item.videoId.trim();
      final title = item.title.trim();
      if (id.isNotEmpty && title.isNotEmpty) {
        _knownTitlesById[id] = title;
      }
    }
  }

  void _indexVitrin(VitrinData vitrin) {
    _indexMediaItems(vitrin.vige);
    _indexMediaItems(vitrin.updatedSerie);
    _indexMediaItems(vitrin.newMovies);
    _indexMediaItems(vitrin.newSeries);
    _indexMediaItems(vitrin.nostalgy);
  }

  String resolveDisplayTitle(String videoId, String fallbackTitle) {
    final known = _knownTitlesById[videoId.trim()];
    if (known != null && known.isNotEmpty) {
      return known;
    }
    return fallbackTitle;
  }

  bool get _hasActiveSearchFilters {
    final q = _searchQuery;
    return q.query.trim().isNotEmpty ||
        q.mediaType.isNotEmpty ||
        q.dub.isNotEmpty ||
        q.genre.isNotEmpty ||
        q.country.isNotEmpty ||
        q.imdb.trim().isNotEmpty ||
        q.sortBy.isNotEmpty ||
        q.yearFrom.trim().isNotEmpty ||
        q.yearTo.trim().isNotEmpty ||
        q.stateSerie.isNotEmpty;
  }

  String get _effectiveRequestTitleLanguage {
    if (_config.titleLanguage == 'en') return 'EN';
    if (_config.titleLanguage == 'fa') return 'Fa';
    if (_config.uiLocale == 'en') return 'EN';
    final serverLang = (session?.languegTitleMovies ?? '').trim().toLowerCase();
    if (serverLang == 'en') return 'EN';
    return 'Fa';
  }

  Future<void> _reloadCatalogForLanguageChange() async {
    final seq = ++_languageReloadSeq;
    final reloadDetailsId = _activeDetails?.videoId ?? _pendingDetailsVideoId;
    final reloadDetailsLinkId = _selectedLinkId;
    final reloadCollection = _activeCollection;
    final wasPlaying = _activePlayback != null;

    _knownTitlesById.clear();
    _moviesReqId++;
    _seriesReqId++;
    _searchReqId++;
    _collectionReqId++;
    _detailsReqId++;
    _favoritesReqId++;

    _movies = const [];
    _moviePage = 1;
    _movieIsEnd = false;
    _isLoadingMovies = _currentSection == AppSection.movies;
    _series = const [];
    _seriesPage = 1;
    _seriesIsEnd = false;
    _isLoadingSeries = _currentSection == AppSection.series;
    _searchResults = const [];
    _searchQuery = _searchQuery.copyWith(page: 1);
    _searchIsEnd = false;
    _isLoadingSearch = false;
    _collectionItems = const [];
    _collectionPage = 1;
    _collectionIsEnd = false;
    _isLoadingCollection = false;
    _isLoadingDetails = false;
    _isLoadingFavorites = false;
    _pendingDetailsVideoId = null;
    notifyListeners();

    try {
      final vitrinData = await _api.getVitrin();
      if (seq != _languageReloadSeq || _isDisposed) return;
      _vitrin = vitrinData;
      _indexVitrin(vitrinData);
      if (vitrinData.genres.isNotEmpty || vitrinData.countries.isNotEmpty) {
        _filterOptions = FilterOptionsData(
          genres: vitrinData.genres,
          countries: vitrinData.countries,
        );
      }
      notifyListeners();
    } on Object {
      // Fail quietly on language refresh so the UI stays responsive.
    }

    if (seq != _languageReloadSeq || _isDisposed) return;
    if (reloadDetailsId != null && !wasPlaying) {
      unawaited(
        openDetails(reloadDetailsId, preferredLinkId: reloadDetailsLinkId),
      );
    } else if (reloadCollection != null) {
      unawaited(openCollection(reloadCollection));
    } else if (_currentSection == AppSection.movies) {
      unawaited(loadMovies(reset: true));
    } else if (_currentSection == AppSection.series) {
      unawaited(loadSeries(reset: true));
    } else if (_currentSection == AppSection.search && _hasActiveSearchFilters) {
      unawaited(runSearch(reset: true));
    } else {
      if (_isLoadingMovies) {
        _isLoadingMovies = false;
        notifyListeners();
      }
      if (_isLoadingSeries) {
        _isLoadingSeries = false;
        notifyListeners();
      }
    }
  }

  void toggleUiLocale() {
    final prevApiLang = _effectiveRequestTitleLanguage;
    final nextLocale = isPersian ? 'en' : 'fa';
    _config = _config.copyWith(uiLocale: nextLocale);
    _configStore.save(_config);
    final nextApiLang = _effectiveRequestTitleLanguage;
    notifyListeners();
    if (prevApiLang != nextApiLang) {
      unawaited(_reloadCatalogForLanguageChange());
    }
  }

  void setTitleLanguagePreference(String lang) {
    final clean = lang.trim().toLowerCase();
    const valid = <String>{'auto', 'fa', 'en'};
    if (!valid.contains(clean)) return;
    final prevApiLang = _effectiveRequestTitleLanguage;
    if (_config.titleLanguage == clean) return;
    _config = _config.copyWith(titleLanguage: clean);
    _configStore.save(_config);
    final nextApiLang = _effectiveRequestTitleLanguage;
    notifyListeners();
    if (prevApiLang != nextApiLang) {
      unawaited(_reloadCatalogForLanguageChange());
    }
  }

  void setDefaultPlayer(String player, {String? customPath}) {
    _config = _config.copyWith(
      defaultPlayer: player,
      customPlayerPath: customPath ?? _config.customPlayerPath,
    );
    _configStore.save(_config);
    notifyListeners();
  }

  void setPreferredMediaOptions({String? quality, String? track}) {
    _config = _config.copyWith(
      preferredQuality: quality,
      preferredTrack: track,
    );
    _configStore.save(_config);
    notifyListeners();
  }

  void setSubtitleSize(String size) {
    _config = _config.copyWith(subtitleSize: size);
    _configStore.save(_config);
    notifyListeners();
  }

  void removeRecentSearch(String query) {
    _libraryStore.removeRecentSearch(query);
    _syncLibraryFromStore();
    notifyListeners();
  }

  void clearRecentSearches() {
    _libraryStore.clearRecentSearches();
    _syncLibraryFromStore();
    notifyListeners();
  }

  String exportBackupJson() {
    return _backupService.exportJson(
      config: _config,
      libraryStore: _libraryStore,
      historyStore: _historyStore,
    );
  }

  ({String json, String? filePath}) exportBackup() {
    final json = exportBackupJson();
    String? writtenPath;
    try {
      writtenPath = _backupService.writeBackupFile(
        json,
        configFilePath: _configFilePath,
      );
    } on Object {
      // Clipboard copy still works even if directory is read-only.
    }
    return (json: json, filePath: writtenPath);
  }

  String? readLocalBackupFile() {
    return _backupService.readBackupFileIfExists(
      configFilePath: _configFilePath,
    );
  }

  BackupImportSummary importBackupJson(String rawJson, {bool merge = true}) {
    final prevApiLang = _effectiveRequestTitleLanguage;
    final summary = _backupService.importJson(
      rawJson,
      configStore: _configStore,
      libraryStore: _libraryStore,
      historyStore: _historyStore,
      merge: merge,
    );
    _config = _configStore.load();
    final nextApiLang = _effectiveRequestTitleLanguage;
    _continueWatching = _historyStore.loadContinueWatching();
    _syncLibraryFromStore();
    if (!merge) {
      _locallyUnlikedIds.clear();
    } else {
      _locallyUnlikedIds.removeAll(_likedIds);
    }
    _statusMessage = strings.backupImportedNotice;
    notifyListeners();
    if (prevApiLang != nextApiLang) {
      unawaited(_reloadCatalogForLanguageChange());
    }
    return summary;
  }

  Future<void> loadMovies({
    bool reset = false,
    String? origin,
    String? dub,
  }) async {
    if (origin != null) _movieOrigin = origin;
    if (dub != null) _movieDub = dub;
    if (reset) {
      _moviePage = 1;
      _movieIsEnd = false;
      _movies = const [];
    } else if (_movieIsEnd || _isLoadingMovies) {
      return;
    }

    final reqId = ++_moviesReqId;
    final requestedPage = _moviePage;
    _isLoadingMovies = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final page = await _api.getMediaList(
        isMovie: true,
        origin: _movieOrigin,
        dub: _movieDub,
        page: requestedPage,
      );
      if (reqId != _moviesReqId) return;
      _movies = reset ? page.items : <MediaItem>[..._movies, ...page.items];
      _indexMediaItems(page.items);
      _movieIsEnd = page.isEnd;
      if (!_movieIsEnd) {
        _moviePage++;
      }
    } on Object catch (err) {
      if (reqId == _moviesReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _moviesReqId) {
        _isLoadingMovies = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadSeries({
    bool reset = false,
    String? origin,
    String? dub,
  }) async {
    if (origin != null) _seriesOrigin = origin;
    if (dub != null) _seriesDub = dub;
    if (reset) {
      _seriesPage = 1;
      _seriesIsEnd = false;
      _series = const [];
    } else if (_seriesIsEnd || _isLoadingSeries) {
      return;
    }

    final reqId = ++_seriesReqId;
    final requestedPage = _seriesPage;
    _isLoadingSeries = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final page = await _api.getMediaList(
        isMovie: false,
        origin: _seriesOrigin,
        dub: _seriesDub,
        page: requestedPage,
      );
      if (reqId != _seriesReqId) return;
      _series = reset ? page.items : <MediaItem>[..._series, ...page.items];
      _indexMediaItems(page.items);
      _seriesIsEnd = page.isEnd;
      if (!_seriesIsEnd) {
        _seriesPage++;
      }
    } on Object catch (err) {
      if (reqId == _seriesReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _seriesReqId) {
        _isLoadingSeries = false;
        notifyListeners();
      }
    }
  }

  void updateSearchQuery(SearchQuery query) {
    _searchQuery = query;
    notifyListeners();
  }

  void resetSearchFilters() {
    _searchQuery = SearchQuery(query: _searchQuery.query);
    notifyListeners();
  }

  Future<void> runSearch({bool reset = true, String? quickText}) async {
    if (quickText != null) {
      _searchQuery = _searchQuery.copyWith(query: quickText, page: 1);
      _currentSection = AppSection.search;
      _detailsReqId++;
      _collectionReqId++;
      _isLoadingDetails = false;
      _isLoadingCollection = false;
      _activeDetails = null;
      _activeCollection = null;
      _collectionItems = const [];
      _collectionPage = 1;
      _collectionIsEnd = false;
      _activePlayback = null;
    }
    if (reset) {
      final cleanTerm = _searchQuery.query.trim();
      if (cleanTerm.isNotEmpty) {
        _libraryStore.addRecentSearch(cleanTerm);
        _recentSearches = _libraryStore.loadRecentSearches();
      }
      _searchQuery = _searchQuery.copyWith(page: 1);
      _searchIsEnd = false;
      _searchResults = const [];
    } else if (_searchIsEnd || _isLoadingSearch) {
      return;
    }

    final reqId = ++_searchReqId;
    final querySnapshot = _searchQuery;
    _isLoadingSearch = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final page = await _api.search(querySnapshot);
      if (reqId != _searchReqId) return;
      _searchResults = reset
          ? page.items
          : <MediaItem>[..._searchResults, ...page.items];
      _indexMediaItems(page.items);
      _searchIsEnd = page.isEnd;
      if (!_searchIsEnd) {
        _searchQuery = _searchQuery.copyWith(page: querySnapshot.page + 1);
      }
    } on Object catch (err) {
      if (reqId == _searchReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _searchReqId) {
        _isLoadingSearch = false;
        notifyListeners();
      }
    }
  }

  void setLibraryMode(LibraryMode mode) {
    if (_libraryMode == mode) return;
    _libraryMode = mode;
    notifyListeners();
  }

  void setLibraryMediaFilter(LibraryMediaFilter filter) {
    if (_libraryMediaFilter == filter) return;
    _libraryMediaFilter = filter;
    notifyListeners();
  }

  void setFavoritesMoviesTab(bool isMovies) {
    _libraryMediaFilter =
        isMovies ? LibraryMediaFilter.movies : LibraryMediaFilter.series;
    notifyListeners();
  }

  Future<void> loadFavorites({bool reset = true}) async {
    _syncLibraryFromStore();
    if (session?.loggedIn != true) {
      _favoritesIsEnd = true;
      _isLoadingFavorites = false;
      notifyListeners();
      return;
    }
    if (reset) {
      _favoritesPage = 1;
      _favoritesIsEnd = false;
    } else if (_favoritesIsEnd || _isLoadingFavorites) {
      return;
    }

    final reqId = ++_favoritesReqId;
    final requestedPage = _favoritesPage;
    _isLoadingFavorites = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final items = await _api.getFavorites(page: requestedPage);
      if (reqId != _favoritesReqId) return;

      if (reset) {
        _remoteFavorites = items;
        _remoteFavoriteIds
          ..clear()
          ..addAll(items.map((e) => e.videoId));
      } else {
        final seen = _remoteFavorites.map((e) => e.videoId).toSet();
        final merged = <MediaItem>[..._remoteFavorites];
        for (final item in items) {
          if (seen.add(item.videoId)) {
            merged.add(item);
          }
        }
        _remoteFavorites = merged;
        _remoteFavoriteIds.addAll(items.map((e) => e.videoId));
      }

      if (items.isEmpty) {
        _favoritesIsEnd = true;
      } else {
        _favoritesPage++;
      }
    } on Object catch (err) {
      if (reqId == _favoritesReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _favoritesReqId) {
        _isLoadingFavorites = false;
        notifyListeners();
      }
    }
  }

  Future<void> toggleFavoriteFor(MediaItem item) async {
    final cleanId = item.videoId.trim();
    if (cleanId.isEmpty) return;
    final nextFav = !isFavorite(cleanId);

    // Local-first: works instantly for guests and offline users.
    _libraryStore.setLiked(item, liked: nextFav);
    if (nextFav) {
      _locallyUnlikedIds.remove(cleanId);
    } else {
      _locallyUnlikedIds.add(cleanId);
      _remoteFavoriteIds.remove(cleanId);
      _remoteFavorites =
          _remoteFavorites.where((e) => e.videoId != cleanId).toList();
    }
    _syncLibraryFromStore();
    if (_activeDetails?.videoId == cleanId) {
      _activeDetails = _activeDetails!.copyWith(isFavorite: nextFav);
    }
    notifyListeners();

    // Optional best-effort server sync when logged in; never rolls back local like.
    if (session?.loggedIn == true) {
      final epoch = _sessionEpoch;
      final seq = (_favToggleSeq[cleanId] ?? 0) + 1;
      _favToggleSeq[cleanId] = seq;
      try {
        await _api.toggleFavorite(cleanId, add: nextFav);
        if (epoch != _sessionEpoch || _favToggleSeq[cleanId] != seq) {
          return;
        }
        if (nextFav) {
          _remoteFavoriteIds.add(cleanId);
        } else {
          _remoteFavoriteIds.remove(cleanId);
        }
      } on Object {
        // Keep local like intact even if remote favorite sync fails.
      }
    }
  }

  Future<void> openCollection(CollectionItem collection) async {
    final cleanId = collection.id.trim();
    if (cleanId.isEmpty) {
      if (collection.title.trim().isNotEmpty) {
        await runSearch(reset: true, quickText: collection.title.trim());
      }
      return;
    }
    final reqId = ++_collectionReqId;
    _activeCollection = collection;
    _collectionItems = const [];
    _collectionPage = 1;
    _collectionIsEnd = false;
    _isLoadingCollection = true;
    _errorMessage = null;
    _activeDetails = null;
    _activePlayback = null;
    notifyListeners();

    try {
      final page = await _api.getCollectionMovies(cleanId, page: 1);
      if (reqId != _collectionReqId) return;
      _collectionItems = page.items;
      _indexMediaItems(page.items);
      _collectionIsEnd = page.isEnd;
      if (!_collectionIsEnd) {
        _collectionPage = 2;
      }
    } on Object catch (err) {
      if (reqId == _collectionReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _collectionReqId) {
        _isLoadingCollection = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreCollection() async {
    final col = _activeCollection;
    if (col == null || _collectionIsEnd || _isLoadingCollection) {
      return;
    }
    final reqId = ++_collectionReqId;
    final requestedPage = _collectionPage;
    _isLoadingCollection = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final page = await _api.getCollectionMovies(
        col.id.trim(),
        page: requestedPage,
      );
      if (reqId != _collectionReqId) return;
      final seen = _collectionItems.map((e) => e.videoId).toSet();
      final merged = <MediaItem>[..._collectionItems];
      for (final item in page.items) {
        if (seen.add(item.videoId)) {
          merged.add(item);
        }
      }
      _collectionItems = merged;
      _indexMediaItems(page.items);
      _collectionIsEnd = page.isEnd;
      if (!_collectionIsEnd) {
        _collectionPage++;
      }
    } on Object catch (err) {
      if (reqId == _collectionReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _collectionReqId) {
        _isLoadingCollection = false;
        notifyListeners();
      }
    }
  }

  void closeCollection() {
    _collectionReqId++;
    _isLoadingCollection = false;
    _activeCollection = null;
    _collectionItems = const [];
    _collectionPage = 1;
    _collectionIsEnd = false;
    notifyListeners();
  }

  Future<void> openDetails(String videoId, {String? preferredLinkId}) async {
    final reqId = ++_detailsReqId;
    _pendingDetailsVideoId = videoId;
    _isLoadingDetails = true;
    _errorMessage = null;
    _activePlayback = null;
    notifyListeners();

    try {
      final details = await _api.getDetails(videoId);
      if (reqId != _detailsReqId) return;
      _pendingDetailsVideoId = null;
      setActiveDetails(details, preferredLinkId: preferredLinkId);
    } on Object catch (err) {
      if (reqId == _detailsReqId) {
        _pendingDetailsVideoId = null;
        _handleError(err);
      }
    } finally {
      if (reqId == _detailsReqId) {
        _pendingDetailsVideoId = null;
        _isLoadingDetails = false;
        notifyListeners();
      }
    }
  }

  void setActiveDetails(
    VideoDetails details, {
    String? preferredLinkId,
  }) {
    final cleanId = details.videoId.trim();
    if (cleanId.isNotEmpty) {
      _dismissedEpisodeAlertIds.add(cleanId);
    }
    if (!details.isFavorite && !_likedIds.contains(cleanId)) {
      _remoteFavoriteIds.remove(cleanId);
    }
    final effectiveFavorite = details.isFavorite
        ? !_locallyUnlikedIds.contains(cleanId)
        : _likedIds.contains(cleanId);
    _activeDetails = details.copyWith(isFavorite: effectiveFavorite);
    if (cleanId.isNotEmpty && details.title.trim().isNotEmpty) {
      _knownTitlesById[cleanId] = details.title.trim();
    }
    _indexMediaItems(details.relatedMovies);
    if (details.isFavorite && !_locallyUnlikedIds.contains(cleanId)) {
      _remoteFavoriteIds.add(cleanId);
    }
    if (!details.isMovie) {
      var totalEpisodes = 0;
      for (final season in details.seasons) {
        totalEpisodes += season.links.length;
      }
      if (totalEpisodes > 0) {
        _libraryStore.setSeriesEpisodeCount(cleanId, totalEpisodes);
      }
    }

    // Clamp season index
    _selectedSeasonIndex = 0;
    if (!details.isMovie && details.seasons.isNotEmpty && preferredLinkId != null) {
      for (var i = 0; i < details.seasons.length; i++) {
        if (details.seasons[i].links.any((l) => l.id == preferredLinkId)) {
          _selectedSeasonIndex = i;
          break;
        }
      }
    }

    final links = currentDetailsLinks;
    if (preferredLinkId != null && links.any((l) => l.id == preferredLinkId)) {
      _selectedLinkId = preferredLinkId;
    } else {
      final preferred = pickPreferredLink(
        links,
        preferredQuality: _config.preferredQuality,
        preferredTrack: _config.preferredTrack,
      );
      _selectedLinkId = preferred?.id ?? '';
    }

    final subs = currentAvailableSubtitles;
    _selectedSubtitleUrl = subs.isNotEmpty ? subs.first.link : '';
    notifyListeners();
  }

  void closeDetails() {
    _detailsReqId++;
    _isLoadingDetails = false;
    _activeDetails = null;
    notifyListeners();
  }

  void selectSeason(int seasonIdx) {
    final d = _activeDetails;
    if (d == null || d.isMovie || d.seasons.isEmpty) return;
    _selectedSeasonIndex = seasonIdx.clamp(0, d.seasons.length - 1);
    final links = currentDetailsLinks;
    final preferred = pickPreferredLink(
      links,
      preferredQuality: _config.preferredQuality,
      preferredTrack: _config.preferredTrack,
    );
    _selectedLinkId = preferred?.id ?? '';
    final subs = currentAvailableSubtitles;
    if (!subs.any((s) => s.link == _selectedSubtitleUrl)) {
      _selectedSubtitleUrl = subs.isNotEmpty ? subs.first.link : '';
    }
    notifyListeners();
  }

  void selectLink(String linkId) {
    final d = _activeDetails;
    if (d == null) return;
    if (!d.isMovie) {
      for (var i = 0; i < d.seasons.length; i++) {
        if (d.seasons[i].links.any((l) => l.id == linkId)) {
          _selectedSeasonIndex = i;
          break;
        }
      }
    }
    _selectedLinkId = linkId;
    final subs = currentAvailableSubtitles;
    if (_selectedSubtitleUrl.isNotEmpty &&
        !subs.any((s) => s.link == _selectedSubtitleUrl)) {
      _selectedSubtitleUrl = subs.isNotEmpty ? subs.first.link : '';
    }
    notifyListeners();
  }

  void selectSubtitle(String subtitleUrl) {
    _selectedSubtitleUrl = subtitleUrl;
    notifyListeners();
  }

  Future<void> playWithDefaultPlayer({MediaLink? linkOverride}) async {
    switch (_config.defaultPlayer) {
      case 'vlc':
        if (_supportsVlcPlayer) {
          await launchInExternalPlayer(
            ExternalPlayerTarget.vlc,
            linkOverride: linkOverride,
          );
        } else {
          startBuiltinPlayback(linkOverride: linkOverride);
        }
      case 'mpv':
        if (_supportsDesktopExternalPlayers) {
          await launchInExternalPlayer(
            ExternalPlayerTarget.mpv,
            linkOverride: linkOverride,
          );
        } else {
          startBuiltinPlayback(linkOverride: linkOverride);
        }
      case 'custom':
        if (_supportsDesktopExternalPlayers &&
            _config.customPlayerPath.trim().isNotEmpty) {
          await launchInExternalPlayer(
            ExternalPlayerTarget.custom,
            linkOverride: linkOverride,
          );
        } else {
          startBuiltinPlayback(linkOverride: linkOverride);
        }
      default:
        startBuiltinPlayback(linkOverride: linkOverride);
    }
  }

  void startBuiltinPlayback({MediaLink? linkOverride}) {
    final d = _activeDetails;
    if (d == null) return;
    final link = linkOverride ?? currentSelectedLink;
    if (link == null) {
      _errorMessage = strings.tr(
        'No playable link available.',
        'لینک قابل پخشی یافت نشد.',
      );
      notifyListeners();
      return;
    }

    selectLink(link.id);
    _errorMessage = null;

    try {
      final streamUrl = resolvePlayUrl(
        link,
        d.cdn,
        mode: 'mpp',
        isLoggedIn: session?.loggedIn ?? false,
        isVip: session?.isVip ?? false,
      ).trim();

      if (!isValidHttpUrl(streamUrl)) {
        throw const DelfanApiException(
          'Resolved stream URL must be a valid HTTP or HTTPS URL.',
        );
      }

      final subs = currentAvailableSubtitles;
      SubtitleItem? chosenSub;
      if (_selectedSubtitleUrl.isNotEmpty) {
        for (final s in subs) {
          if (s.link == _selectedSubtitleUrl) {
            chosenSub = s;
            break;
          }
        }
      }
      final disableSubs = subs.isNotEmpty && _selectedSubtitleUrl.isEmpty;

      final savedEntry = _historyStore.getEntry(d.videoId);
      final resumePos =
          (savedEntry != null && savedEntry.linkId == link.id)
              ? savedEntry.positionSeconds
              : 0;
      final seasonTitle =
          (!d.isMovie && d.seasons.isNotEmpty)
              ? d.seasons[_selectedSeasonIndex.clamp(0, d.seasons.length - 1)]
                  .sessionTitle
              : '';

      _activePlayback = ActivePlaybackSession(
        mediaId: d.videoId,
        title: d.title,
        posterUrl: d.thumbnailUrl,
        isMovie: d.isMovie,
        streamUrl: streamUrl,
        linkId: link.id,
        qualityLabel: link.name,
        seasonTitle: seasonTitle,
        subtitles: subs,
        initialSubtitle: chosenSub,
        disableSubtitlesInitially: disableSubs,
        initialPositionSeconds: resumePos,
        recordHistory: true,
      );
      _historyStore.markLinkWatched(d.videoId, link.id);
      notifyListeners();
    } on Object catch (err) {
      _handleError(err);
      notifyListeners();
    }
  }

  void startTrailerPlayback() {
    final d = _activeDetails;
    if (d == null || d.trailerUrl.trim().isEmpty) return;
    final cleanTrailerUrl = d.trailerUrl.trim();
    if (!isValidHttpUrl(cleanTrailerUrl)) {
      _errorMessage = strings.tr(
        'Trailer URL must be a valid HTTP or HTTPS URL.',
        'نشانی تیزر معتبر نیست.',
      );
      notifyListeners();
      return;
    }
    _errorMessage = null;
    _activePlayback = ActivePlaybackSession(
      mediaId: d.videoId,
      title: '${d.title} (${strings.watchTrailer})',
      posterUrl: d.thumbnailUrl,
      isMovie: d.isMovie,
      streamUrl: cleanTrailerUrl,
      linkId: 'trailer_${d.videoId}',
      qualityLabel: strings.watchTrailer,
      recordHistory: false,
    );
    notifyListeners();
  }

  MediaLink? findNextEpisodeLink() {
    final d = _activeDetails;
    final pb = _activePlayback;
    if (d == null || pb == null || d.isMovie || !pb.recordHistory) {
      return null;
    }
    final links = currentDetailsLinks;
    for (var i = 0; i < links.length - 1; i++) {
      if (links[i].id == pb.linkId) {
        for (var j = i + 1; j < links.length; j++) {
          final candidate = links[j];
          if (!candidate.isOnlineDisabled) {
            return candidate;
          }
        }
        return null;
      }
    }
    return null;
  }

  String? playNextEpisode() {
    final next = findNextEpisodeLink();
    if (next == null) {
      return null;
    }
    final previousPlayback = _activePlayback;
    startBuiltinPlayback(linkOverride: next);
    if (_activePlayback == previousPlayback && _errorMessage != null) {
      return _errorMessage;
    }
    return null;
  }

  ({MediaLink link, String seasonTitle})? _findNextEpisodeFor(
    String mediaId,
    String linkId,
  ) {
    final d = _activeDetails;
    if (d == null || d.videoId != mediaId || d.isMovie) {
      return null;
    }
    for (final season in d.seasons) {
      final links = season.links;
      for (var i = 0; i < links.length - 1; i++) {
        if (links[i].id == linkId) {
          for (var j = i + 1; j < links.length; j++) {
            final candidate = links[j];
            if (!candidate.isOnlineDisabled) {
              return (link: candidate, seasonTitle: season.sessionTitle);
            }
          }
          return null;
        }
      }
    }
    return null;
  }

  void recordPlaybackProgress({
    ActivePlaybackSession? sessionOverride,
    required int positionSeconds,
    required int durationSeconds,
    bool markWatched = false,
    bool notify = true,
  }) {
    final pb = sessionOverride ?? _activePlayback;
    if (pb == null || !pb.recordHistory) {
      return;
    }
    final now = DateTime.now().toUtc();
    final entry = WatchProgressEntry(
      mediaId: pb.mediaId,
      title: pb.title,
      posterUrl: pb.posterUrl,
      isMovie: pb.isMovie,
      linkId: pb.linkId,
      qualityLabel: pb.qualityLabel,
      seasonTitle: pb.seasonTitle,
      positionSeconds: positionSeconds,
      durationSeconds: durationSeconds,
      updatedAt: now,
    );
    _historyStore.saveProgress(entry, markWatched: markWatched);

    if ((markWatched || entry.isCompleted) && !pb.isMovie) {
      final next = _findNextEpisodeFor(pb.mediaId, pb.linkId);
      if (next != null) {
        _historyStore.saveProgress(
          WatchProgressEntry(
            mediaId: pb.mediaId,
            title: pb.title,
            posterUrl: pb.posterUrl,
            isMovie: false,
            linkId: next.link.id,
            qualityLabel: next.link.name,
            seasonTitle: next.seasonTitle,
            positionSeconds: 0,
            durationSeconds: 0,
            updatedAt: now,
          ),
        );
      }
    }

    _continueWatching = _historyStore.loadContinueWatching();
    if (notify) {
      notifyListeners();
    }
  }

  void closePlayer() {
    _activePlayback = null;
    _continueWatching = _historyStore.loadContinueWatching();
    notifyListeners();
  }

  Future<void> launchInExternalPlayer(
    ExternalPlayerTarget target, {
    MediaLink? linkOverride,
  }) async {
    final supported = target == ExternalPlayerTarget.vlc
        ? _supportsVlcPlayer
        : _supportsDesktopExternalPlayers;
    if (!supported) {
      startBuiltinPlayback(linkOverride: linkOverride);
      return;
    }
    final d = _activeDetails;
    if (d == null) return;
    final link = linkOverride ?? currentSelectedLink;
    if (link == null) return;

    selectLink(link.id);
    _errorMessage = null;
    _statusMessage = null;
    notifyListeners();

    try {
      await _externalPlayer.launch(
        target: target,
        link: link,
        cdn: d.cdn,
        subtitleUrl: _selectedSubtitleUrl.isNotEmpty
            ? _selectedSubtitleUrl
            : null,
        mediaTitle: '${d.title} - ${link.name}',
        customExecutablePath: _config.customPlayerPath,
        isLoggedIn: session?.loggedIn ?? false,
        isVip: session?.isVip ?? false,
      );
      _historyStore.markLinkWatched(d.videoId, link.id);
      _statusMessage = strings.externalPlayerResumeNotice;
    } on Object catch (err) {
      _handleError(err);
    }
    notifyListeners();
  }

  void removeContinueWatching(String mediaId) {
    _historyStore.removeEntry(mediaId);
    _continueWatching = _historyStore.loadContinueWatching();
    notifyListeners();
  }

  void clearWatchHistory() {
    _historyStore.clear();
    _continueWatching = const [];
    _statusMessage = strings.tr(
      'Watch history cleared.',
      'تاریخچه تماشا پاکسازی شد.',
    );
    notifyListeners();
  }

  Future<bool> login(String phone, String password) async {
    _errorMessage = null;
    _statusMessage = null;
    _isVpnBlocked = false;
    notifyListeners();
    try {
      await _api.login(phone, password);
      _sessionEpoch++;
      _favToggleSeq.clear();
      _config = _configStore.load();

      // Clear guest-cached lists so next visits fetch authenticated/VIP state.
      _languageReloadSeq++;
      _moviesReqId++;
      _seriesReqId++;
      _searchReqId++;
      _collectionReqId++;
      _detailsReqId++;
      _favoritesReqId++;
      _isLoadingMovies = false;
      _isLoadingSeries = false;
      _isLoadingSearch = false;
      _isLoadingCollection = false;
      _isLoadingDetails = false;
      _isLoadingFavorites = false;
      _pendingDetailsVideoId = null;
      _knownTitlesById.clear();
      _movies = const [];
      _moviePage = 1;
      _movieIsEnd = false;
      _series = const [];
      _seriesPage = 1;
      _seriesIsEnd = false;
      _searchResults = const [];
      _searchQuery = _searchQuery.copyWith(page: 1);
      _searchIsEnd = false;

      final vitrinData = await _api.getVitrin();
      _vitrin = vitrinData;
      _indexVitrin(vitrinData);
      if (vitrinData.genres.isNotEmpty || vitrinData.countries.isNotEmpty) {
        _filterOptions = FilterOptionsData(
          genres: vitrinData.genres,
          countries: vitrinData.countries,
        );
      }

      unawaited(_hydrateFavoritesQuietly());
      if (_activeDetails != null) {
        unawaited(openDetails(_activeDetails!.videoId));
      }

      _statusMessage = strings.tr(
        'Signed in successfully.',
        'ورود به حساب با موفقیت انجام شد.',
      );
      notifyListeners();
      return true;
    } on Object catch (err) {
      _handleError(err);
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    _sessionEpoch++;
    _languageReloadSeq++;
    _favToggleSeq.clear();
    _dismissedEpisodeAlertIds.clear();
    await _api.logout();
    _config = _configStore.load();

    _moviesReqId++;
    _seriesReqId++;
    _searchReqId++;
    _detailsReqId++;
    _favoritesReqId++;
    _collectionReqId++;
    _isLoadingMovies = false;
    _isLoadingSeries = false;
    _isLoadingSearch = false;
    _isLoadingFavorites = false;
    _isLoadingDetails = false;
    _isLoadingCollection = false;
    _pendingDetailsVideoId = null;
    _knownTitlesById.clear();

    _movies = const [];
    _moviePage = 1;
    _movieIsEnd = false;
    _series = const [];
    _seriesPage = 1;
    _seriesIsEnd = false;
    _searchResults = const [];
    _searchQuery = _searchQuery.copyWith(page: 1);
    _searchIsEnd = false;
    _remoteFavorites = const [];
    _remoteFavoriteIds.clear();
    _locallyUnlikedIds.clear();
    _favoritesPage = 1;
    _favoritesIsEnd = true;
    _syncLibraryFromStore();
    _activeCollection = null;
    _collectionItems = const [];
    _collectionPage = 1;
    _collectionIsEnd = false;
    _activeDetails = null;
    _activePlayback = null;

    await initialize();
  }

  Future<void> refreshAccount() async {
    _errorMessage = null;
    try {
      await _api.refreshAccount();
      _statusMessage = strings.tr(
        'Subscription status refreshed.',
        'وضعیت اشتراک بروزرسانی شد.',
      );
    } on Object catch (err) {
      _handleError(err);
    }
    notifyListeners();
  }

  Future<void> changeCatalogTitleLanguage(String lang) async {
    final seq = ++_languageReloadSeq;
    _errorMessage = null;
    try {
      await _api.setTitleLanguage(lang);
      if (seq != _languageReloadSeq || _isDisposed) return;
      _knownTitlesById.clear();
      _moviesReqId++;
      _seriesReqId++;
      _searchReqId++;
      _collectionReqId++;
      _detailsReqId++;
      _favoritesReqId++;
      _movies = const [];
      _moviePage = 1;
      _movieIsEnd = false;
      _isLoadingMovies = false;
      _series = const [];
      _seriesPage = 1;
      _seriesIsEnd = false;
      _isLoadingSeries = false;
      _searchResults = const [];
      _searchQuery = _searchQuery.copyWith(page: 1);
      _searchIsEnd = false;
      _isLoadingSearch = false;
      _pendingDetailsVideoId = null;
      final v = await _api.getVitrin();
      if (seq != _languageReloadSeq || _isDisposed) return;
      _vitrin = v;
      _indexVitrin(v);
      _statusMessage = strings.tr(
        'Catalog title language updated.',
        'زبان عناوین فیلم و سریال تغییر یافت.',
      );
    } on Object catch (err) {
      if (seq == _languageReloadSeq && !_isDisposed) {
        _handleError(err);
      }
    }
    if (seq == _languageReloadSeq && !_isDisposed) {
      notifyListeners();
    }
  }
}
