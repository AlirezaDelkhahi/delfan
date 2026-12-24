import '../text_cleaner.dart';
import 'media_item.dart';

class CdnRewriteParts {
  const CdnRewriteParts({
    this.htt = '',
    this.videoSizer = '',
    this.searchPlay = '',
    this.ply = '',
    this.haveHd = '',
  });

  final String htt;
  final String videoSizer;
  final String searchPlay;
  final String ply;
  final String haveHd;
}

class SubtitleItem {
  const SubtitleItem({
    required this.title,
    required this.link,
  });

  final String title;
  final String link;

  factory SubtitleItem.fromMap(Map<String, dynamic> map) {
    final link = (map['link'] ?? '').toString().trim();
    final title = (map['title'] ?? link).toString();
    return SubtitleItem(title: title.isEmpty ? link : title, link: link);
  }
}

class MediaLink {
  const MediaLink({
    required this.id,
    required this.name,
    required this.link,
    this.subtitle = '',
    this.videoSize = '',
    this.end = '',
    this.btnPlayOnline = '',
    this.btnPlayVlc = '',
    this.btnPlayMx = '',
  });

  final String id;
  final String name;
  final String link;
  final String subtitle;
  final String videoSize;
  final String end;
  final String btnPlayOnline;
  final String btnPlayVlc;
  final String btnPlayMx;

  bool get isOnlineDisabled => btnPlayOnline.startsWith('F');
  bool get isOnlineVip =>
      btnPlayOnline == 'TTT' || btnPlayOnline == 'TTF';

  factory MediaLink.fromMap(Map<String, dynamic> map) {
    return MediaLink(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      link: (map['link'] ?? '').toString(),
      subtitle: (map['subtitle'] ?? '').toString(),
      videoSize: (map['video_size'] ?? '').toString(),
      end: (map['end'] ?? '').toString(),
      btnPlayOnline: (map['BtnPlayOnline'] ?? '').toString(),
      btnPlayVlc: (map['BtnPlayVlc'] ?? '').toString(),
      btnPlayMx: (map['BtnPlayMx'] ?? '').toString(),
    );
  }
}

class Season {
  const Season({
    required this.sessionTitle,
    this.links = const [],
  });

  final String sessionTitle;
  final List<MediaLink> links;
}

class CommentItem {
  const CommentItem({
    required this.name,
    required this.comment,
    this.id = '',
    this.date = '',
    this.adminReply = '',
    this.isSpoiler = false,
  });

  final String id;
  final String name;
  final String comment;
  final String date;
  final String adminReply;
  final bool isSpoiler;

  factory CommentItem.fromMap(Map<String, dynamic> map) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = (map[k] ?? '').toString().trim();
        if (v.isNotEmpty) {
          return v;
        }
      }
      return '';
    }

    final rawSpoiler = (map['spoyl'] ?? '').toString().trim().toLowerCase();
    const falsySpoiler = <String>{'', '0', 'f', 'false', 'no', 'null'};
    return CommentItem(
      id: pick(const ['id']),
      name: pick(const ['name_user', 'name']),
      comment: cleanHtmlText(pick(const ['des', 'comment_des', 'comment'])),
      date: pick(const ['sal', 'date']),
      adminReply: cleanHtmlText(pick(const ['des_admin', 'admin_reply'])),
      isSpoiler: !falsySpoiler.contains(rawSpoiler),
    );
  }
}

class VideoDetails {
  const VideoDetails({
    required this.videoId,
    required this.title,
    required this.isMovie,
    required this.cdn,
    this.year = '',
    this.imdb = '',
    this.genre = '',
    this.country = '',
    this.description = '',
    this.thumbnailUrl = '',
    this.trailerUrl = '',
    this.stateSerie = '',
    this.isMultiSession = false,
    this.isFavorite = false,
    this.subtitles = const [],
    this.movieLinks = const [],
    this.seasons = const [],
    this.relatedMovies = const [],
    this.casts = const [],
    this.comments = const [],
  });

  final String videoId;
  final String title;
  final bool isMovie;
  final CdnRewriteParts cdn;
  final String year;
  final String imdb;
  final String genre;
  final String country;
  final String description;
  final String thumbnailUrl;
  final String trailerUrl;
  final String stateSerie;
  final bool isMultiSession;
  final bool isFavorite;
  final List<SubtitleItem> subtitles;
  final List<MediaLink> movieLinks;
  final List<Season> seasons;
  final List<MediaItem> relatedMovies;
  final List<CastItem> casts;
  final List<CommentItem> comments;

  VideoDetails copyWith({bool? isFavorite}) {
    return VideoDetails(
      videoId: videoId,
      title: title,
      isMovie: isMovie,
      cdn: cdn,
      year: year,
      imdb: imdb,
      genre: genre,
      country: country,
      description: description,
      thumbnailUrl: thumbnailUrl,
      trailerUrl: trailerUrl,
      stateSerie: stateSerie,
      isMultiSession: isMultiSession,
      isFavorite: isFavorite ?? this.isFavorite,
      subtitles: subtitles,
      movieLinks: movieLinks,
      seasons: seasons,
      relatedMovies: relatedMovies,
      casts: casts,
      comments: comments,
    );
  }
}
