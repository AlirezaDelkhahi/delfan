import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/models/filter_options.dart';
import '../../core/l10n/catalog_labels.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/theme/obsidian_glass.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final AppStateController _controller;
  late final TextEditingController _queryCtrl;
  late final TextEditingController _yearFromCtrl;
  late final TextEditingController _yearToCtrl;
  late final TextEditingController _imdbCtrl;
  String _lastObservedControllerQuery = '';
  String _lastObservedYearFrom = '';
  String _lastObservedYearTo = '';
  String _lastObservedImdb = '';
  bool _showFilters = true;
  bool _didInitFilters = false;

  @override
  void initState() {
    super.initState();
    _controller = context.read<AppStateController>();
    final q = _controller.searchQuery;
    _lastObservedControllerQuery = q.query;
    _lastObservedYearFrom = q.yearFrom;
    _lastObservedYearTo = q.yearTo;
    _lastObservedImdb = q.imdb;
    _queryCtrl = TextEditingController(text: q.query);
    _yearFromCtrl = TextEditingController(text: q.yearFrom);
    _yearToCtrl = TextEditingController(text: q.yearTo);
    _imdbCtrl = TextEditingController(text: q.imdb);
    _controller.addListener(_onControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitFilters) {
      _didInitFilters = true;
      _showFilters = MediaQuery.sizeOf(context).width >= 760;
    }
  }

  void _syncCtrl(TextEditingController ctrl, String next) {
    if (ctrl.text != next) {
      ctrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  void _onControllerChanged() {
    final q = _controller.searchQuery;
    if (q.query != _lastObservedControllerQuery) {
      _lastObservedControllerQuery = q.query;
      _syncCtrl(_queryCtrl, q.query);
    }
    if (q.yearFrom != _lastObservedYearFrom) {
      _lastObservedYearFrom = q.yearFrom;
      _syncCtrl(_yearFromCtrl, q.yearFrom);
    }
    if (q.yearTo != _lastObservedYearTo) {
      _lastObservedYearTo = q.yearTo;
      _syncCtrl(_yearToCtrl, q.yearTo);
    }
    if (q.imdb != _lastObservedImdb) {
      _lastObservedImdb = q.imdb;
      _syncCtrl(_imdbCtrl, q.imdb);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _queryCtrl.dispose();
    _yearFromCtrl.dispose();
    _yearToCtrl.dispose();
    _imdbCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final q = controller.searchQuery;
    final options = controller.filterOptions;

    final uniqueGenres = <GenreOption>[];
    final seenGenreIds = <String>{};
    for (final g in options.genres) {
      final id = g.id.trim();
      if (id.isNotEmpty && seenGenreIds.add(id)) {
        uniqueGenres.add(g);
      }
    }

    final uniqueCountries = <CountryOption>[];
    final seenCountryIds = <String>{};
    for (final c in options.countries) {
      final id = c.id.trim();
      if (id.isNotEmpty && seenCountryIds.add(id)) {
        uniqueCountries.add(c);
      }
    }

    const dubValues = <String>{'', 'dub', 'sub', 'nosub'};
    const sortValues = <String>{
      '',
      'YearNew',
      'YearOld',
      'ImdbLager',
      'ImdbSmall',
      'NewMovie',
      'OldMovie',
    };
    const seriesStatusValues = <String>{
      '',
      'SerieInPlay',
      'SerieEnd',
      'SerieKansel',
    };

    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final hPad = isCompact ? 16.0 : 24.0;
    final gridSpacing = isCompact ? 12.0 : 16.0;

    void submitSearch() {
      final clean = _queryCtrl.text.trim();
      final yearFrom = _yearFromCtrl.text.trim();
      final yearTo = _yearToCtrl.text.trim();
      final imdb = _imdbCtrl.text.trim();
      _lastObservedControllerQuery = clean;
      _lastObservedYearFrom = yearFrom;
      _lastObservedYearTo = yearTo;
      _lastObservedImdb = imdb;
      controller.updateSearchQuery(
        q.copyWith(
          query: clean,
          yearFrom: yearFrom,
          yearTo: yearTo,
          imdb: imdb,
        ),
      );
      controller.runSearch(reset: true);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, isCompact ? 14 : 20, hPad, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('search_input_field'),
                      controller: _queryCtrl,
                      decoration: InputDecoration(
                        hintText: strings.searchPlaceholder,
                        prefixIcon: const Icon(Icons.search_rounded),
                      ),
                      onSubmitted: (val) {
                        final clean = val.trim();
                        _lastObservedControllerQuery = clean;
                        controller.updateSearchQuery(
                          q.copyWith(query: clean),
                        );
                        controller.runSearch(reset: true);
                      },
                    ),
                  ),
                  if (isCompact) ...[
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const ValueKey('search_submit_btn'),
                      tooltip: strings.applySearch,
                      onPressed: submitSearch,
                      icon: const Icon(Icons.search_rounded),
                    ),
                    const SizedBox(width: 6),
                    IconButton.outlined(
                      key: const ValueKey('search_filters_toggle_btn'),
                      tooltip: strings.advancedFilters,
                      onPressed: () =>
                          setState(() => _showFilters = !_showFilters),
                      icon: Icon(
                        _showFilters
                            ? Icons.filter_list_off_rounded
                            : Icons.tune_rounded,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      key: const ValueKey('search_submit_btn'),
                      onPressed: submitSearch,
                      icon: const Icon(Icons.search_rounded),
                      label: Text(strings.applySearch),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const ValueKey('search_filters_toggle_btn'),
                      onPressed: () =>
                          setState(() => _showFilters = !_showFilters),
                      icon: const Icon(Icons.tune_rounded),
                      label: Text(strings.advancedFilters),
                    ),
                  ],
                ],
              ),
              if (controller.recentSearches.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  key: const ValueKey('recent_searches_bar'),
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${strings.recentSearchesLabel}:',
                        style: const TextStyle(
                          fontSize: 12,
                          color: DelfanColors.textSecondary,
                        ),
                      ),
                      for (var i = 0; i < controller.recentSearches.length; i++)
                        InputChip(
                          key: ValueKey('recent_search_chip_$i'),
                          label: Text(controller.recentSearches[i]),
                          onPressed: () {
                            final term = controller.recentSearches[i];
                            _lastObservedControllerQuery = term;
                            _queryCtrl.value = TextEditingValue(
                              text: term,
                              selection: TextSelection.collapsed(
                                offset: term.length,
                              ),
                            );
                            controller.updateSearchQuery(
                              q.copyWith(query: term),
                            );
                            controller.runSearch(reset: true);
                          },
                          onDeleted: () => controller.removeRecentSearch(
                            controller.recentSearches[i],
                          ),
                        ),
                      TextButton(
                        key: const ValueKey('recent_searches_clear_btn'),
                        onPressed: controller.clearRecentSearches,
                        child: Text(strings.clearRecentSearches),
                      ),
                    ],
                  ),
                ),
              ],
              if (_showFilters) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: SingleChildScrollView(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: DelfanColors.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: DelfanColors.border),
                      ),
                      child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceChip(
                        label: Text(strings.originAll),
                        selected: q.mediaType.isEmpty,
                        onSelected: (_) => controller.updateSearchQuery(
                          q.copyWith(mediaType: ''),
                        ),
                      ),
                      ChoiceChip(
                        label: Text(strings.navMovies),
                        selected: q.mediaType == 'movie',
                        onSelected: (_) => controller.updateSearchQuery(
                          q.copyWith(mediaType: 'movie', stateSerie: ''),
                        ),
                      ),
                      ChoiceChip(
                        label: Text(strings.navSeries),
                        selected: q.mediaType == 'serie',
                        onSelected: (_) => controller.updateSearchQuery(
                          q.copyWith(mediaType: 'serie'),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isCompact ? 220 : double.infinity,
                        ),
                        child: DropdownButton<String>(
                          key: const ValueKey('search_dub_dropdown'),
                          isExpanded: isCompact,
                          value: dubValues.contains(q.dub) ? q.dub : '',
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(
                                strings.dubAll,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'dub',
                              child: Text(
                                strings.dubDubbed,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'sub',
                              child: Text(
                                strings.dubSubbed,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'nosub',
                              child: Text(
                                strings.dubNoSub,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          onChanged: (val) => controller.updateSearchQuery(
                            q.copyWith(dub: val ?? ''),
                          ),
                        ),
                      ),
                      if (uniqueGenres.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isCompact ? 220 : double.infinity,
                          ),
                          child: DropdownButton<String>(
                            key: const ValueKey('search_genre_dropdown'),
                            isExpanded: isCompact,
                            value:
                                seenGenreIds.contains(q.genre) ? q.genre : '',
                            hint: Text(
                              strings.genreLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: '',
                                child: Text(
                                  strings.genreLabel,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              for (final g in uniqueGenres)
                                DropdownMenuItem(
                                  value: g.id.trim(),
                                  child: Text(
                                    localizeGenreName(
                                      g.name,
                                      isPersian: controller.isPersian,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (val) => controller.updateSearchQuery(
                              q.copyWith(genre: val ?? ''),
                            ),
                          ),
                        ),
                      if (uniqueCountries.isNotEmpty)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isCompact ? 220 : double.infinity,
                          ),
                          child: DropdownButton<String>(
                            key: const ValueKey('search_country_dropdown'),
                            isExpanded: isCompact,
                            value: seenCountryIds.contains(q.country)
                                ? q.country
                                : '',
                            hint: Text(
                              strings.countryLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: '',
                                child: Text(
                                  strings.countryLabel,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              for (final c in uniqueCountries)
                                DropdownMenuItem(
                                  value: c.id.trim(),
                                  child: Text(
                                    localizeCountryName(
                                      c.name,
                                      isPersian: controller.isPersian,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (val) => controller.updateSearchQuery(
                              q.copyWith(country: val ?? ''),
                            ),
                          ),
                        ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isCompact ? 220 : double.infinity,
                        ),
                        child: DropdownButton<String>(
                          key: const ValueKey('search_sort_dropdown'),
                          isExpanded: isCompact,
                          value: sortValues.contains(q.sortBy) ? q.sortBy : '',
                          items: [
                            DropdownMenuItem(
                              value: '',
                              child: Text(
                                strings.defaultSort,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'YearNew',
                              child: Text(
                                strings.sortYearNew,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'YearOld',
                              child: Text(
                                strings.sortYearOld,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'ImdbLager',
                              child: Text(
                                strings.sortImdbHigh,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'ImdbSmall',
                              child: Text(
                                strings.sortImdbLow,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'NewMovie',
                              child: Text(
                                strings.sortNewest,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            DropdownMenuItem(
                              value: 'OldMovie',
                              child: Text(
                                strings.sortOldest,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                          onChanged: (val) => controller.updateSearchQuery(
                            q.copyWith(sortBy: val ?? ''),
                          ),
                        ),
                      ),
                      if (q.mediaType != 'movie')
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isCompact ? 220 : double.infinity,
                          ),
                          child: DropdownButton<String>(
                            key: const ValueKey(
                              'search_series_status_dropdown',
                            ),
                            isExpanded: isCompact,
                            value: seriesStatusValues.contains(q.stateSerie)
                                ? q.stateSerie
                                : '',
                            items: [
                              DropdownMenuItem(
                                value: '',
                                child: Text(
                                  strings.statusAll,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'SerieInPlay',
                                child: Text(
                                  strings.statusOngoing,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'SerieEnd',
                                child: Text(
                                  strings.statusEnded,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'SerieKansel',
                                child: Text(
                                  strings.statusCanceled,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            onChanged: (val) => controller.updateSearchQuery(
                              q.copyWith(stateSerie: val ?? ''),
                            ),
                          ),
                        ),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: _yearFromCtrl,
                          decoration: InputDecoration(
                            labelText: strings.yearFrom,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: _yearToCtrl,
                          decoration: InputDecoration(
                            labelText: strings.yearTo,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: _imdbCtrl,
                          decoration: InputDecoration(
                            labelText: strings.minImdb,
                          ),
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey('search_exact_chip'),
                        label: Text(strings.exactMatch),
                        selected: q.exact,
                        onSelected: (val) => controller.updateSearchQuery(
                          q.copyWith(exact: val),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          _yearFromCtrl.clear();
                          _yearToCtrl.clear();
                          _imdbCtrl.clear();
                          controller.resetSearchFilters();
                        },
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: Text(strings.resetFilters),
                      ),
                    ],
                  ),
                ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: controller.isLoadingSearch && controller.searchResults.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : controller.searchResults.isEmpty
                  ? Center(
                      child: Text(
                        strings.noResults,
                        style: const TextStyle(
                          color: DelfanColors.textSecondary,
                        ),
                      ),
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 6),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  key: const ValueKey('search_surprise_btn'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                  ),
                                  onPressed: controller.surpriseMeFromSearch,
                                  icon: const Icon(
                                    Icons.casino_outlined,
                                    size: 18,
                                  ),
                                  label: Text(strings.pickForMe),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            8,
                            hPad,
                            controller.searchIsEnd
                                ? 16 + floatingBottomNavPadding(context)
                                : 8,
                          ),
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: isCompact ? 160 : 195,
                                  mainAxisSpacing: gridSpacing,
                                  crossAxisSpacing: gridSpacing,
                                  childAspectRatio: 0.66,
                                ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final item = controller.searchResults[index];
                                return MediaPosterCard(
                                  item: item,
                                  isFavorite: controller.isFavorite(
                                    item.videoId,
                                  ),
                                  isSaved: controller.isSaved(item.videoId),
                                  isWatched: controller.isMediaWatched(
                                    item.videoId,
                                  ),
                                  watchedLabel: strings.watchedTag,
                                  onTap: () => controller.openDetails(
                                    item.videoId,
                                  ),
                                  onToggleFavorite: () =>
                                      controller.toggleFavoriteFor(item),
                                  onToggleSaved: () =>
                                      controller.toggleSavedFor(item),
                                );
                              },
                              childCount: controller.searchResults.length,
                            ),
                          ),
                        ),
                        if (!controller.searchIsEnd)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                0,
                                20,
                                0,
                                20 + floatingBottomNavPadding(context),
                              ),
                              child: Center(
                                child: FilledButton.tonalIcon(
                                  onPressed: controller.isLoadingSearch
                                      ? null
                                      : () => controller.runSearch(
                                          reset: false,
                                        ),
                                  icon: const Icon(Icons.expand_more_rounded),
                                  label: Text(strings.loadMore),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
        ),
      ],
    );
  }
}
