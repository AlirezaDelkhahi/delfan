import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/delfan_theme.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class CategoryListScreen extends StatelessWidget {
  const CategoryListScreen({super.key});

  String _titleFor(HomeCategoryKind kind, AppStrings strings) {
    switch (kind) {
      case HomeCategoryKind.featured:
        return strings.featuredSection;
      case HomeCategoryKind.updatedSeries:
        return strings.updatedSeriesSection;
      case HomeCategoryKind.newMovies:
        return strings.newMoviesSection;
      case HomeCategoryKind.newSeries:
        return strings.newSeriesSection;
      case HomeCategoryKind.nostalgia:
        return strings.nostalgySection;
      case HomeCategoryKind.collections:
        return strings.collectionsSection;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final category = controller.activeCategory;

    if (category == null) {
      return const SizedBox.shrink();
    }

    final isCollections = category == HomeCategoryKind.collections;
    final mediaItems = controller.categoryItems;
    final collections = controller.categoryCollections;
    final isEmpty = isCollections ? collections.isEmpty : mediaItems.isEmpty;
    final isLoading = controller.isLoadingCategory;
    final isEnd = controller.categoryIsEnd;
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
                key: const ValueKey('category_back_btn'),
                style: isCompact
                    ? OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 36),
                      )
                    : null,
                onPressed: controller.closeCategory,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: Text(strings.back),
              ),
              SizedBox(width: isCompact ? 12 : 16),
              Expanded(
                child: Text(
                  _titleFor(category, strings),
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
          child: isLoading && isEmpty
              ? const Center(child: CircularProgressIndicator())
              : isEmpty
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
                            if (!isEnd) ...[
                              const SizedBox(height: 14),
                              FilledButton.tonalIcon(
                                key: const ValueKey('category_load_more_btn'),
                                onPressed: isLoading
                                    ? null
                                    : controller.loadMoreCategory,
                                icon: isLoading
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
                  : NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (!isEnd &&
                            !isLoading &&
                            controller.errorMessage == null &&
                            notification.metrics.pixels >=
                                notification.metrics.maxScrollExtent - 320) {
                          controller.loadMoreCategory();
                        }
                        return false;
                      },
                      child: CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.symmetric(
                              horizontal: hPad,
                              vertical: 8,
                            ),
                            sliver: isCollections
                                ? SliverGrid(
                                    gridDelegate:
                                        SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent:
                                              isCompact ? 220 : 280,
                                          mainAxisSpacing: gridSpacing,
                                          crossAxisSpacing: gridSpacing,
                                          childAspectRatio: 1.55,
                                        ),
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) {
                                        final c = collections[index];
                                        return Material(
                                          color: DelfanColors.card,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            key: ValueKey(
                                              'category_collection_${c.id}',
                                            ),
                                            onTap: () =>
                                                controller.openCollection(c),
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                if (c.thumbnailUrl
                                                    .trim()
                                                    .isNotEmpty)
                                                  Image.network(
                                                    c.thumbnailUrl,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, _, _) =>
                                                        Container(
                                                          color: DelfanColors
                                                              .cardElevated,
                                                          child: const Icon(
                                                            Icons
                                                                .collections_bookmark_rounded,
                                                            size: 36,
                                                            color: DelfanColors
                                                                .textMuted,
                                                          ),
                                                        ),
                                                  )
                                                else
                                                  Container(
                                                    color: DelfanColors
                                                        .cardElevated,
                                                    child: const Icon(
                                                      Icons
                                                          .collections_bookmark_rounded,
                                                      size: 36,
                                                      color: DelfanColors
                                                          .textMuted,
                                                    ),
                                                  ),
                                                Container(
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      begin:
                                                          Alignment.topCenter,
                                                      end: Alignment
                                                          .bottomCenter,
                                                      colors: [
                                                        Colors.transparent,
                                                        Colors.black.withValues(
                                                          alpha: 0.85,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                                PositionedDirectional(
                                                  bottom: 12,
                                                  start: 12,
                                                  end: 12,
                                                  child: Text(
                                                    c.title,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: DelfanColors
                                                          .textPrimary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                      childCount: collections.length,
                                    ),
                                  )
                                : SliverGrid(
                                    gridDelegate:
                                        SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent:
                                              isCompact ? 160 : 195,
                                          mainAxisSpacing: gridSpacing,
                                          crossAxisSpacing: gridSpacing,
                                          childAspectRatio: 0.66,
                                        ),
                                    delegate: SliverChildBuilderDelegate(
                                      (context, index) {
                                        final item = mediaItems[index];
                                        return MediaPosterCard(
                                          item: item,
                                          isFavorite: controller.isFavorite(
                                            item.videoId,
                                          ),
                                          isSaved: controller.isSaved(
                                            item.videoId,
                                          ),
                                          isWatched: controller.isMediaWatched(
                                            item.videoId,
                                          ),
                                          watchedLabel: strings.watchedTag,
                                          onTap: () => controller.openDetails(
                                            item.videoId,
                                          ),
                                          onToggleFavorite: () =>
                                              controller.toggleFavoriteFor(
                                                item,
                                              ),
                                          onToggleSaved: () =>
                                              controller.toggleSavedFor(item),
                                        );
                                      },
                                      childCount: mediaItems.length,
                                    ),
                                  ),
                          ),
                          if (!isEnd)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: FilledButton.tonalIcon(
                                    key: const ValueKey(
                                      'category_load_more_btn',
                                    ),
                                    onPressed: isLoading
                                        ? null
                                        : controller.loadMoreCategory,
                                    icon: isLoading
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.expand_more_rounded,
                                          ),
                                    label: Text(strings.loadMore),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }
}
