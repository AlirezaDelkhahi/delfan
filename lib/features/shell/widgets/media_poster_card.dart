import 'package:flutter/material.dart';

import '../../../core/api/models/media_item.dart';
import '../../../core/theme/delfan_theme.dart';

class MediaPosterCard extends StatelessWidget {
  const MediaPosterCard({
    super.key,
    required this.item,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    this.isSaved = false,
    this.onToggleSaved,
    this.isWatched = false,
    this.watchedLabel = '',
    this.progressLabel = '',
    this.width = 168,
  });

  final MediaItem item;
  final bool isFavorite;
  final bool isSaved;
  final VoidCallback? onToggleSaved;
  final bool isWatched;
  final String watchedLabel;
  final String progressLabel;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Container(
        decoration: BoxDecoration(
          color: DelfanColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: DelfanColors.glassBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x38000000),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Main clickable poster area (not nested inside favorite button)
                  InkWell(
                    key: ValueKey('card_open_${item.videoId}'),
                    onTap: onTap,
                    child: _PosterArtwork(
                      url: item.thumbnailUrl,
                      title: item.title,
                    ),
                  ),
                  if (item.imdb.isNotEmpty)
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xC707090E),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: DelfanColors.accentAmber.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 12,
                                color: DelfanColors.accentAmber,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                item.imdb,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: DelfanColors.accentAmber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  // Sibling non-nested favorite & library frosted micro-pills
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xA607090E),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0x28FFFFFF),
                            ),
                          ),
                          child: IconButton(
                            key: ValueKey('card_fav_${item.videoId}'),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: const EdgeInsets.all(5),
                            iconSize: 16,
                            onPressed: onToggleFavorite,
                            icon: Icon(
                              isFavorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: isFavorite
                                  ? DelfanColors.accentCrimson
                                  : Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        if (onToggleSaved != null) ...[
                          const SizedBox(height: 5),
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0xA607090E),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0x28FFFFFF),
                              ),
                            ),
                            child: IconButton(
                              key: ValueKey('card_save_${item.videoId}'),
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: const EdgeInsets.all(5),
                              iconSize: 16,
                              onPressed: onToggleSaved,
                              icon: Icon(
                                isSaved
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                                color: isSaved
                                    ? DelfanColors.accentAmber
                                    : Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (progressLabel.isNotEmpty || isWatched)
                    PositionedDirectional(
                      bottom: 7,
                      start: 7,
                      end: 7,
                      child: Align(
                        alignment: AlignmentDirectional.bottomStart,
                        child: IgnorePointer(
                          child: Container(
                            key: ValueKey(
                              progressLabel.isNotEmpty
                                  ? 'card_progress_${item.videoId}'
                                  : 'card_watched_${item.videoId}',
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: progressLabel.isNotEmpty
                                  ? const Color(0xCC07090E)
                                  : const Color(0xE610B981),
                              borderRadius: BorderRadius.circular(999),
                              border: progressLabel.isNotEmpty
                                  ? Border.all(
                                      color: DelfanColors.accentAmber
                                          .withValues(alpha: 0.6),
                                    )
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  progressLabel.isNotEmpty
                                      ? Icons.playlist_play_rounded
                                      : Icons.check_rounded,
                                  size: 13,
                                  color: progressLabel.isNotEmpty
                                      ? DelfanColors.accentAmber
                                      : const Color(0xFF042F1E),
                                ),
                                if ((progressLabel.isNotEmpty
                                        ? progressLabel
                                        : watchedLabel)
                                    .isNotEmpty) ...[
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      progressLabel.isNotEmpty
                                          ? progressLabel
                                          : watchedLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: progressLabel.isNotEmpty
                                            ? DelfanColors.accentAmber
                                            : const Color(0xFF042F1E),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: DelfanColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.year.isNotEmpty ? item.year : '—',
                      style: const TextStyle(
                        fontSize: 11,
                        color: DelfanColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PosterArtwork extends StatelessWidget {
  const _PosterArtwork({
    required this.url,
    required this.title,
  });

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (url.trim().isEmpty) {
      return _FallbackPoster(title: title);
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => _FallbackPoster(title: title),
    );
  }
}

class _FallbackPoster extends StatelessWidget {
  const _FallbackPoster({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF161E2E),
            Color(0xFF0A0D16),
          ],
        ),
      ),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.movie_filter_rounded,
            size: 32,
            color: DelfanColors.textMuted,
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: DelfanColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
