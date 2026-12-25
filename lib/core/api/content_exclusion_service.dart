import 'dart:math' show min;

import '../storage/content_exclusion_store.dart';
import 'content_exclusion.dart';
import 'delfan_api_interface.dart';
import 'models/media_details.dart';
import 'models/search_query.dart';

abstract interface class ContentExclusionServiceInterface {
  Set<String> get excludedIds;
  int get version;
  bool isExcluded(String videoId);
  Future<bool> warmUp({int depth = 1});
  Future<bool> expandForPage(
    int targetPage, {
    bool? isMovie,
    String sortBy = 'NewMovie',
  });
  bool recordDetails(VideoDetails details);
  void resetSessionCursors();
}

class NoopContentExclusionService implements ContentExclusionServiceInterface {
  const NoopContentExclusionService();

  @override
  Set<String> get excludedIds => const <String>{};

  @override
  int get version => 0;

  @override
  bool isExcluded(String videoId) => false;

  @override
  Future<bool> warmUp({int depth = 1}) async => false;

  @override
  Future<bool> expandForPage(
    int targetPage, {
    bool? isMovie,
    String sortBy = 'NewMovie',
  }) async => false;

  @override
  bool recordDetails(VideoDetails details) => false;

  @override
  void resetSessionCursors() {}
}

class _ExclusionQuerySpec {
  const _ExclusionQuerySpec({
    required this.key,
    required this.query,
  });

  final String key;
  final SearchQuery query;
}

class ApiContentExclusionService implements ContentExclusionServiceInterface {
  ApiContentExclusionService({
    required DelfanApiInterface api,
    required ContentExclusionStoreInterface store,
    Set<String> excludedCountryIds = defaultExcludedCountryIds,
    Set<String> excludedGenreIds = defaultExcludedGenreIds,
    this.maxSessionPages = 8,
  }) : _api = api,
       _store = store,
       _excludedCountryIds = Set<String>.from(excludedCountryIds),
       _excludedGenreIds = Set<String>.from(excludedGenreIds) {
    _excludedIds.addAll(_store.loadExcludedIds());
  }

  final DelfanApiInterface _api;
  final ContentExclusionStoreInterface _store;
  final Set<String> _excludedCountryIds;
  final Set<String> _excludedGenreIds;
  final int maxSessionPages;

  final Set<String> _excludedIds = <String>{};
  final Map<String, int> _loadedPagesByKey = <String, int>{};
  final Set<String> _endedQueryKeys = <String>{};
  final Map<String, Future<bool>> _inFlightPageFetches =
      <String, Future<bool>>{};

  int _version = 0;
  int _cursorEpoch = 0;
  Future<bool>? _warmUpFuture;

  @override
  Set<String> get excludedIds => Set<String>.unmodifiable(_excludedIds);

  @override
  int get version => _version;

  @override
  bool isExcluded(String videoId) {
    final cleanId = videoId.trim();
    return cleanId.isNotEmpty && _excludedIds.contains(cleanId);
  }

  List<_ExclusionQuerySpec> _buildWarmUpQueries() {
    final queries = <_ExclusionQuerySpec>[];
    for (final countryId in _excludedCountryIds) {
      queries.add(
        _ExclusionQuerySpec(
          key: 'c:$countryId|t:serie|s:LastUpdatedSerie',
          query: SearchQuery(
            country: countryId,
            mediaType: 'serie',
            sortBy: 'LastUpdatedSerie',
          ),
        ),
      );
      queries.add(
        _ExclusionQuerySpec(
          key: 'c:$countryId|t:|s:NewMovie',
          query: SearchQuery(
            country: countryId,
            sortBy: 'NewMovie',
          ),
        ),
      );
    }
    for (final genreId in _excludedGenreIds) {
      if (genreId == '883') {
        queries.add(
          _ExclusionQuerySpec(
            key: 'g:$genreId|t:serie|s:LastUpdatedSerie',
            query: SearchQuery(
              genre: genreId,
              mediaType: 'serie',
              sortBy: 'LastUpdatedSerie',
            ),
          ),
        );
      }
      queries.add(
        _ExclusionQuerySpec(
          key: 'g:$genreId|t:|s:NewMovie',
          query: SearchQuery(
            genre: genreId,
            sortBy: 'NewMovie',
          ),
        ),
      );
    }
    return queries;
  }

  List<_ExclusionQuerySpec> _buildExpandQueries({
    bool? isMovie,
    required String sortBy,
  }) {
    final String mediaType;
    final String effectiveSort;
    if (isMovie == true) {
      mediaType = 'movie';
      effectiveSort = 'NewMovie';
    } else if (isMovie == false && sortBy == 'LastUpdatedSerie') {
      mediaType = 'serie';
      effectiveSort = 'LastUpdatedSerie';
    } else if (isMovie == false) {
      mediaType = 'serie';
      effectiveSort = 'NewMovie';
    } else {
      mediaType = '';
      effectiveSort = 'NewMovie';
    }

    final queries = <_ExclusionQuerySpec>[];
    for (final countryId in _excludedCountryIds) {
      queries.add(
        _ExclusionQuerySpec(
          key: 'c:$countryId|t:$mediaType|s:$effectiveSort',
          query: SearchQuery(
            country: countryId,
            mediaType: mediaType,
            sortBy: effectiveSort,
          ),
        ),
      );
    }
    for (final genreId in _excludedGenreIds) {
      if (genreId == '38' && mediaType == 'serie' && effectiveSort == 'LastUpdatedSerie') {
        continue;
      }
      queries.add(
        _ExclusionQuerySpec(
          key: 'g:$genreId|t:$mediaType|s:$effectiveSort',
          query: SearchQuery(
            genre: genreId,
            mediaType: mediaType,
            sortBy: effectiveSort,
          ),
        ),
      );
    }
    return queries;
  }

  Future<bool> _fetchSinglePage(
    _ExclusionQuerySpec spec,
    int pageNo,
    int epoch,
  ) {
    final fetchKey = '${spec.key}|p:$pageNo';
    final existing = _inFlightPageFetches[fetchKey];
    if (existing != null) {
      return existing;
    }

    late final Future<bool> task;
    task = () async {
      try {
        final page = await _api.search(spec.query.copyWith(page: pageNo));
        var added = false;
        for (final item in page.items) {
          final cleanId = item.videoId.trim();
          if (cleanId.isNotEmpty && _excludedIds.add(cleanId)) {
            added = true;
          }
        }
        if (epoch == _cursorEpoch) {
          final prevLoaded = _loadedPagesByKey[spec.key] ?? 0;
          if (pageNo > prevLoaded) {
            _loadedPagesByKey[spec.key] = pageNo;
          }
          if (page.isEnd || page.items.isEmpty) {
            _endedQueryKeys.add(spec.key);
          }
        }
        return added;
      } on Object {
        // Quietly continue on individual query failure so browsing stays usable.
        return false;
      } finally {
        if (identical(_inFlightPageFetches[fetchKey], task)) {
          _inFlightPageFetches.remove(fetchKey);
        }
      }
    }();
    _inFlightPageFetches[fetchKey] = task;
    return task;
  }

  Future<bool> _fetchQueriesUpToDepth(
    List<_ExclusionQuerySpec> queries,
    int desiredDepth,
  ) async {
    final cappedDepth = min(desiredDepth, maxSessionPages);
    if (cappedDepth < 1) return false;
    final epoch = _cursorEpoch;
    var addedAny = false;

    for (final spec in queries) {
      if (epoch == _cursorEpoch && _endedQueryKeys.contains(spec.key)) {
        continue;
      }
      final alreadyLoaded =
          epoch == _cursorEpoch ? (_loadedPagesByKey[spec.key] ?? 0) : 0;
      for (var pageNo = alreadyLoaded + 1; pageNo <= cappedDepth; pageNo++) {
        if (epoch != _cursorEpoch) {
          break;
        }
        final pageAdded = await _fetchSinglePage(spec, pageNo, epoch);
        if (pageAdded) {
          addedAny = true;
        }
        if (epoch != _cursorEpoch ||
            _endedQueryKeys.contains(spec.key) ||
            (_loadedPagesByKey[spec.key] ?? 0) < pageNo) {
          break;
        }
      }
    }

    if (addedAny) {
      _version++;
      try {
        _store.saveExcludedIds(_excludedIds);
      } on Object {
        // Keep in-memory index active even if persistence fails.
      }
    }
    return addedAny;
  }

  @override
  Future<bool> warmUp({int depth = 1}) {
    final inFlight = _warmUpFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _fetchQueriesUpToDepth(_buildWarmUpQueries(), depth);
    _warmUpFuture = future;
    future.whenComplete(() {
      if (identical(_warmUpFuture, future)) {
        _warmUpFuture = null;
      }
    });
    return future;
  }

  @override
  Future<bool> expandForPage(
    int targetPage, {
    bool? isMovie,
    String sortBy = 'NewMovie',
  }) {
    final desiredDepth = min(targetPage + 1, maxSessionPages);
    return _fetchQueriesUpToDepth(
      _buildExpandQueries(isMovie: isMovie, sortBy: sortBy),
      desiredDepth,
    );
  }

  @override
  bool recordDetails(VideoDetails details) {
    final cleanId = details.videoId.trim();
    if (cleanId.isEmpty || !isExcludedDetails(details)) {
      return false;
    }
    if (!_excludedIds.add(cleanId)) {
      return false;
    }
    _version++;
    try {
      _store.saveExcludedIds(_excludedIds);
    } on Object {
      // Keep in-memory exclusion active even if disk write fails.
    }
    return true;
  }

  @override
  void resetSessionCursors() {
    _cursorEpoch++;
    _loadedPagesByKey.clear();
    _endedQueryKeys.clear();
    _inFlightPageFetches.clear();
    _warmUpFuture = null;
  }
}
