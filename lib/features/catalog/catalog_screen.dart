import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/delfan_theme.dart';
import '../../core/theme/obsidian_glass.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({
    super.key,
    required this.isMovie,
  });

  final bool isMovie;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;

    final origin = isMovie ? controller.movieOrigin : controller.seriesOrigin;
    final dub = isMovie ? controller.movieDub : controller.seriesDub;
    final items = isMovie ? controller.movies : controller.series;
    final isEnd = isMovie ? controller.movieIsEnd : controller.seriesIsEnd;
    final isLoading =
        isMovie ? controller.isLoadingMovies : controller.isLoadingSeries;

    void onFilterChanged({String? newOrigin, String? newDub}) {
      if (isMovie) {
        controller.loadMovies(reset: true, origin: newOrigin, dub: newDub);
      } else {
        controller.loadSeries(reset: true, origin: newOrigin, dub: newDub);
      }
    }

    final origins = <(String, String)>[
      ('2', strings.originAll),
      ('1', strings.originForeign),
      ('0', strings.originIranian),
    ];

    final dubs = <(String, String)>[
      ('', strings.dubAll),
      ('T', strings.dubDubbed),
      ('F', strings.dubSubbed),
      ('B', strings.dubNoSub),
    ];

    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final hPad = isCompact ? 16.0 : 24.0;
    final gridSpacing = isCompact ? 12.0 : 16.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, isCompact ? 14 : 20, hPad, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isMovie ? strings.navMovies : strings.navSeries,
                style: TextStyle(
                  fontSize: isCompact ? 20 : 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${strings.originFilterLabel}:',
                        style: const TextStyle(
                          fontSize: 12,
                          color: DelfanColors.textSecondary,
                        ),
                      ),
                      for (final entry in origins)
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: origin == entry.$1,
                          onSelected: (_) {
                            if (origin != entry.$1) {
                              onFilterChanged(newOrigin: entry.$1);
                            }
                          },
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${strings.audioFilterLabel}:',
                        style: const TextStyle(
                          fontSize: 12,
                          color: DelfanColors.textSecondary,
                        ),
                      ),
                      for (final entry in dubs)
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: dub == entry.$1,
                          onSelected: (_) {
                            if (dub != entry.$1) {
                              onFilterChanged(newDub: entry.$1);
                            }
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty && isLoading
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
                            if (!isEnd) ...[
                              const SizedBox(height: 14),
                              FilledButton.tonalIcon(
                                key: ValueKey(
                                  isMovie
                                      ? 'movies_load_more_empty_btn'
                                      : 'series_load_more_empty_btn',
                                ),
                                onPressed: isLoading
                                    ? null
                                    : () {
                                        if (isMovie) {
                                          controller.loadMovies(reset: false);
                                        } else {
                                          controller.loadSeries(reset: false);
                                        }
                                      },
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
                          if (isMovie) {
                            controller.loadMovies(reset: false);
                          } else {
                            controller.loadSeries(reset: false);
                          }
                        }
                        return false;
                      },
                      child: CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              hPad,
                              8,
                              hPad,
                              isEnd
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
                          if (!isEnd)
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
                                    onPressed: isLoading
                                        ? null
                                        : () {
                                            if (isMovie) {
                                              controller.loadMovies(
                                                reset: false,
                                              );
                                            } else {
                                              controller.loadSeries(
                                                reset: false,
                                              );
                                            }
                                          },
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
