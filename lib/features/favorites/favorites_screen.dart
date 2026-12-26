import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/models/media_item.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/theme/obsidian_glass.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final items = controller.filteredLibraryItems;
    final mode = controller.libraryMode;
    final mediaFilter = controller.libraryMediaFilter;
    final isLoggedIn = controller.session?.loggedIn == true;
    final showServerPaging = isLoggedIn && mode == LibraryMode.liked;
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final hPad = isCompact ? 16.0 : 24.0;
    final gridSpacing = isCompact ? 12.0 : 16.0;

    final modeChips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          key: const ValueKey('library_tab_watchlist'),
          label: Text('${strings.watchlistTab} (${controller.savedItems.length})'),
          selected: mode == LibraryMode.watchlist,
          onSelected: (_) => controller.setLibraryMode(LibraryMode.watchlist),
        ),
        ChoiceChip(
          key: const ValueKey('library_tab_liked'),
          label: Text('${strings.likedTab} (${controller.likedItems.length})'),
          selected: mode == LibraryMode.liked,
          onSelected: (_) => controller.setLibraryMode(LibraryMode.liked),
        ),
      ],
    );

    final typeChips = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          key: const ValueKey('library_filter_all'),
          label: Text(strings.allTypes),
          selected: mediaFilter == LibraryMediaFilter.all,
          onSelected: (_) =>
              controller.setLibraryMediaFilter(LibraryMediaFilter.all),
        ),
        ChoiceChip(
          key: const ValueKey('library_filter_movies'),
          label: Text(strings.navMovies),
          selected: mediaFilter == LibraryMediaFilter.movies,
          onSelected: (_) =>
              controller.setLibraryMediaFilter(LibraryMediaFilter.movies),
        ),
        ChoiceChip(
          key: const ValueKey('library_filter_series'),
          label: Text(strings.navSeries),
          selected: mediaFilter == LibraryMediaFilter.series,
          onSelected: (_) =>
              controller.setLibraryMediaFilter(LibraryMediaFilter.series),
        ),
      ],
    );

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
                    child: Text(
                      strings.navFavorites,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isCompact ? 20 : 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (items.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      key: const ValueKey('library_surprise_btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 10 : 14,
                          vertical: 8,
                        ),
                      ),
                      onPressed: controller.surpriseMeFromLibrary,
                      icon: const Icon(Icons.casino_outlined, size: 18),
                      label: Text(
                        strings.pickForMe,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  if (showServerPaging)
                    IconButton(
                      visualDensity: isCompact ? VisualDensity.compact : null,
                      onPressed: () => controller.loadFavorites(reset: true),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 16,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  modeChips,
                  typeChips,
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: showServerPaging &&
                  controller.isLoadingFavorites &&
                  items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : CustomScrollView(
                  slivers: [
                    if (items.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  mode == LibraryMode.watchlist
                                      ? Icons.bookmark_border_rounded
                                      : Icons.favorite_border_rounded,
                                  size: 40,
                                  color: DelfanColors.textMuted,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  strings.emptyLibraryHint,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: DelfanColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          8,
                          hPad,
                          (!showServerPaging || controller.favoritesIsEnd)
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
                              final item = items[index];
                              var progressLabel = '';
                              if (item.isMovie == false) {
                                final progress = controller.getSeriesProgress(
                                  item.videoId,
                                );
                                if (progress.watched > 0) {
                                  progressLabel = progress.total > 0
                                      ? '${progress.watched}/${progress.total}'
                                      : strings.watchedCountShort(
                                          progress.watched,
                                        );
                                }
                              }
                              final displayTitle = controller
                                  .resolveDisplayTitle(
                                    item.videoId,
                                    item.title,
                                  );
                              final displayItem = displayTitle == item.title
                                  ? item
                                  : MediaItem(
                                      videoId: item.videoId,
                                      title: displayTitle,
                                      year: item.year,
                                      imdb: item.imdb,
                                      thumbnailUrl: item.thumbnailUrl,
                                      isMovie: item.isMovie,
                                    );
                              return MediaPosterCard(
                                item: displayItem,
                                isFavorite: controller.isFavorite(item.videoId),
                                isSaved: controller.isSaved(item.videoId),
                                isWatched: controller.isMediaWatched(
                                  item.videoId,
                                ),
                                watchedLabel: strings.watchedTag,
                                progressLabel: progressLabel,
                                onTap: () => controller.openDetails(
                                  item.videoId,
                                ),
                                onToggleFavorite: () =>
                                    controller.toggleFavoriteFor(item),
                                onToggleSaved: () =>
                                    controller.toggleSavedFor(item),
                              );
                            },
                            childCount: items.length,
                          ),
                        ),
                      ),
                    if (showServerPaging && !controller.favoritesIsEnd)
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
                              key: const ValueKey('favorites_load_more_btn'),
                              onPressed: controller.isLoadingFavorites
                                  ? null
                                  : () => controller.loadFavorites(
                                      reset: false,
                                    ),
                              icon: controller.isLoadingFavorites
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.expand_more_rounded),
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
