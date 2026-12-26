import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/models/media_item.dart';
import '../../core/api/models/search_query.dart';
import '../../core/l10n/catalog_labels.dart';
import '../../core/storage/history_store_interface.dart';
import '../../core/theme/delfan_theme.dart';
import '../../core/theme/obsidian_glass.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final vitrin = controller.vitrin;

    if (controller.isBootstrapping && vitrin == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (vitrin == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: DelfanColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                controller.errorMessage ?? strings.noResults,
                textAlign: TextAlign.center,
                style: const TextStyle(color: DelfanColors.textSecondary),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: controller.initialize,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(strings.retry),
              ),
            ],
          ),
        ),
      );
    }

    final heroCandidates = <MediaItem>[
      ...vitrin.vige,
      ...vitrin.newMovies,
      ...vitrin.updatedSerie,
    ];
    final heroItem = heroCandidates.isNotEmpty ? heroCandidates.first : null;
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final sectionGap = isCompact ? 14.0 : 24.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        isCompact ? 10 : 14,
        isCompact ? 16 : 24,
        (isCompact ? 12 : 28) + floatingBottomNavPadding(context),
      ),
      children: [
        if (heroItem != null) ...[
          _HeroBanner(
            item: heroItem,
            homeMsg: vitrin.homeMsg,
            isCompact: isCompact,
            onViewDetails: () => controller.openDetails(heroItem.videoId),
            onSurpriseMe: controller.surpriseMeFromHome,
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.genres.isNotEmpty) ...[
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: vitrin.genres.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final g = vitrin.genres[index];
                final filterId =
                    g.id.trim().isNotEmpty ? g.id.trim() : g.name.trim();
                return ActionChip(
                  key: ValueKey('home_genre_chip_$filterId'),
                  label: Text(
                    localizeGenreName(g.name, isPersian: controller.isPersian),
                  ),
                  onPressed: () {
                    controller.updateSearchQuery(SearchQuery(genre: filterId));
                    controller.selectSection(AppSection.search);
                    controller.runSearch(reset: true);
                  },
                );
              },
            ),
          ),
          SizedBox(height: sectionGap),
        ],
        if (controller.watchlistUpdatedSeries.isNotEmpty) ...[
          _NewEpisodesShelf(
            key: const ValueKey('home_new_episodes_shelf'),
            title: strings.newEpisodesInLibrary,
            badgeLabel: strings.newEpisodeBadge,
            dismissTooltip: strings.dismissLabel,
            items: controller.watchlistUpdatedSeries,
            isCompact: isCompact,
            onOpenDetails: controller.openDetails,
            onDismiss: controller.dismissEpisodeAlert,
          ),
          SizedBox(height: sectionGap),
        ],
        if (controller.continueWatching.isNotEmpty) ...[
          _ContinueWatchingShelf(
            title: strings.continueWatching,
            entries: controller.continueWatching,
            isCompact: isCompact,
            onResume: (entry) => controller.openDetails(
              entry.mediaId,
              preferredLinkId: entry.linkId,
            ),
            onRemove: controller.removeContinueWatching,
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.vige.isNotEmpty) ...[
          _MediaCarouselSection(
            title: strings.featuredSection,
            items: vitrin.vige,
            isCompact: isCompact,
            seeAllKey: 'home_see_all_${HomeCategoryKind.featured.name}',
            onSeeAll: () =>
                controller.openHomeCategory(HomeCategoryKind.featured),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.updatedSerie.isNotEmpty) ...[
          _MediaCarouselSection(
            title: strings.updatedSeriesSection,
            items: vitrin.updatedSerie,
            isCompact: isCompact,
            seeAllKey: 'home_see_all_${HomeCategoryKind.updatedSeries.name}',
            onSeeAll: () =>
                controller.openHomeCategory(HomeCategoryKind.updatedSeries),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.newMovies.isNotEmpty) ...[
          _MediaCarouselSection(
            title: strings.newMoviesSection,
            items: vitrin.newMovies,
            isCompact: isCompact,
            seeAllKey: 'home_see_all_${HomeCategoryKind.newMovies.name}',
            onSeeAll: () =>
                controller.openHomeCategory(HomeCategoryKind.newMovies),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.newSeries.isNotEmpty) ...[
          _MediaCarouselSection(
            title: strings.newSeriesSection,
            items: vitrin.newSeries,
            isCompact: isCompact,
            seeAllKey: 'home_see_all_${HomeCategoryKind.newSeries.name}',
            onSeeAll: () =>
                controller.openHomeCategory(HomeCategoryKind.newSeries),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.nostalgy.isNotEmpty) ...[
          _MediaCarouselSection(
            title: strings.nostalgySection,
            items: vitrin.nostalgy,
            isCompact: isCompact,
            seeAllKey: 'home_see_all_${HomeCategoryKind.nostalgia.name}',
            onSeeAll: () =>
                controller.openHomeCategory(HomeCategoryKind.nostalgia),
          ),
          SizedBox(height: sectionGap),
        ],
        if (vitrin.collections.isNotEmpty) ...[
          _CollectionsSection(
            title: strings.collectionsSection,
            collections: vitrin.collections,
            isCompact: isCompact,
            onTapCollection: controller.openCollection,
            seeAllKey: 'home_see_all_${HomeCategoryKind.collections.name}',
            onSeeAll: () =>
                controller.openHomeCategory(HomeCategoryKind.collections),
          ),
          SizedBox(height: sectionGap),
        ],
      ],
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.item,
    required this.homeMsg,
    required this.isCompact,
    required this.onViewDetails,
    required this.onSurpriseMe,
  });

  final MediaItem item;
  final String homeMsg;
  final bool isCompact;
  final VoidCallback onViewDetails;
  final VoidCallback onSurpriseMe;

  @override
  Widget build(BuildContext context) {
    final strings = context.read<AppStateController>().strings;
    final posterWidth = isCompact ? 88.0 : 152.0;
    final posterHeight = isCompact ? 130.0 : 224.0;
    final radius = isCompact ? 20.0 : 24.0;

    return Container(
      constraints: BoxConstraints(minHeight: isCompact ? 168 : 300),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: DelfanColors.glassBorder),
        color: const Color(0xFF0C1019),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 28,
            offset: Offset(0, 14),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (item.thumbnailUrl.trim().isNotEmpty)
            Positioned.fill(
              child: RepaintBoundary(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Image.network(
                    item.thumbnailUrl,
                    fit: BoxFit.cover,
                    cacheWidth: 640,
                    color: const Color(0x85FFFFFF),
                    colorBlendMode: BlendMode.modulate,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.centerStart,
                  end: AlignmentDirectional.centerEnd,
                  colors: [
                    Color(0xEB07090E),
                    Color(0xA607090E),
                    Color(0x5507090E),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x3307090E),
                    Color(0x1007090E),
                    Color(0xD907090E),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(isCompact ? 14 : 28),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: DelfanColors.accentAmber.withValues(
                            alpha: 0.16,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: DelfanColors.accentAmber.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                        child: Text(
                          strings.featuredSection,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: DelfanColors.accentAmber,
                          ),
                        ),
                      ),
                      SizedBox(height: isCompact ? 6 : 14),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isCompact ? 20 : 34,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: DelfanColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: isCompact ? 4 : 8),
                      Text(
                        [
                          if (item.year.isNotEmpty) item.year,
                          if (item.imdb.isNotEmpty) 'IMDb ${item.imdb}',
                          if (homeMsg.isNotEmpty) homeMsg,
                        ].join('  •  '),
                        maxLines: isCompact ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isCompact ? 11.5 : 13.5,
                          color: DelfanColors.textSecondary,
                        ),
                      ),
                      SizedBox(height: isCompact ? 10 : 20),
                      Wrap(
                        spacing: isCompact ? 8 : 10,
                        runSpacing: isCompact ? 6 : 8,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: DelfanColors.canvas,
                              minimumSize: Size(0, isCompact ? 36 : 44),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: EdgeInsets.symmetric(
                                horizontal: isCompact ? 14 : 20,
                                vertical: isCompact ? 6 : 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: onViewDetails,
                            icon: const Icon(Icons.info_outline_rounded, size: 17),
                            label: Text(
                              strings.viewDetails,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('home_surprise_btn'),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: const Color(0x14FFFFFF),
                              foregroundColor: DelfanColors.textPrimary,
                              side: const BorderSide(
                                color: Color(0x2EFFFFFF),
                              ),
                              minimumSize: Size(0, isCompact ? 36 : 44),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: EdgeInsets.symmetric(
                                horizontal: isCompact ? 12 : 18,
                                vertical: isCompact ? 6 : 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: onSurpriseMe,
                            icon: const Icon(
                              Icons.casino_outlined,
                              size: 17,
                              color: DelfanColors.accentAmber,
                            ),
                            label: Text(strings.pickForMe),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (item.thumbnailUrl.trim().isNotEmpty) ...[
                  SizedBox(width: isCompact ? 12 : 28),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x30FFFFFF)),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x70000000),
                          blurRadius: 24,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.network(
                      item.thumbnailUrl,
                      width: posterWidth,
                      height: posterHeight,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: posterWidth,
                        height: posterHeight,
                        color: DelfanColors.card,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.movie_filter_rounded,
                          color: DelfanColors.textMuted,
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NewEpisodesShelf extends StatelessWidget {
  const _NewEpisodesShelf({
    super.key,
    required this.title,
    required this.badgeLabel,
    required this.dismissTooltip,
    required this.items,
    required this.isCompact,
    required this.onOpenDetails,
    required this.onDismiss,
  });

  final String title;
  final String badgeLabel;
  final String dismissTooltip;
  final List<MediaItem> items;
  final bool isCompact;
  final void Function(String videoId) onOpenDetails;
  final void Function(String videoId) onDismiss;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: DelfanColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 98,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final item = items[index];
              return Container(
                width: isCompact ? 220 : 250,
                decoration: BoxDecoration(
                  color: DelfanColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: DelfanColors.accentAmber.withValues(alpha: 0.45),
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onOpenDetails(item.videoId),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: DelfanColors.accentAmber.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.fiber_new_rounded,
                                        size: 14,
                                        color: DelfanColors.accentAmber,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          badgeLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: DelfanColors.accentAmber,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              key: ValueKey(
                                'dismiss_episode_alert_${item.videoId}',
                              ),
                              tooltip: dismissTooltip,
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              iconSize: 16,
                              onPressed: () => onDismiss(item.videoId),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: DelfanColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: DelfanColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContinueWatchingShelf extends StatelessWidget {
  const _ContinueWatchingShelf({
    required this.title,
    required this.entries,
    required this.isCompact,
    required this.onResume,
    required this.onRemove,
  });

  final String title;
  final List<WatchProgressEntry> entries;
  final bool isCompact;
  final void Function(WatchProgressEntry) onResume;
  final void Function(String mediaId) onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: DelfanColors.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final pct = (entry.progressFraction * 100).round();
              return Container(
                width: isCompact ? 228 : 264,
                decoration: BoxDecoration(
                  color: DelfanColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: DelfanColors.glassBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onResume(entry),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (entry.posterUrl.trim().isNotEmpty)
                        Opacity(
                          opacity: 0.24,
                          child: Image.network(
                            entry.posterUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x6607090E),
                              Color(0xDF07090E),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0x2EFFFFFF),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0x45FFFFFF),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    context
                                        .read<AppStateController>()
                                        .resolveDisplayTitle(
                                          entry.mediaId,
                                          entry.title,
                                        ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: ValueKey(
                                    'continue_watching_remove_${entry.mediaId}',
                                  ),
                                  tooltip: context
                                      .read<AppStateController>()
                                      .strings
                                      .removeContinueWatching,
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 24,
                                    minHeight: 24,
                                  ),
                                  iconSize: 16,
                                  onPressed: () => onRemove(entry.mediaId),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    color: DelfanColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              [
                                if (entry.seasonTitle.isNotEmpty)
                                  entry.seasonTitle,
                                if (entry.qualityLabel.isNotEmpty)
                                  entry.qualityLabel,
                                '$pct%',
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: DelfanColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            ObsidianProgressBar(value: entry.progressFraction),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.seeAllLabel,
    required this.seeAllKey,
    required this.onSeeAll,
  });

  final String title;
  final String seeAllLabel;
  final String seeAllKey;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: DelfanColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          key: ValueKey(seeAllKey),
          style: TextButton.styleFrom(
            foregroundColor: DelfanColors.textPrimary,
            backgroundColor: const Color(0x14FFFFFF),
            side: const BorderSide(color: DelfanColors.glassBorder),
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: onSeeAll,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                seeAllLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded, size: 15),
            ],
          ),
        ),
      ],
    );
  }
}

class _MediaCarouselSection extends StatelessWidget {
  const _MediaCarouselSection({
    required this.title,
    required this.items,
    required this.isCompact,
    required this.seeAllKey,
    required this.onSeeAll,
  });

  final String title;
  final List<MediaItem> items;
  final bool isCompact;
  final String seeAllKey;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: title,
          seeAllLabel: controller.strings.seeAll,
          seeAllKey: seeAllKey,
          onSeeAll: onSeeAll,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: isCompact ? 224 : 256,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final item = items[index];
              return MediaPosterCard(
                item: item,
                width: isCompact ? 136 : 168,
                isFavorite: controller.isFavorite(item.videoId),
                isSaved: controller.isSaved(item.videoId),
                isWatched: controller.isMediaWatched(item.videoId),
                watchedLabel: controller.strings.watchedTag,
                onTap: () => controller.openDetails(item.videoId),
                onToggleFavorite: () => controller.toggleFavoriteFor(item),
                onToggleSaved: () => controller.toggleSavedFor(item),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CollectionsSection extends StatelessWidget {
  const _CollectionsSection({
    required this.title,
    required this.collections,
    required this.isCompact,
    required this.onTapCollection,
    required this.seeAllKey,
    required this.onSeeAll,
  });

  final String title;
  final List<CollectionItem> collections;
  final bool isCompact;
  final void Function(CollectionItem) onTapCollection;
  final String seeAllKey;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final strings = context.read<AppStateController>().strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: title,
          seeAllLabel: strings.seeAll,
          seeAllKey: seeAllKey,
          onSeeAll: onSeeAll,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: isCompact ? 140 : 164,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: collections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final c = collections[index];
              return SizedBox(
                width: isCompact ? 200 : 240,
                child: Material(
                  color: DelfanColors.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: DelfanColors.glassBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('home_collection_${c.id}'),
                    onTap: () => onTapCollection(c),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (c.thumbnailUrl.trim().isNotEmpty)
                          Image.network(
                            c.thumbnailUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              color: DelfanColors.cardElevated,
                              child: const Icon(
                                Icons.collections_bookmark_rounded,
                                size: 36,
                                color: DelfanColors.textMuted,
                              ),
                            ),
                          )
                        else
                          Container(
                            color: DelfanColors.cardElevated,
                            child: const Icon(
                              Icons.collections_bookmark_rounded,
                              size: 36,
                              color: DelfanColors.textMuted,
                            ),
                          ),
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.85),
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
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: DelfanColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
