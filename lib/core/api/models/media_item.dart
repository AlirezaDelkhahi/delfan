import 'filter_options.dart';

class MediaItem {
  const MediaItem({
    required this.videoId,
    required this.title,
    this.year = '',
    this.imdb = '',
    this.thumbnailUrl = '',
    this.isMovie,
  });

  final String videoId;
  final String title;
  final String year;
  final String imdb;
  final String thumbnailUrl;
  final bool? isMovie;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'videos_id': videoId,
      'title': title,
      'year': year,
      'imdb': imdb,
      'thumbnail_url': thumbnailUrl,
      if (isMovie != null) 'is_movie': isMovie! ? '1' : '0',
    };
  }

  factory MediaItem.fromMap(Map<String, dynamic> map, {bool? defaultIsMovie}) {
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = map[k];
        if (v != null && v.toString().isNotEmpty) {
          return v.toString();
        }
      }
      return '';
    }

    bool? parsedIsMovie = defaultIsMovie;
    if (map.containsKey('is_movie') && map['is_movie'] != null) {
      final raw = map['is_movie'].toString().trim();
      if (raw == '1' || raw.toLowerCase() == 'movie' || raw == 'true') {
        parsedIsMovie = true;
      } else if (raw == '0' || raw.toLowerCase() == 'serie' || raw == 'false') {
        parsedIsMovie = false;
      }
    }

    return MediaItem(
      videoId: pick(const ['videos_id', 'video_id', 'id']),
      title: pick(const ['title', 'name']),
      year: pick(const ['year']),
      imdb: pick(const ['imdb', 'imdb_rating']),
      thumbnailUrl: pick(const ['thumbnail_url', 'img', 'image', 'poster']),
      isMovie: parsedIsMovie,
    );
  }
}

class CollectionItem {
  const CollectionItem({
    required this.id,
    required this.title,
    this.thumbnailUrl = '',
  });

  final String id;
  final String title;
  final String thumbnailUrl;

  factory CollectionItem.fromMap(Map<String, dynamic> map) {
    return CollectionItem(
      id: (map['id'] ?? map['videos_id'] ?? '').toString(),
      title: (map['title'] ?? map['name'] ?? '').toString(),
      thumbnailUrl: (map['thumbnail_url'] ?? map['pic_url'] ?? '').toString(),
    );
  }
}

class CastItem {
  const CastItem({
    required this.id,
    required this.name,
    this.picUrl = '',
    this.actionUser = '',
  });

  final String id;
  final String name;
  final String picUrl;
  final String actionUser;

  factory CastItem.fromMap(Map<String, dynamic> map) {
    return CastItem(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? map['title'] ?? '').toString(),
      picUrl: (map['pic_url'] ?? map['thumbnail_url'] ?? '').toString(),
      actionUser: (map['action_user'] ?? '').toString(),
    );
  }
}

class TopicItem {
  const TopicItem({
    required this.id,
    required this.title,
  });

  final String id;
  final String title;

  factory TopicItem.fromMap(Map<String, dynamic> map) {
    return TopicItem(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? map['name'] ?? '').toString(),
    );
  }
}

class CollectionPage {
  const CollectionPage({
    required this.items,
    required this.isEnd,
  });

  final List<CollectionItem> items;
  final bool isEnd;
}

class MediaPage {
  const MediaPage({
    required this.items,
    required this.isEnd,
    this.genres = const [],
    this.countries = const [],
  });

  final List<MediaItem> items;
  final bool isEnd;
  final List<GenreOption> genres;
  final List<CountryOption> countries;
}
