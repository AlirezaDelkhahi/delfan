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
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final hPad = isCompact ? 16.0 : 24.0;
    final gridSpacing = isCompact ? 12.0 : 16.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, isCompact ? 14 : 20, hPad, 12),
          child: Row(
            children: [
              OutlinedButton.icon(
                key: const ValueKey('collection_back_btn'),
                style: isCompact
                    ? OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 36),
                      )
                    : null,
                onPressed: controller.closeCollection,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(strings.back),
              ),
              SizedBox(width: isCompact ? 12 : 16),
              Expanded(
                child: Text(
                  collection.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isCompact ? 18 : 22,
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
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              strings.noResults,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: DelfanColors.textSecondary,
                              ),
                            ),
                            if (!controller.collectionIsEnd) ...[
                              const SizedBox(height: 14),
                              FilledButton.tonalIcon(
                                key: const ValueKey(
                                  'collection_load_more_empty_btn',
                                ),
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
                            ],
                          ],
                        ),
                      ),
                    )
                  : CustomScrollView(
                      slivers: [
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
