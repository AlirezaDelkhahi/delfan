import 'models/account_info.dart';
import 'models/filter_options.dart';
import 'models/media_details.dart';
import 'models/media_item.dart';
import 'models/search_query.dart';
import 'models/vitrin_data.dart';

abstract interface class DelfanApiInterface {
  UserSession? get session;
  String get activeBaseUrl;
  String get androidId;
  bool get isUsingEnvOverride;

  Future<UserSession> bootstrap();
  Future<UserSession> login(String phone, String password);
  Future<void> logout();
  Future<UserSession> refreshAccount();
  Future<UserSession> setTitleLanguage(String lang);
  Future<VitrinData> getVitrin();
  Future<MediaPage> getMediaList({
    required bool isMovie,
    String origin = '2',
    String dub = '',
    int page = 1,
  });
  Future<FilterOptionsData> getFilterOptions();
  Future<MediaPage> search(SearchQuery query);
  Future<CollectionPage> getCollections({int page = 1});
  Future<MediaPage> getCollectionMovies(String collectionId, {int page = 1});
  Future<VideoDetails> getDetails(String videoId);
  Future<List<MediaItem>> getFavorites({int page = 1});
  Future<bool> toggleFavorite(String videoId, {required bool add});
  void close();
}
