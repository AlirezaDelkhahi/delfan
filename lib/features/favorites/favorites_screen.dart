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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Row(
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
                onSelected: (_) => controller.setFavoritesMoviesTab(true),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(strings.navSeries),
                selected: !controller.favoritesMoviesTab,
                onSelected: (_) => controller.setFavoritesMoviesTab(false),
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        sliver: SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 195,
                                mainAxisSpacing: 16,
                                crossAxisSpacing: 16,
                                childAspectRatio: 0.66,
                              ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final item = items[index];
                              return MediaPosterCard(
                                item: item,
                                isFavorite: true,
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
