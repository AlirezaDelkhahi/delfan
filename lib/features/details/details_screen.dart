import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/api/delfan_exceptions.dart';
import '../../core/api/models/media_details.dart';
import '../../core/api/models/media_item.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/catalog_labels.dart';
import '../../core/player/details_tags.dart';
import '../../core/player/download_handoff.dart';
import '../../core/player/external_player_interface.dart';
import '../../core/theme/delfan_theme.dart';
import '../shell/app_state_controller.dart';
import '../shell/widgets/media_poster_card.dart';

class DetailsScreen extends StatelessWidget {
  const DetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppStateController>();
    final strings = controller.strings;
    final details = controller.activeDetails;

    if (controller.isLoadingDetails && details == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (details == null) {
      return const SizedBox.shrink();
    }

    final links = controller.currentDetailsLinks;
    final selectedLink = controller.currentSelectedLink;
    final subtitles = controller.currentAvailableSubtitles;
    final clampedSeasonIdx = details.seasons.isEmpty
        ? 0
        : controller.selectedSeasonIndex.clamp(0, details.seasons.length - 1);
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    final pad = isCompact ? 16.0 : 24.0;

    final genres = splitTagValues(details.genre);
    final countries = splitTagValues(details.country);
    final progress = !details.isMovie
        ? controller.getSeriesProgress(
            details.videoId,
            detailsOverride: details,
          )
        : null;
    final nextUnwatched = !details.isMovie
        ? controller.findNextUnwatchedEpisode(details)
        : null;

    final badgesWrap = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (details.imdb.isNotEmpty)
          _BadgePill(
            key: const ValueKey('details_imdb_badge'),
            text: 'IMDb ${details.imdb}',
            color: DelfanColors.accentAmber,
            trailingIcon: Icons.open_in_new_rounded,
            tooltip: strings.openOnImdb,
            onTap: () async {
              final opened = await controller.openImdbFor(
                details.title,
                year: details.year,
              );
              if (!opened) {
                final url = buildImdbSearchUrl(
                  title: details.title,
                  year: details.year,
                );
                await Clipboard.setData(ClipboardData(text: url));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(strings.linkCopiedNotice)),
                );
              }
            },
          ),
        if (details.year.isNotEmpty)
          _BadgePill(
            text: details.year,
            color: DelfanColors.textSecondary,
          ),
        for (var i = 0; i < genres.length; i++)
          _BadgePill(
            key: ValueKey('details_genre_pill_$i'),
            text: localizeGenreName(genres[i], isPersian: controller.isPersian),
            color: DelfanColors.textSecondary,
            tooltip: strings.searchByTagTooltip(
              localizeGenreName(genres[i], isPersian: controller.isPersian),
            ),
            onTap: () => controller.searchByGenreLabel(genres[i]),
          ),
        for (var i = 0; i < countries.length; i++)
          _BadgePill(
            key: ValueKey('details_country_pill_$i'),
            text: localizeCountryName(
              countries[i],
              isPersian: controller.isPersian,
            ),
            color: DelfanColors.textSecondary,
            tooltip: strings.searchByTagTooltip(
              localizeCountryName(
                countries[i],
                isPersian: controller.isPersian,
              ),
            ),
            onTap: () => controller.searchByCountryLabel(countries[i]),
          ),
        if (details.stateSerie.isNotEmpty)
          _BadgePill(
            text: details.stateSerie,
            color: DelfanColors.success,
          ),
        if (progress != null && progress.total > 0)
          _BadgePill(
            key: const ValueKey('details_series_progress_badge'),
            text: strings.seriesProgressText(progress.watched, progress.total),
            color: DelfanColors.accentAmber,
          ),
        if (controller.isMediaWatched(details.videoId))
          _BadgePill(
            key: const ValueKey('details_watched_badge'),
            text: strings.watchedTag,
            color: DelfanColors.success,
          ),
      ],
    );

    final ctaButtons = _buildActionButtons(
      controller: controller,
      strings: strings,
      details: details,
      selectedLink: selectedLink,
      seriesProgress: progress,
      nextUnwatched: nextUnwatched,
    );

    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        if (controller.isLoadingDetails) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            OutlinedButton.icon(
              key: const ValueKey('details_back_btn'),
              onPressed: controller.closeDetails,
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: Text(strings.back),
            ),
            const Spacer(),
            if (details.isMovie) ...[
              IconButton.filledTonal(
                key: const ValueKey('details_toggle_watched_btn'),
                tooltip: controller.isMediaWatched(details.videoId)
                    ? strings.markUnwatched
                    : strings.markWatched,
                onPressed: () =>
                    controller.toggleMediaLinksWatched(details.videoId, links),
                icon: Icon(
                  controller.isMediaWatched(details.videoId)
                      ? Icons.check_circle_rounded
                      : Icons.check_circle_outline_rounded,
                  color: controller.isMediaWatched(details.videoId)
                      ? DelfanColors.success
                      : Colors.white,
                ),
              ),
              const SizedBox(width: 8),
            ],
            IconButton.filledTonal(
              key: const ValueKey('details_library_btn'),
              tooltip: controller.isSaved(details.videoId)
                  ? strings.inLibrary
                  : strings.addToLibrary,
              onPressed: () => controller.toggleSavedFor(
                MediaItem(
                  videoId: details.videoId,
                  title: details.title,
                  year: details.year,
                  imdb: details.imdb,
                  thumbnailUrl: details.thumbnailUrl,
                  isMovie: details.isMovie,
                ),
              ),
              icon: Icon(
                controller.isSaved(details.videoId)
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: controller.isSaved(details.videoId)
                    ? DelfanColors.accentAmber
                    : Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: const ValueKey('details_fav_btn'),
              tooltip: controller.isFavorite(details.videoId)
                  ? strings.likedTitle
                  : strings.likeTitle,
              onPressed: () => controller.toggleFavoriteFor(
                MediaItem(
                  videoId: details.videoId,
                  title: details.title,
                  year: details.year,
                  imdb: details.imdb,
                  thumbnailUrl: details.thumbnailUrl,
                  isMovie: details.isMovie,
                ),
              ),
              icon: Icon(
                controller.isFavorite(details.videoId)
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: controller.isFavorite(details.videoId)
                    ? DelfanColors.accentCrimson
                    : Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: DelfanColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: DelfanColors.glassBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x45000000),
                blurRadius: 24,
                offset: Offset(0, 12),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              if (details.thumbnailUrl.trim().isNotEmpty)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Image.network(
                        details.thumbnailUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 640,
                        color: const Color(0x5CFFFFFF),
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
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x9907090E),
                        Color(0xE007090E),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(pad),
                child: isCompact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _DetailsPoster(
                                url: details.thumbnailUrl,
                                title: details.title,
                                width: 104,
                                height: 154,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      details.title,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    badgesWrap,
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (details.description.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            _BiDiTextBlock(
                              key: const ValueKey('details_description_block'),
                              text: details.description,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.6,
                                color: DelfanColors.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          for (var i = 0; i < ctaButtons.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: ctaButtons[i],
                            ),
                          ],
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _DetailsPoster(
                            url: details.thumbnailUrl,
                            title: details.title,
                            width: 156,
                            height: 230,
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  details.title,
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                badgesWrap,
                                if (details.description.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  _BiDiTextBlock(
                                    key: const ValueKey(
                                      'details_description_block',
                                    ),
                                    text: details.description,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.6,
                                      color: DelfanColors.textSecondary,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 20),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: ctaButtons,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (!details.isMovie && details.seasons.isNotEmpty) ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                strings.seasonsLabel,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (links.isNotEmpty)
                Builder(
                  builder: (context) {
                    final seasonWatched = controller.isSeasonFullyWatched(
                      details.videoId,
                      links,
                    );
                    return TextButton.icon(
                      key: const ValueKey('season_toggle_watched_btn'),
                      onPressed: () => controller.setSeasonWatched(
                        details.videoId,
                        links,
                        watched: !seasonWatched,
                      ),
                      icon: Icon(
                        seasonWatched
                            ? Icons.remove_done_rounded
                            : Icons.done_all_rounded,
                        size: 18,
                      ),
                      label: Text(
                        seasonWatched
                            ? strings.markSeasonUnwatched
                            : strings.markSeasonWatched,
                      ),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < details.seasons.length; i++)
                ChoiceChip(
                  key: ValueKey('season_chip_$i'),
                  label: Text(
                    details.seasons[i].sessionTitle.isNotEmpty
                        ? details.seasons[i].sessionTitle
                        : '${strings.seasonsLabel} ${i + 1}',
                  ),
                  selected: i == clampedSeasonIdx,
                  onSelected: (_) => controller.selectSeason(i),
                ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              strings.qualitiesEpisodesLabel,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (subtitles.isNotEmpty)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isCompact ? double.infinity : 260,
                ),
                child: DropdownButton<String>(
                  key: const ValueKey('details_subtitle_dropdown'),
                  isExpanded: true,
                  value: subtitles.any(
                        (s) => s.link == controller.selectedSubtitleUrl,
                      )
                      ? controller.selectedSubtitleUrl
                      : '',
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        strings.noSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final sub in subtitles)
                      DropdownMenuItem(
                        value: sub.link,
                        child: Text(
                          sub.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (val) => controller.selectSubtitle(val ?? ''),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (links.isEmpty)
          Text(
            strings.noResults,
            style: const TextStyle(color: DelfanColors.textSecondary),
          )
        else
          Column(
            children: [
              for (final link in links)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _LinkRowTile(
                    link: link,
                    isCompact: isCompact,
                    isSelected: selectedLink?.id == link.id,
                    isWatched: controller.isLinkWatched(
                      details.videoId,
                      link.id,
                    ),
                    onSelect: () => controller.selectLink(link.id),
                    onPlay: () =>
                        controller.playWithDefaultPlayer(linkOverride: link),
                    onDownload: () => showDialog<void>(
                      context: context,
                      builder: (_) => _DownloadHandoffDialog(
                        controller: controller,
                        link: link,
                        title: details.isMovie || link.name.trim().isEmpty
                            ? details.title
                            : '${details.title} - ${link.name}',
                        strings: strings,
                      ),
                    ),
                    onToggleWatched: () => controller.toggleLinkWatched(
                      details.videoId,
                      link.id,
                    ),
                  ),
                ),
            ],
          ),
        if (details.casts.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            strings.castLabel,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 136,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: details.casts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final actor = details.casts[index];
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: ValueKey('details_cast_tap_$index'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: actor.name.trim().isEmpty
                        ? null
                        : () => controller.searchByActor(actor.name),
                    child: SizedBox(
                      width: 96,
                      child: Column(
                        children: [
                          ClipOval(
                            child: actor.picUrl.trim().isNotEmpty
                                ? Image.network(
                                    actor.picUrl,
                                    width: 68,
                                    height: 68,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        _CastAvatarFallback(name: actor.name),
                                  )
                                : _CastAvatarFallback(name: actor.name),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            actor.name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (actor.actionUser.isNotEmpty)
                            Text(
                              actor.actionUser,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: DelfanColors.textMuted,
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
        if (controller.visibleRelatedMovies.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            strings.relatedTitles,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: isCompact ? 224 : 250,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: controller.visibleRelatedMovies.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = controller.visibleRelatedMovies[index];
                return MediaPosterCard(
                  item: item,
                  width: isCompact ? 136 : 168,
                  isFavorite: controller.isFavorite(item.videoId),
                  isSaved: controller.isSaved(item.videoId),
                  isWatched: controller.isMediaWatched(item.videoId),
                  watchedLabel: strings.watchedTag,
                  onTap: () => controller.openDetails(item.videoId),
                  onToggleFavorite: () => controller.toggleFavoriteFor(item),
                  onToggleSaved: () => controller.toggleSavedFor(item),
                );
              },
            ),
          ),
        ],
        if (details.comments.isNotEmpty) ...[
          const SizedBox(height: 28),
          _CommentsSection(
            key: ValueKey('details_comments_${details.videoId}'),
            comments: details.comments,
            strings: strings,
          ),
        ],
      ],
    );
  }

  List<Widget> _buildActionButtons({
    required AppStateController controller,
    required AppStrings strings,
    required VideoDetails details,
    required MediaLink? selectedLink,
    required ({int watched, int total})? seriesProgress,
    required ({int seasonIndex, String seasonTitle, MediaLink link})?
        nextUnwatched,
  }) {
    final defaultPlayer = controller.config.defaultPlayer;
    final supportsVlc = controller.supportsVlcPlayer;
    final supportsDesktopExt = controller.supportsDesktopExternalPlayers;

    final String effectiveDefault;
    if (defaultPlayer == 'vlc' && supportsVlc) {
      effectiveDefault = 'vlc';
    } else if ((defaultPlayer == 'mpv' || defaultPlayer == 'custom') &&
        supportsDesktopExt) {
      effectiveDefault = defaultPlayer;
    } else {
      effectiveDefault = 'builtin';
    }

    return <Widget>[
      FilledButton.icon(
        key: const ValueKey('details_play_default_btn'),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: DelfanColors.canvas,
          disabledBackgroundColor: const Color(0x33FFFFFF),
          disabledForegroundColor: DelfanColors.textMuted,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
        ),
        onPressed: selectedLink == null
            ? null
            : () => controller.playWithDefaultPlayer(),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text(
          strings.playDefaultLabel(effectiveDefault),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      if (!details.isMovie &&
          seriesProgress != null &&
          seriesProgress.watched > 0 &&
          nextUnwatched != null)
        FilledButton.tonalIcon(
          key: const ValueKey('details_play_next_unwatched_btn'),
          onPressed: () => controller.playNextUnwatchedEpisode(),
          icon: const Icon(Icons.skip_next_rounded),
          label: Text(
            strings.playNextUnwatched(nextUnwatched.link.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (effectiveDefault != 'builtin')
        OutlinedButton.icon(
          key: const ValueKey('details_play_builtin_btn'),
          onPressed: selectedLink == null
              ? null
              : () => controller.startBuiltinPlayback(),
          icon: const Icon(Icons.smart_display_outlined, size: 18),
          label: Text(strings.playBuiltin),
        ),
      if (supportsVlc && effectiveDefault != 'vlc')
        OutlinedButton.icon(
          key: const ValueKey('details_play_vlc_btn'),
          onPressed: selectedLink == null
              ? null
              : () => controller.launchInExternalPlayer(
                  ExternalPlayerTarget.vlc,
                ),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text(strings.openInVlc),
        ),
      if (supportsDesktopExt) ...[
        if (effectiveDefault != 'mpv')
          OutlinedButton.icon(
            key: const ValueKey('details_play_mpv_btn'),
            onPressed: selectedLink == null
                ? null
                : () => controller.launchInExternalPlayer(
                    ExternalPlayerTarget.mpv,
                  ),
            icon: const Icon(Icons.terminal_rounded, size: 18),
            label: Text(strings.openInMpv),
          ),
        if (effectiveDefault != 'custom' &&
            controller.config.customPlayerPath.trim().isNotEmpty)
          OutlinedButton.icon(
            key: const ValueKey('details_play_custom_btn'),
            onPressed: selectedLink == null
                ? null
                : () => controller.launchInExternalPlayer(
                    ExternalPlayerTarget.custom,
                  ),
            icon: const Icon(Icons.smart_display_rounded, size: 18),
            label: Text(strings.openInCustom),
          ),
      ],
      if (details.trailerUrl.trim().isNotEmpty)
        TextButton.icon(
          key: const ValueKey('details_trailer_btn'),
          onPressed: controller.startTrailerPlayback,
          icon: const Icon(Icons.movie_creation_outlined),
          label: Text(strings.watchTrailer),
        ),
    ];
  }
}

class _DetailsPoster extends StatelessWidget {
  const _DetailsPoster({
    required this.url,
    required this.title,
    required this.width,
    required this.height,
  });

  final String url;
  final String title;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: DelfanColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DelfanColors.border),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.movie_filter_rounded,
            size: 36,
            color: DelfanColors.textMuted,
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 3,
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

    if (url.trim().isEmpty) {
      return fallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback(),
      ),
    );
  }
}

class _CastAvatarFallback extends StatelessWidget {
  const _CastAvatarFallback({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 68,
      height: 68,
      color: DelfanColors.cardElevated,
      alignment: Alignment.center,
      child: const Icon(
        Icons.person_rounded,
        size: 32,
        color: DelfanColors.textMuted,
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    super.key,
    required this.text,
    required this.color,
    this.onTap,
    this.trailingIcon,
    this.tooltip,
  });

  final String text;
  final Color color;
  final VoidCallback? onTap;
  final IconData? trailingIcon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: trailingIcon == null
          ? Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    text,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(trailingIcon, size: 13, color: color),
              ],
            ),
    );

    Widget result = onTap == null
        ? pill
        : Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap,
              child: pill,
            ),
          );

    if (tooltip != null && tooltip!.isNotEmpty) {
      result = Tooltip(message: tooltip!, child: result);
    }

    return result;
  }
}

class _LinkRowTile extends StatelessWidget {
  const _LinkRowTile({
    required this.link,
    required this.isCompact,
    required this.isSelected,
    required this.isWatched,
    required this.onSelect,
    required this.onPlay,
    required this.onDownload,
    required this.onToggleWatched,
  });

  final MediaLink link;
  final bool isCompact;
  final bool isSelected;
  final bool isWatched;
  final VoidCallback onSelect;
  final VoidCallback onPlay;
  final VoidCallback onDownload;
  final VoidCallback onToggleWatched;

  @override
  Widget build(BuildContext context) {
    final strings = context.read<AppStateController>().strings;
    final isDisabled = link.isOnlineDisabled;
    final isVip = link.isOnlineVip;

    final statusBadges = <Widget>[
      if (isWatched)
        _BadgePill(
          text: strings.watchedTag,
          color: DelfanColors.success,
        ),
      if (isVip)
        _BadgePill(
          text: strings.vipBadge,
          color: DelfanColors.accentAmber,
        ),
      if (isDisabled)
        _BadgePill(
          text: strings.disabledTag,
          color: DelfanColors.danger,
        ),
    ];

    final watchedBtn = IconButton(
      key: ValueKey('link_toggle_watched_${link.id}'),
      tooltip: isWatched ? strings.markUnwatched : strings.markWatched,
      visualDensity: isCompact ? VisualDensity.compact : null,
      constraints: isCompact
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      padding: isCompact ? const EdgeInsets.all(4) : null,
      onPressed: onToggleWatched,
      icon: Icon(
        isWatched
            ? Icons.check_circle_rounded
            : Icons.check_circle_outline_rounded,
        size: 20,
        color: isWatched ? DelfanColors.success : DelfanColors.textMuted,
      ),
    );

    final downloadBtn = IconButton(
      key: ValueKey('link_download_${link.id}'),
      tooltip: strings.downloadLinkAction,
      visualDensity: isCompact ? VisualDensity.compact : null,
      constraints: isCompact
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      padding: isCompact ? const EdgeInsets.all(4) : null,
      onPressed: isDisabled ? null : onDownload,
      icon: const Icon(Icons.download_rounded, size: 20),
      color: DelfanColors.textSecondary,
    );

    final playButton = IconButton(
      visualDensity: isCompact ? VisualDensity.compact : null,
      constraints: isCompact
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      padding: isCompact ? const EdgeInsets.all(4) : null,
      onPressed: isDisabled ? null : onPlay,
      icon: const Icon(Icons.play_circle_fill_rounded),
      color: DelfanColors.accentAmber,
    );

    Widget? subtitleWidget;
    if (isCompact) {
      if (link.videoSize.isNotEmpty || statusBadges.isNotEmpty) {
        subtitleWidget = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (link.videoSize.isNotEmpty)
              Text(
                link.videoSize,
                style: const TextStyle(
                  fontSize: 12,
                  color: DelfanColors.textSecondary,
                ),
              ),
            if (statusBadges.isNotEmpty) ...[
              if (link.videoSize.isNotEmpty) const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: statusBadges,
              ),
            ],
          ],
        );
      }
    } else if (link.videoSize.isNotEmpty) {
      subtitleWidget = Text(
        link.videoSize,
        style: const TextStyle(
          fontSize: 12,
          color: DelfanColors.textSecondary,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isSelected ? DelfanColors.cardElevated : DelfanColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSelected ? DelfanColors.accentAmber : DelfanColors.border,
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: ListTile(
        key: ValueKey('link_tile_${link.id}'),
        onTap: onSelect,
        title: Text(
          link.name.isNotEmpty ? link.name : link.id,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: isDisabled
                ? DelfanColors.textMuted
                : DelfanColors.textPrimary,
          ),
        ),
        subtitle: subtitleWidget,
        trailing: isCompact
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  watchedBtn,
                  downloadBtn,
                  playButton,
                ],
              )
            : Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ...statusBadges,
                  watchedBtn,
                  downloadBtn,
                  playButton,
                ],
              ),
      ),
    );
  }
}

class _BiDiTextBlock extends StatelessWidget {
  const _BiDiTextBlock({
    super.key,
    required this.text,
    required this.style,
  });

  final String text;
  final TextStyle style;

  static final RegExp _strongRtlRegex = RegExp(
    r'[\u0590-\u08FF\uFB1D-\uFDFD\uFE70-\uFEFC]',
  );
  static final RegExp _strongLtrRegex = RegExp(r'[A-Za-z\u00C0-\u024F]');

  TextDirection _detectLineDirection(String line, TextDirection fallback) {
    final rtlMatch = _strongRtlRegex.firstMatch(line);
    final ltrMatch = _strongLtrRegex.firstMatch(line);
    if (rtlMatch == null && ltrMatch == null) {
      return fallback;
    }
    if (rtlMatch == null) {
      return TextDirection.ltr;
    }
    if (ltrMatch == null) {
      return TextDirection.rtl;
    }
    return rtlMatch.start < ltrMatch.start
        ? TextDirection.rtl
        : TextDirection.ltr;
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Directionality.of(context);
    final rawLines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.trim())
        .toList();

    while (rawLines.isNotEmpty && rawLines.first.isEmpty) {
      rawLines.removeAt(0);
    }
    while (rawLines.isNotEmpty && rawLines.last.isEmpty) {
      rawLines.removeLast();
    }
    if (rawLines.isEmpty) {
      return const SizedBox.shrink();
    }

    final children = <Widget>[];
    var prevWasBlank = false;
    for (final line in rawLines) {
      if (line.isEmpty) {
        if (!prevWasBlank && children.isNotEmpty) {
          children.add(const SizedBox(height: 10));
          prevWasBlank = true;
        }
        continue;
      }
      if (children.isNotEmpty && !prevWasBlank) {
        children.add(const SizedBox(height: 4));
      }
      prevWasBlank = false;
      children.add(
        Text(
          line,
          textDirection: _detectLineDirection(line, fallback),
          textAlign: TextAlign.start,
          style: style,
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _CommentsSection extends StatefulWidget {
  const _CommentsSection({
    super.key,
    required this.comments,
    required this.strings,
  });

  final List<CommentItem> comments;
  final AppStrings strings;

  @override
  State<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<_CommentsSection> {
  static const int _pageSize = 10;
  int _visibleCount = _pageSize;
  final Set<int> _revealedSpoilers = <int>{};

  @override
  Widget build(BuildContext context) {
    final total = widget.comments.length;
    final visible = _visibleCount < total ? _visibleCount : total;

    return Column(
      key: const ValueKey('details_comments_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${widget.strings.commentsSection} ($total)',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < visible; i++) ...[
          _buildCommentCard(i, widget.comments[i]),
          const SizedBox(height: 10),
        ],
        if (visible < total)
          Center(
            child: OutlinedButton.icon(
              key: const ValueKey('comments_show_more_btn'),
              onPressed: () => setState(() => _visibleCount += _pageSize),
              icon: const Icon(Icons.expand_more_rounded),
              label: Text(widget.strings.showMoreComments),
            ),
          ),
      ],
    );
  }

  Widget _buildCommentCard(int index, CommentItem item) {
    final displayName = item.name.isNotEmpty ? item.name : 'User';
    final initial = displayName.characters.first.toUpperCase();
    final hideBody = item.isSpoiler && !_revealedSpoilers.contains(index);

    return Container(
      key: ValueKey('comment_card_$index'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: DelfanColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DelfanColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: DelfanColors.accentAmber.withValues(
                  alpha: 0.18,
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: DelfanColors.accentAmber,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (item.date.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  item.date,
                  style: const TextStyle(
                    fontSize: 11,
                    color: DelfanColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
          if (item.comment.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (hideBody)
              OutlinedButton.icon(
                key: ValueKey('comment_spoiler_reveal_$index'),
                onPressed: () => setState(() => _revealedSpoilers.add(index)),
                icon: const Icon(
                  Icons.visibility_off_rounded,
                  size: 16,
                  color: DelfanColors.accentAmber,
                ),
                label: Text(widget.strings.spoilerWarning),
              )
            else
              _BiDiTextBlock(
                text: item.comment,
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  color: DelfanColors.textSecondary,
                ),
              ),
          ],
          if (item.adminReply.isNotEmpty && !hideBody) ...[
            const SizedBox(height: 10),
            Container(
              key: ValueKey('comment_admin_reply_$index'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DelfanColors.accentAmber.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: DelfanColors.accentAmber.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.strings.adminReplyLabel,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: DelfanColors.accentAmber,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _BiDiTextBlock(
                    text: item.adminReply,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: DelfanColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DownloadHandoffDialog extends StatefulWidget {
  const _DownloadHandoffDialog({
    required this.controller,
    required this.link,
    required this.title,
    required this.strings,
  });

  final AppStateController controller;
  final MediaLink link;
  final String title;
  final AppStrings strings;

  @override
  State<_DownloadHandoffDialog> createState() => _DownloadHandoffDialogState();
}

class _DownloadHandoffDialogState extends State<_DownloadHandoffDialog> {
  bool _loading = true;
  ResolvedDownloadInfo? _info;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    try {
      final info = await widget.controller.resolveDirectDownloadLink(
        widget.link,
      );
      if (!mounted) return;
      setState(() {
        _info = info;
        _loading = false;
      });
    } on DelfanException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _copyToClipboard(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(widget.strings.linkCopiedNotice)),
    );
  }

  Future<void> _openOrCopy(String url) async {
    final opened = await widget.controller.openDownloadUrl(
      url,
      title: widget.title,
    );
    if (!mounted) return;
    if (!opened) {
      await _copyToClipboard(url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final info = _info;

    Widget content;
    if (_loading) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(strings.resolvingDownloadLink)),
        ],
      );
    } else if (_error != null) {
      content = SelectableText(
        _error!,
        style: const TextStyle(color: DelfanColors.danger),
      );
    } else if (info != null) {
      content = SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DelfanColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: DelfanColors.border),
              ),
              child: SelectableText(
                info.directUrl,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              strings.downloadDialogHint,
              style: const TextStyle(
                fontSize: 12.5,
                color: DelfanColors.textSecondary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('download_open_btn'),
                  onPressed: () => _openOrCopy(info.directUrl),
                  icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                  label: Text(strings.openInDownloader),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('download_copy_url_btn'),
                  onPressed: () => _copyToClipboard(info.directUrl),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(strings.copyDirectLink),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('download_copy_aria2_btn'),
                  onPressed: () => _copyToClipboard(info.aria2Command),
                  icon: const Icon(Icons.terminal_rounded, size: 18),
                  label: Text(strings.copyAria2Cmd),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('download_copy_curl_btn'),
                  onPressed: () => _copyToClipboard(info.curlCommand),
                  icon: const Icon(Icons.code_rounded, size: 18),
                  label: Text(strings.copyCurlCmd),
                ),
              ],
            ),
          ],
        ),
      );
    } else {
      content = const SizedBox.shrink();
    }

    return AlertDialog(
      title: Text(strings.downloadLinkAction),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: content,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.dismissLabel),
        ),
      ],
    );
  }
}
