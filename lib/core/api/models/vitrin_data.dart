import 'filter_options.dart';
import 'media_item.dart';

class VitrinData {
  const VitrinData({
    this.updatedSerie = const [],
    this.newMovies = const [],
    this.newSeries = const [],
    this.nostalgy = const [],
    this.vige = const [],
    this.collections = const [],
    this.genres = const [],
    this.countries = const [],
    this.casts = const [],
    this.topics = const [],
    this.homeMsg = '',
    this.adsPicUrl = '',
    this.adsLinkUrl = '',
    this.adsText = '',
    this.newMediaYearFrom = '',
    this.newMediaYearTo = '',
  });

  final List<MediaItem> updatedSerie;
  final List<MediaItem> newMovies;
  final List<MediaItem> newSeries;
  final List<MediaItem> nostalgy;
  final List<MediaItem> vige;
  final List<CollectionItem> collections;
  final List<GenreOption> genres;
  final List<CountryOption> countries;
  final List<CastItem> casts;
  final List<TopicItem> topics;
  final String homeMsg;
  final String adsPicUrl;
  final String adsLinkUrl;
  final String adsText;
  final String newMediaYearFrom;
  final String newMediaYearTo;
}
