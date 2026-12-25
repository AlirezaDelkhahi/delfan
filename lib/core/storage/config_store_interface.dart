import '../api/protocol.dart';

class DelfanConfig {
  const DelfanConfig({
    required this.androidId,
    this.userName = '',
    this.token = '',
    this.baseUrl = defaultBaseUrl,
    this.uiLocale = 'fa',
    this.titleLanguage = 'auto',
    this.defaultPlayer = 'builtin',
    this.customPlayerPath = '',
    this.preferredQuality = 'auto',
    this.preferredTrack = 'auto',
    this.subtitleSize = 'medium',
    this.dismissedUpdateVersion = '',
    this.excludeAsianAndAnime = true,
  });

  final String androidId;
  final String userName;
  final String token;
  final String baseUrl;
  final String uiLocale;
  final String titleLanguage;
  final String defaultPlayer;
  final String customPlayerPath;
  final String preferredQuality;
  final String preferredTrack;
  final String subtitleSize;
  final String dismissedUpdateVersion;
  final bool excludeAsianAndAnime;

  /// Effective server-side `langueg` value (case-sensitive: `'EN'` vs `'Fa'`).
  String get effectiveApiTitleLanguage {
    if (titleLanguage == 'en') return 'EN';
    if (titleLanguage == 'fa') return 'Fa';
    return uiLocale == 'en' ? 'EN' : 'Fa';
  }

  DelfanConfig copyWith({
    String? androidId,
    String? userName,
    String? token,
    String? baseUrl,
    String? uiLocale,
    String? titleLanguage,
    String? defaultPlayer,
    String? customPlayerPath,
    String? preferredQuality,
    String? preferredTrack,
    String? subtitleSize,
    String? dismissedUpdateVersion,
    bool? excludeAsianAndAnime,
  }) {
    return DelfanConfig(
      androidId: androidId ?? this.androidId,
      userName: userName ?? this.userName,
      token: token ?? this.token,
      baseUrl: baseUrl ?? this.baseUrl,
      uiLocale: uiLocale ?? this.uiLocale,
      titleLanguage: titleLanguage ?? this.titleLanguage,
      defaultPlayer: defaultPlayer ?? this.defaultPlayer,
      customPlayerPath: customPlayerPath ?? this.customPlayerPath,
      preferredQuality: preferredQuality ?? this.preferredQuality,
      preferredTrack: preferredTrack ?? this.preferredTrack,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      dismissedUpdateVersion:
          dismissedUpdateVersion ?? this.dismissedUpdateVersion,
      excludeAsianAndAnime: excludeAsianAndAnime ?? this.excludeAsianAndAnime,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'android_id': androidId,
      'user_name': userName,
      'token': token,
      'base_url': baseUrl,
      'ui_locale': uiLocale,
      'title_language': titleLanguage,
      'default_player': defaultPlayer,
      'custom_player_path': customPlayerPath,
      'preferred_quality': preferredQuality,
      'preferred_track': preferredTrack,
      'subtitle_size': subtitleSize,
      'dismissed_update_version': dismissedUpdateVersion,
      'exclude_asian_and_anime': excludeAsianAndAnime,
    };
  }

  @override
  String toString() {
    final redacted = token.isNotEmpty ? '***' : '';
    return 'DelfanConfig(androidId: $androidId, userName: $userName, '
        'token: $redacted, baseUrl: $baseUrl, uiLocale: $uiLocale, '
        'titleLanguage: $titleLanguage, '
        'defaultPlayer: $defaultPlayer, customPlayerPath: $customPlayerPath, '
        'preferredQuality: $preferredQuality, preferredTrack: $preferredTrack, '
        'subtitleSize: $subtitleSize, '
        'dismissedUpdateVersion: $dismissedUpdateVersion, '
        'excludeAsianAndAnime: $excludeAsianAndAnime)';
  }
}

abstract interface class ConfigStoreInterface {
  DelfanConfig load();
  void save(DelfanConfig config);
}
