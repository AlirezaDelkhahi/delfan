import 'dart:async';
import 'dart:io' show Platform;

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
import '../../core/player/external_player_interface.dart';
import '../../core/storage/config_store_interface.dart';
import '../../core/storage/history_store_interface.dart';

enum AppSection {
  home,
  movies,
  series,
  search,
  favorites,
  settings,
}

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
    String? initialWarning,
    bool? supportsExternalPlayers,
    bool? supportsVlcPlayer,
    bool? supportsDesktopExternalPlayers,
  }) : _api = api,
       _configStore = configStore,
       _historyStore = historyStore,
       _externalPlayer = externalPlayer,
       _supportsVlcPlayer =
           supportsVlcPlayer ?? supportsExternalPlayers ?? (!Platform.isIOS),
       _supportsDesktopExternalPlayers = supportsDesktopExternalPlayers ??
           supportsExternalPlayers ??
           (!Platform.isAndroid && !Platform.isIOS) {
    _config = _configStore.load();
    _continueWatching = _historyStore.loadContinueWatching();
    if (initialWarning != null && initialWarning.isNotEmpty) {
      _errorMessage = initialWarning;
    }
  }

  final DelfanApiInterface _api;
  final ConfigStoreInterface _configStore;
  final HistoryStoreInterface _historyStore;
  final ExternalPlayerInterface _externalPlayer;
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

  // Favorites state
  List<MediaItem> _favorites = const [];
  bool _favoritesMoviesTab = true;
  int _favoritesPage = 1;
  bool _favoritesIsEnd = false;
  final Set<String> _favoriteIds = <String>{};

  // Watch history
  List<WatchProgressEntry> _continueWatching = const [];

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

  bool get favoritesMoviesTab => _favoritesMoviesTab;
  bool get favoritesIsEnd => _favoritesIsEnd;
  List<MediaItem> get filteredFavorites {
    return _favorites.where((item) {
      final isMovie = item.isMovie ?? true;
      return _favoritesMoviesTab ? isMovie : !isMovie;
    }).toList();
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
    _api.close();
    _externalPlayer.close();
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

  bool isFavorite(String videoId) {
    if (_activeDetails?.videoId == videoId) {
      return _activeDetails!.isFavorite;
    }
    return _favoriteIds.contains(videoId);
  }

  bool isLinkWatched(String mediaId, String linkId) {
    return _historyStore.isLinkWatched(mediaId, linkId);
  }

  bool isMediaWatched(String mediaId) {
    return _historyStore.watchedLinksFor(mediaId).isNotEmpty;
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
    try {
      final items = await _api.getFavorites(page: 1);
      if (reqId != _favoritesReqId) {
        return;
      }
      _favorites = items;
      _favoriteIds
        ..clear()
        ..addAll(items.map((e) => e.videoId));
      _favoritesPage = items.isEmpty ? 1 : 2;
      _favoritesIsEnd = items.isEmpty;
      notifyListeners();
    } on Object {
      // Quiet background hydration; user can still refresh explicitly.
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
    }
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

  void toggleUiLocale() {
    final nextLocale = isPersian ? 'en' : 'fa';
    _config = _config.copyWith(uiLocale: nextLocale);
    _configStore.save(_config);
    notifyListeners();
  }

  void setDefaultPlayer(String player, {String? customPath}) {
    _config = _config.copyWith(
      defaultPlayer: player,
      customPlayerPath: customPath ?? _config.customPlayerPath,
    );
    _configStore.save(_config);
    notifyListeners();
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

  void setFavoritesMoviesTab(bool isMovies) {
    _favoritesMoviesTab = isMovies;
    notifyListeners();
  }

  Future<void> loadFavorites({bool reset = true}) async {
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
        _favorites = items;
        _favoriteIds
          ..clear()
          ..addAll(items.map((e) => e.videoId));
      } else {
        final seen = _favorites.map((e) => e.videoId).toSet();
        final merged = <MediaItem>[..._favorites];
        for (final item in items) {
          if (seen.add(item.videoId)) {
            merged.add(item);
          }
        }
        _favorites = merged;
        _favoriteIds.addAll(items.map((e) => e.videoId));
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
    final currentlyFav = isFavorite(item.videoId);
    final nextFav = !currentlyFav;
    final prevFavorites = List<MediaItem>.from(_favorites);
    final prevFavoriteIds = Set<String>.from(_favoriteIds);

    // Optimistic update
    if (nextFav) {
      _favoriteIds.add(item.videoId);
      if (!_favorites.any((e) => e.videoId == item.videoId)) {
        _favorites = <MediaItem>[item, ..._favorites];
      }
    } else {
      _favoriteIds.remove(item.videoId);
      _favorites = _favorites.where((e) => e.videoId != item.videoId).toList();
    }
    if (_activeDetails?.videoId == item.videoId) {
      _activeDetails = _activeDetails!.copyWith(isFavorite: nextFav);
    }
    notifyListeners();

    try {
      final confirmed = await _api.toggleFavorite(item.videoId, add: nextFav);
      if (confirmed != nextFav) {
        if (confirmed) {
          _favoriteIds.add(item.videoId);
          if (!_favorites.any((e) => e.videoId == item.videoId)) {
            _favorites = <MediaItem>[item, ..._favorites];
          }
        } else {
          _favoriteIds.remove(item.videoId);
          _favorites =
              _favorites.where((e) => e.videoId != item.videoId).toList();
        }
        if (_activeDetails?.videoId == item.videoId) {
          _activeDetails = _activeDetails!.copyWith(isFavorite: confirmed);
        }
        notifyListeners();
      }
    } on Object catch (err) {
      // Full rollback on failure
      _favorites = prevFavorites;
      _favoriteIds
        ..clear()
        ..addAll(prevFavoriteIds);
      if (_activeDetails?.videoId == item.videoId) {
        _activeDetails = _activeDetails!.copyWith(isFavorite: currentlyFav);
      }
      _handleError(err);
      notifyListeners();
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
    _isLoadingDetails = true;
    _errorMessage = null;
    _activePlayback = null;
    notifyListeners();

    try {
      final details = await _api.getDetails(videoId);
      if (reqId != _detailsReqId) return;
      setActiveDetails(details, preferredLinkId: preferredLinkId);
    } on Object catch (err) {
      if (reqId == _detailsReqId) {
        _handleError(err);
      }
    } finally {
      if (reqId == _detailsReqId) {
        _isLoadingDetails = false;
        notifyListeners();
      }
    }
  }

  void setActiveDetails(
    VideoDetails details, {
    String? preferredLinkId,
  }) {
    _activeDetails = details;
    if (details.isFavorite) {
      _favoriteIds.add(details.videoId);
    } else {
      _favoriteIds.remove(details.videoId);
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
      final firstPlayable = links.cast<MediaLink?>().firstWhere(
        (l) => l != null && !l.isOnlineDisabled,
        orElse: () => links.isNotEmpty ? links.first : null,
      );
      _selectedLinkId = firstPlayable?.id ?? '';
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
    final firstPlayable = links.cast<MediaLink?>().firstWhere(
      (l) => l != null && !l.isOnlineDisabled,
      orElse: () => links.isNotEmpty ? links.first : null,
    );
    _selectedLinkId = firstPlayable?.id ?? '';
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

  void playNextEpisode() {
    final next = findNextEpisodeLink();
    if (next != null) {
      startBuiltinPlayback(linkOverride: next);
    }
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
      updatedAt: DateTime.now().toUtc(),
    );
    _historyStore.saveProgress(entry, markWatched: markWatched);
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
      _config = _configStore.load();

      // Clear guest-cached lists so next visits fetch authenticated/VIP state.
      _moviesReqId++;
      _seriesReqId++;
      _searchReqId++;
      _isLoadingMovies = false;
      _isLoadingSeries = false;
      _isLoadingSearch = false;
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

    _movies = const [];
    _moviePage = 1;
    _movieIsEnd = false;
    _series = const [];
    _seriesPage = 1;
    _seriesIsEnd = false;
    _searchResults = const [];
    _searchQuery = _searchQuery.copyWith(page: 1);
    _searchIsEnd = false;
    _favorites = const [];
    _favoriteIds.clear();
    _favoritesPage = 1;
    _favoritesIsEnd = false;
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
    _errorMessage = null;
    try {
      await _api.setTitleLanguage(lang);
      final v = await _api.getVitrin();
      _vitrin = v;
      _statusMessage = strings.tr(
        'Catalog title language updated.',
        'زبان عناوین فیلم و سریال تغییر یافت.',
      );
    } on Object catch (err) {
      _handleError(err);
    }
    notifyListeners();
  }
}
