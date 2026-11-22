import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/delfan_theme.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final collection = controller.activeCollection;

    if (collection == null) {
      return const SizedBox.shrink();
    }

    final items = controller.collectionItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          child: Row(
            children: [
              OutlinedButton.icon(
                key: const ValueKey('collection_back_btn'),
                onPressed: controller.closeCollection,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(strings.back),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  collection.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: controller.isLoadingCollection && items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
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
                                  isFavorite: controller.isFavorite(
                                    item.videoId,
                                  ),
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
                        if (!controller.collectionIsEnd)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: FilledButton.tonalIcon(
                                  onPressed: controller.isLoadingCollection
                                      ? null
                                      : controller.loadMoreCollection,
                                  icon: controller.isLoadingCollection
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
