import '../api/protocol.dart';

class DelfanConfig {
  const DelfanConfig({
    required this.androidId,
    this.userName = '',
    this.token = '',
    this.baseUrl = defaultBaseUrl,
    this.uiLocale = 'fa',
    this.defaultPlayer = 'builtin',
    this.customPlayerPath = '',
  });

  final String androidId;
  final String userName;
  final String token;
  final String baseUrl;
  final String uiLocale;
  final String defaultPlayer;
  final String customPlayerPath;

  DelfanConfig copyWith({
    String? androidId,
    String? userName,
    String? token,
    String? baseUrl,
    String? uiLocale,
    String? defaultPlayer,
    String? customPlayerPath,
  }) {
    return DelfanConfig(
      androidId: androidId ?? this.androidId,
      userName: userName ?? this.userName,
      token: token ?? this.token,
      baseUrl: baseUrl ?? this.baseUrl,
      uiLocale: uiLocale ?? this.uiLocale,
      defaultPlayer: defaultPlayer ?? this.defaultPlayer,
      customPlayerPath: customPlayerPath ?? this.customPlayerPath,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'android_id': androidId,
      'user_name': userName,
      'token': token,
      'base_url': baseUrl,
      'ui_locale': uiLocale,
      'default_player': defaultPlayer,
      'custom_player_path': customPlayerPath,
    };
  }

  @override
  String toString() {
    final redacted = token.isNotEmpty ? '***' : '';
    return 'DelfanConfig(androidId: $androidId, userName: $userName, '
        'token: $redacted, baseUrl: $baseUrl, uiLocale: $uiLocale, '
        'defaultPlayer: $defaultPlayer, customPlayerPath: $customPlayerPath)';
  }
}

abstract interface class ConfigStoreInterface {
  DelfanConfig load();
  void save(DelfanConfig config);
}
