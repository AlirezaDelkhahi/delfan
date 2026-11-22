import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/delfan_theme.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final items = controller.filteredFavorites;
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final hPad = isCompact ? 16.0 : 24.0;
    final gridSpacing = isCompact ? 12.0 : 16.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, isCompact ? 14 : 20, hPad, 12),
          child: isCompact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            strings.navFavorites,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () =>
                              controller.loadFavorites(reset: true),
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text(strings.navMovies),
                          selected: controller.favoritesMoviesTab,
                          onSelected: (_) =>
                              controller.setFavoritesMoviesTab(true),
                        ),
                        ChoiceChip(
                          label: Text(strings.navSeries),
                          selected: !controller.favoritesMoviesTab,
                          onSelected: (_) =>
                              controller.setFavoritesMoviesTab(false),
                        ),
                      ],
                    ),
                  ],
                )
              : Row(
                  children: [
                    Text(
                      strings.navFavorites,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 20),
                    ChoiceChip(
                      label: Text(strings.navMovies),
                      selected: controller.favoritesMoviesTab,
                      onSelected: (_) =>
                          controller.setFavoritesMoviesTab(true),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(strings.navSeries),
                      selected: !controller.favoritesMoviesTab,
                      onSelected: (_) =>
                          controller.setFavoritesMoviesTab(false),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => controller.loadFavorites(reset: true),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
        ),
        Expanded(
          child: controller.isLoadingFavorites && items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : CustomScrollView(
                  slivers: [
                    if (items.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            strings.noResults,
                            style: const TextStyle(
                              color: DelfanColors.textSecondary,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.symmetric(
                          horizontal: hPad,
                          vertical: 8,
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
                              return MediaPosterCard(
                                item: item,
                                isFavorite: true,
                                isWatched: controller.isMediaWatched(
                                  item.videoId,
                                ),
                                watchedLabel: strings.watchedTag,
                                onTap: () => controller.openDetails(
                                  item.videoId,
                                ),
                                onToggleFavorite: () =>
                                    controller.toggleFavoriteFor(item),
                              );
                            },
                            childCount: items.length,
                          ),
                        ),
                      ),
                    if (!controller.favoritesIsEnd)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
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
