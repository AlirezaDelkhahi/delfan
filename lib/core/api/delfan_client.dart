import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../storage/config_store_interface.dart';
import 'delfan_api_interface.dart';
import 'delfan_exceptions.dart';
import 'models/account_info.dart';
import 'models/filter_options.dart';
import 'models/media_details.dart';
import 'models/media_item.dart';
import 'models/search_query.dart';
import 'models/vitrin_data.dart';
import 'protocol.dart';
import 'text_cleaner.dart';

class DelfanClient implements DelfanApiInterface {
  DelfanClient({
    required ConfigStoreInterface configStore,
    http.Client? httpClient,
    String? envBaseUrl,
    this.timeout = const Duration(seconds: 15),
  }) : _configStore = configStore,
       _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null {
    _config = _configStore.load();
    final candidateEnv =
        (envBaseUrl ?? Platform.environment['DELFAN_BASE_URL'] ?? '').trim();
    if (isValidHttpUrl(candidateEnv)) {
      _envOverrideBaseUrl = candidateEnv.replaceAll(RegExp(r'/+$'), '');
      _activeBaseUrl = _envOverrideBaseUrl!;
    } else {
      _activeBaseUrl = _config.baseUrl;
    }
  }

  static final RegExp _embeddedUrlRegex = RegExp(r'''https?://[^\s\)\],'">]+''');

  final ConfigStoreInterface _configStore;
  final http.Client _http;
  final bool _ownsHttpClient;
  final Duration timeout;

  late DelfanConfig _config;
  String? _envOverrideBaseUrl;
  late String _activeBaseUrl;

  String _body = '';
  String _q1 = '';
  String _q2 = '';
  String _an = '';
  String _uS = '';
  String _sN = '';
  String _langueg = '';

  /// Resolves the case-sensitive `langueg` API parameter (`'EN'` or `'Fa'`).
  String _resolveRequestLangueg() {
    try {
      _config = _configStore.load();
    } on Object {
      // Keep cached config if store temporarily fails.
    }
    if (_config.titleLanguage == 'en') return 'EN';
    if (_config.titleLanguage == 'fa') return 'Fa';
    if (_config.uiLocale == 'en') return 'EN';
    final serverLang = _langueg.trim().toLowerCase();
    if (serverLang == 'en') return 'EN';
    return 'Fa';
  }
  UserSession? _session;

  Future<void> _serialQueue = Future<void>.value();

  @override
  UserSession? get session => _session;

  @override
  String get activeBaseUrl => _activeBaseUrl;

  @override
  String get androidId => _config.androidId;

  @override
  bool get isUsingEnvOverride => _envOverrideBaseUrl != null;

  @override
  void close() {
    if (_ownsHttpClient) {
      _http.close();
    }
  }

  Future<T> _enqueueRotating<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.whenComplete(() async {
      try {
        final result = await action();
        completer.complete(result);
      } on Object catch (err, st) {
        completer.completeError(err, st);
      }
    });
    return completer.future;
  }

  Object _decodeUtf8Json(http.Response response) {
    final String text;
    try {
      text = utf8.decode(response.bodyBytes, allowMalformed: true);
      final parsed = jsonDecode(text);
      if (parsed == null) {
        throw const DelfanApiException('Empty JSON response from server');
      }
      return parsed;
    } on FormatException catch (exc) {
      throw DelfanApiException('Failed to decode UTF-8 JSON response: $exc');
    }
  }

  String _safeUrlForError(Uri uri) {
    final action = uri.queryParameters['action'];
    final hostPort = uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
    final base = '${uri.scheme}://$hostPort${uri.path}';
    return action != null && action.isNotEmpty ? '$base?action=$action' : base;
  }

  String _sanitizeErrorDetail(Object exc) {
    final raw = exc.toString();
    return raw.replaceAllMapped(_embeddedUrlRegex, (match) {
      final token = match.group(0) ?? '';
      final parsed = Uri.tryParse(token);
      if (parsed != null &&
          (parsed.scheme == 'http' || parsed.scheme == 'https') &&
          parsed.host.isNotEmpty) {
        return _safeUrlForError(parsed);
      }
      return '[redacted-url]';
    });
  }

  Future<Object> _postRaw(String url, Map<String, String> data) async {
    const maxRedirects = 5;
    var currentUri = Uri.parse(url);
    var useGet = false;
    http.Response? response;

    final hasCredentials =
        (data['pass']?.isNotEmpty ?? false) ||
        (data['token']?.isNotEmpty ?? false);

    for (var hop = 0; hop <= maxRedirects; hop++) {
      try {
        final request = http.Request(useGet ? 'GET' : 'POST', currentUri)
          ..followRedirects = false;
        if (!useGet) {
          request.bodyFields = data;
        }
        final streamed = await _http.send(request).timeout(timeout);
        response = await http.Response.fromStream(streamed).timeout(timeout);
      } on Object catch (exc) {
        throw DelfanNetworkException(
          'Request failed for ${_safeUrlForError(currentUri)}: ${_sanitizeErrorDetail(exc)}',
        );
      }

      final status = response.statusCode;
      if (status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308) {
        final location = response.headers['location']?.trim() ?? '';
        if (location.isEmpty || hop == maxRedirects) {
          break;
        }
        final Uri nextUri;
        try {
          nextUri = currentUri.resolve(location);
        } on FormatException {
          throw DelfanNetworkException(
            'Invalid redirect location for ${_safeUrlForError(currentUri)}',
          );
        }
        if ((nextUri.scheme != 'http' && nextUri.scheme != 'https') ||
            nextUri.host.isEmpty) {
          break;
        }

        if (!useGet && (status == 307 || status == 308) && hasCredentials) {
          final crossHost =
              nextUri.host.toLowerCase() != currentUri.host.toLowerCase();
          final schemeDowngrade =
              currentUri.scheme == 'https' && nextUri.scheme == 'http';
          if (crossHost || schemeDowngrade) {
            throw DelfanNetworkException(
              'Refused unsafe HTTP $status credential redirect for ${_safeUrlForError(currentUri)}',
            );
          }
        }

        currentUri = nextUri;
        // Match Android HttpURLConnection and Python requests:
        // 301/302/303 convert POST to GET on the Location URL (which carries
        // the serialized query parameters on Delfan's /app-plus/re/* mirrors);
        // 307/308 preserve method.
        if (status == 301 || status == 302 || status == 303) {
          useGet = true;
        }
        continue;
      }
      break;
    }

    if (response == null ||
        response.statusCode < 200 ||
        response.statusCode >= 300) {
      final code = response?.statusCode ?? 0;
      throw DelfanNetworkException(
        'HTTP $code returned for ${_safeUrlForError(currentUri)}',
      );
    }
    return _decodeUtf8Json(response);
  }

  Future<Map<String, dynamic>> _postJsonObject(
    String url,
    Map<String, String> data,
  ) async {
    final parsed = await _postRaw(url, data);
    if (parsed is Map<String, dynamic>) {
      return parsed;
    }
    if (parsed is Map) {
      return Map<String, dynamic>.from(parsed);
    }
    throw const DelfanApiException('Expected JSON object response from server');
  }

  Future<List<dynamic>> _postJsonArray(
    String url,
    Map<String, String> data,
  ) async {
    final parsed = await _postRaw(url, data);
    if (parsed is List) {
      return List<dynamic>.from(parsed);
    }
    throw const DelfanApiException('Expected JSON array response from server');
  }

  Future<String> _fetchGithubFallbackUrl() async {
    final http.Response response;
    try {
      response = await _http
          .get(Uri.parse(githubFallbackUrl))
          .timeout(timeout);
    } on Object catch (exc) {
      throw DelfanNetworkException(
        'Failed to fetch fallback URL from GitHub: ${_sanitizeErrorDetail(exc)}',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DelfanNetworkException(
        'GitHub fallback returned HTTP ${response.statusCode}',
      );
    }
    final raw = utf8.decode(response.bodyBytes, allowMalformed: true);
    final cleaned = raw
        .replaceAll(' ', '')
        .replaceAll('\n', '')
        .replaceAll('\r', '');
    if (cleaned.length <= 6 || !isValidHttpUrl(cleaned)) {
      throw const DelfanNetworkException('Fallback URL from GitHub is invalid');
    }
    return cleaned;
  }

  Future<Map<String, dynamic>> _postWithFallback(
    String endpoint,
    String action,
    Map<String, String> data,
  ) async {
    if (_envOverrideBaseUrl != null) {
      final url = buildEndpointUrl(_envOverrideBaseUrl!, endpoint, action);
      return _postJsonObject(url, data);
    }

    final errors = <String>[];

    // 1. Try active base_url
    final primaryUrl = buildEndpointUrl(_activeBaseUrl, endpoint, action);
    try {
      return await _postJsonObject(primaryUrl, data);
    } on DelfanException catch (exc) {
      errors.add(exc.message);
    }

    // 2. Try defaultBaseUrl if different
    final cleanActive = _activeBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final cleanDefault = defaultBaseUrl.replaceAll(RegExp(r'/+$'), '');
    if (cleanActive != cleanDefault) {
      final defaultUrl = buildEndpointUrl(defaultBaseUrl, endpoint, action);
      try {
        final result = await _postJsonObject(defaultUrl, data);
        _activeBaseUrl = defaultBaseUrl;
        return result;
      } on DelfanException catch (exc) {
        errors.add(exc.message);
      }
    }

    // 3. Try GitHub fallback
    final fallbackBase = await _fetchGithubFallbackUrl();
    final fallbackUrl = buildEndpointUrl(fallbackBase, endpoint, action);
    final Map<String, dynamic> result;
    try {
      result = await _postJsonObject(fallbackUrl, data);
    } on DelfanException catch (exc) {
      errors.add(exc.message);
      throw DelfanNetworkException(
        'All endpoints failed for $endpoint/$action: ${errors.join('; ')}',
      );
    }

    _activeBaseUrl = fallbackBase;
    _config = _config.copyWith(baseUrl: fallbackBase);
    _configStore.save(_config);
    return result;
  }

  void _updateRotatingTokens(Map<String, dynamic> data) {
    final q1 = data['q1'];
    final q2 = data['q2'];
    if (q1 != null &&
        q2 != null &&
        q1.toString().trim().isNotEmpty &&
        q2.toString().trim().isNotEmpty) {
      try {
        _q1 = q1.toString().trim();
        _q2 = q2.toString().trim();
        _an = computeAnHash(_q1, _q2);
      } on FormatException catch (exc) {
        throw DelfanApiException('Invalid rotating token values q1/q2: $exc');
      }
    }
    if (data.containsKey('tx_size') && data['tx_size'] != null) {
      _sN = data['tx_size'].toString();
    }
  }

  bool _applyForseAndAllow(Map<String, dynamic> data) {
    var configDirty = false;
    final forse = (data['forse'] ?? '').toString();
    if (_envOverrideBaseUrl == null && (forse == 'TT' || forse == 'TF')) {
      final forcedUrl =
          ('${data['protocol'] ?? ''}${data['dtile'] ?? ''}${data['sim'] ?? ''}${data['chart'] ?? ''}')
              .trim();
      if (forcedUrl.length > 10 && isValidHttpUrl(forcedUrl)) {
        _activeBaseUrl = forcedUrl;
        if (forse == 'TT' && _config.baseUrl != forcedUrl) {
          _config = _config.copyWith(baseUrl: forcedUrl);
          configDirty = true;
        }
      }
    }

    if (data.containsKey('allow') && (data['allow'] ?? '').toString() != 'T') {
      if (configDirty) {
        _configStore.save(_config);
      }
      throw VpnBlockedException(allowValue: (data['allow'] ?? '').toString());
    }
    return configDirty;
  }

  UserSession _applyBootstrapEnvelope(
    Map<String, dynamic> data, {
    bool alreadyAppliedForseAndAllow = false,
    bool initialConfigDirty = false,
  }) {
    var configDirty = initialConfigDirty;
    if (!alreadyAppliedForseAndAllow) {
      configDirty = _applyForseAndAllow(data) || configDirty;
    }

    final infos = parseJsonList(data['infos']);
    if (infos.isEmpty || infos.first is! Map) {
      throw const DelfanApiException('Missing infos entry in bootstrap response');
    }
    final info = Map<String, dynamic>.from(infos.first as Map);

    final auth = (info['auth'] ?? '').toString();
    _body = buildBody(auth);
    _uS = (data['night_mode'] ?? '').toString();
    _sN = (data['tx_size'] ?? '').toString();
    _updateRotatingTokens(data);

    final UserSession sessionInfo;
    if ((info['login'] ?? '').toString() == 'T') {
      final userName = (info['user_name'] ?? '').toString();
      final token = (info['token'] ?? '').toString();
      final name = (info['name'] ?? '').toString();
      final steteAccount = (info['stete_account'] ?? '').toString();
      final tosal = (info['tosal'] ?? '').toString();
      final langueg = (info['langueg_title_movies'] ?? '').toString();
      final unselectedGenres = (info['unselected_genres'] ?? '').toString();
      final unselectedCountryes =
          (info['unselected_countryes'] ?? '').toString();

      _langueg = langueg;
      if (token.length > 10 && userName.length > 5) {
        if (_config.userName != userName || _config.token != token) {
          _config = _config.copyWith(userName: userName, token: token);
          configDirty = true;
        }
      }

      sessionInfo = UserSession(
        loggedIn: true,
        userName: userName.isNotEmpty ? userName : _config.userName,
        name: name,
        steteAccount: steteAccount,
        tosal: tosal,
        languegTitleMovies: langueg,
        unselectedGenres: unselectedGenres,
        unselectedCountryes: unselectedCountryes,
        msg: (info['msg'] ?? '').toString(),
        baseUrl: _activeBaseUrl,
        androidId: _config.androidId,
      );
    } else {
      _langueg = '';
      sessionInfo = UserSession(
        loggedIn: false,
        userName: _config.userName,
        msg: (info['msg'] ?? '').toString(),
        baseUrl: _activeBaseUrl,
        androidId: _config.androidId,
      );
    }

    if (configDirty) {
      _configStore.save(_config);
    }
    _session = sessionInfo;
    return sessionInfo;
  }

  Future<UserSession> _bootstrapInternal() async {
    _config = _configStore.load();
    final payload = <String, String>{
      'user_name': _config.userName,
      'token': _config.token,
      'android_id': _config.androidId,
      'app_verion': appVersion,
      'version_sp': versionSp,
      'is_tv': 'No',
      'apname': appName,
    };

    final data = await _postWithFallback('users', 'login', payload);
    return _applyBootstrapEnvelope(data);
  }

  Future<void> _ensureBootstrappedInternal() async {
    if (_body.isEmpty) {
      await _bootstrapInternal();
    }
  }

  Future<Map<String, dynamic>> _postRotatingEndpoint(
    String endpoint,
    String action,
    Map<String, String> Function() buildPayload, {
    int? pageNo,
    String defaultErrorMessage = 'Request failed',
  }) async {
    await _ensureBootstrappedInternal();

    Future<Map<String, dynamic>> sendOnce() async {
      final url = buildEndpointUrl(
        _activeBaseUrl,
        endpoint,
        action,
        pageNo: pageNo,
      );
      return _postJsonObject(url, buildPayload());
    }

    Map<String, dynamic>? initialData;
    try {
      initialData = await sendOnce();
    } on DelfanNetworkException {
      initialData = null;
    }

    if (initialData != null &&
        (initialData['state_all'] ?? '').toString() == 'T') {
      return initialData;
    }

    await _bootstrapInternal();
    final retryData = await sendOnce();
    if ((retryData['state_all'] ?? '').toString() != 'T') {
      throw DelfanApiException(
        (retryData['msg'] ?? defaultErrorMessage).toString(),
      );
    }
    return retryData;
  }

  @override
  Future<UserSession> bootstrap() {
    return _enqueueRotating(_bootstrapInternal);
  }

  @override
  Future<UserSession> login(String phone, String password) {
    return _enqueueRotating(() async {
      final cleanPhone = phone.trim();
      final isElevenAsciiDigits = RegExp(r'^[0-9]{11}$').hasMatch(cleanPhone);
      if (!isElevenAsciiDigits) {
        throw const DelfanAuthException(
          'Phone number must be exactly 11 digits.',
        );
      }
      if (password.isEmpty) {
        throw const DelfanAuthException('Password cannot be empty.');
      }

      final payload = <String, String>{
        'user_name': cleanPhone,
        'pass': password,
        'android_id': _config.androidId,
        'app_verion': appVersion,
        'apname': appName,
        'is_tv': 'No',
      };
      final data = await _postWithFallback('users', 'login', payload);
      var configDirty = _applyForseAndAllow(data);

      final infos = parseJsonList(data['infos']);
      if (infos.isEmpty || infos.first is! Map) {
        if (configDirty) {
          _configStore.save(_config);
        }
        throw const DelfanApiException('Missing infos entry in login response');
      }
      final info = Map<String, dynamic>.from(infos.first as Map);
      final loginStatus = (info['login'] ?? '').toString();
      if (loginStatus != 'T') {
        if (configDirty) {
          _configStore.save(_config);
        }
        final msg = (info['msg'] ?? '').toString().trim();
        throw DelfanAuthException(
          msg.isNotEmpty ? msg : 'Login failed (status=$loginStatus)',
        );
      }

      final userName = (info['user_name'] ?? '').toString().trim();
      final token = (info['token'] ?? '').toString().trim();
      if (token.isEmpty) {
        if (configDirty) {
          _configStore.save(_config);
        }
        throw const DelfanAuthException(
          'Login succeeded but server returned an empty token.',
        );
      }

      final resolvedUser = userName.isNotEmpty ? userName : cleanPhone;
      if (_config.userName != resolvedUser || _config.token != token) {
        _config = _config.copyWith(userName: resolvedUser, token: token);
        configDirty = true;
      }

      final hasAuth = info.containsKey('auth') &&
          (info['auth'] ?? '').toString().isNotEmpty;
      final hasQ1Q2 =
          (data['q1']?.toString().trim().isNotEmpty ?? false) &&
          (data['q2']?.toString().trim().isNotEmpty ?? false);

      if (hasAuth && hasQ1Q2) {
        return _applyBootstrapEnvelope(
          data,
          alreadyAppliedForseAndAllow: true,
          initialConfigDirty: configDirty,
        );
      }

      if (configDirty) {
        _configStore.save(_config);
      }
      return _bootstrapInternal();
    });
  }

  @override
  Future<void> logout() {
    return _enqueueRotating(() async {
      _config = _configStore.load().copyWith(userName: '', token: '');
      _configStore.save(_config);
      _body = '';
      _q1 = '';
      _q2 = '';
      _an = '';
      _uS = '';
      _sN = '';
      _langueg = '';
      _session = null;
    });
  }

  @override
  Future<UserSession> refreshAccount() {
    return _enqueueRotating(() async {
      await _ensureBootstrappedInternal();
      final url = buildEndpointUrl(_activeBaseUrl, 'users', 'refresh_acc');
      final data = await _postJsonObject(url, <String, String>{
        'user_name': _config.userName,
        'token': _config.token,
      });
      final infos = parseJsonList(data['infos']);
      if (infos.isNotEmpty && infos.first is Map) {
        final info = Map<String, dynamic>.from(infos.first as Map);
        if ((info['login'] ?? '').toString() == 'T' && _session != null) {
          _session = _session!.copyWith(
            loggedIn: true,
            name: (info['name'] ?? _session!.name).toString(),
            steteAccount:
                (info['stete_account'] ?? _session!.steteAccount).toString(),
            tosal: (info['tosal'] ?? _session!.tosal).toString(),
            msg: (info['msg'] ?? _session!.msg).toString(),
          );
          return _session!;
        }
      }
      return _bootstrapInternal();
    });
  }

  @override
  Future<UserSession> setTitleLanguage(String lang) {
    return _enqueueRotating(() async {
      await _ensureBootstrappedInternal();
      final cleanLang = lang.trim();
      final url = buildEndpointUrl(
        _activeBaseUrl,
        'users',
        'SetLanguegTitleMovies',
      );
      final arr = await _postJsonArray(url, <String, String>{
        'user_name': _config.userName,
        'token': _config.token,
        'body': _body,
        'langueg': cleanLang,
        'apname': appName,
      });
      if (arr.isNotEmpty && arr.first is Map) {
        final first = Map<String, dynamic>.from(arr.first as Map);
        if ((first['state'] ?? '').toString() != 'T') {
          final msg =
              (first['msg'] ?? 'Failed to change title language').toString();
          throw DelfanApiException(msg);
        }
      }
      _langueg = cleanLang;
      return _bootstrapInternal();
    });
  }

  List<MediaItem> _parseMediaItems(dynamic raw, {bool? defaultIsMovie}) {
    final result = <MediaItem>[];
    for (final entry in parseJsonList(raw)) {
      if (entry is Map) {
        final item = MediaItem.fromMap(
          Map<String, dynamic>.from(entry),
          defaultIsMovie: defaultIsMovie,
        );
        if (item.videoId.isNotEmpty) {
          result.add(item);
        }
      }
    }
    return result;
  }

  List<GenreOption> _parseGenres(dynamic raw) {
    final result = <GenreOption>[];
    for (final entry in parseJsonList(raw)) {
      if (entry is Map) {
        final g = GenreOption.fromMap(Map<String, dynamic>.from(entry));
        if (g.name.isNotEmpty) {
          result.add(g);
        }
      }
    }
    return result;
  }

  List<CountryOption> _parseCountries(dynamic raw) {
    final result = <CountryOption>[];
    for (final entry in parseJsonList(raw)) {
      if (entry is Map) {
        final c = CountryOption.fromMap(Map<String, dynamic>.from(entry));
        if (c.name.isNotEmpty) {
          result.add(c);
        }
      }
    }
    return result;
  }

  @override
  Future<VitrinData> getVitrin() {
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'vitrin',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'apname': appName,
        },
        defaultErrorMessage: 'Vitrin request failed',
      );
      _updateRotatingTokens(data);

      final collections = <CollectionItem>[];
      for (final entry in parseJsonList(data['Collection'])) {
        if (entry is Map) {
          collections.add(
            CollectionItem.fromMap(Map<String, dynamic>.from(entry)),
          );
        }
      }

      final casts = <CastItem>[];
      for (final entry in parseJsonList(data['casts'])) {
        if (entry is Map) {
          casts.add(CastItem.fromMap(Map<String, dynamic>.from(entry)));
        }
      }

      final topics = <TopicItem>[];
      for (final entry in parseJsonList(data['mazamin'])) {
        if (entry is Map) {
          topics.add(TopicItem.fromMap(Map<String, dynamic>.from(entry)));
        }
      }

      var homeMsg = '';
      final homeMsgList = parseJsonList(data['home_msg']);
      if (homeMsgList.isNotEmpty && homeMsgList.first is Map) {
        final m = Map<String, dynamic>.from(homeMsgList.first as Map);
        homeMsg = (m['tdst'] ?? m['TitleTdst'] ?? '').toString();
      } else if (data['home_msg'] is String &&
          !(data['home_msg'] as String).trim().startsWith('[')) {
        homeMsg = data['home_msg'].toString();
      }

      var adsPicUrl = '';
      var adsLinkUrl = '';
      var adsText = '';
      final adsList = parseJsonList(data['ads']);
      if (adsList.isNotEmpty && adsList.first is Map) {
        final a = Map<String, dynamic>.from(adsList.first as Map);
        if ((a['state'] ?? '').toString() == 'T') {
          adsPicUrl = (a['pic_url'] ?? '').toString();
          adsLinkUrl = (a['link_url'] ?? '').toString();
          adsText = (a['text'] ?? '').toString();
        }
      }

      return VitrinData(
        updatedSerie: _parseMediaItems(
          data['updated_serie'],
          defaultIsMovie: false,
        ),
        newMovies: _parseMediaItems(data['NewMovie'], defaultIsMovie: true),
        newSeries: _parseMediaItems(data['NewSerie'], defaultIsMovie: false),
        nostalgy: _parseMediaItems(data['Nostalgy']),
        vige: _parseMediaItems(data['vige']),
        collections: collections,
        genres: _parseGenres(data['genre']),
        countries: _parseCountries(data['country']),
        casts: casts,
        topics: topics,
        homeMsg: homeMsg,
        adsPicUrl: adsPicUrl,
        adsLinkUrl: adsLinkUrl,
        adsText: adsText,
        newMediaYearFrom:
            (data['NewMovieAndSerieYearFrom'] ?? '').toString().trim(),
        newMediaYearTo: (data['NewMovieAndSerieYear'] ?? '').toString().trim(),
      );
    });
  }

  @override
  Future<MediaPage> getMediaList({
    required bool isMovie,
    String origin = '2',
    String dub = '',
    int page = 1,
  }) {
    if (page < 1) {
      throw ArgumentError.value(page, 'page', 'page must be >= 1');
    }
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'movie_list',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'c': origin,
          'select_dub': dub,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'is_movie': isMovie ? 'movie' : 'serie',
          'apname': appName,
          'unselected_genres': _session?.unselectedGenres ?? '',
          'unselected_countryes': _session?.unselectedCountryes ?? '',
        },
        pageNo: page,
        defaultErrorMessage: 'Media list request failed',
      );
      _updateRotatingTokens(data);

      final items = _parseMediaItems(data['all'], defaultIsMovie: isMovie);
      final genres = data.containsKey('genre')
          ? _parseGenres(data['genre'])
          : const <GenreOption>[];
      final countries = data.containsKey('country')
          ? _parseCountries(data['country'])
          : const <CountryOption>[];
      return MediaPage(
        items: items,
        isEnd: items.isEmpty || (data['is_end'] ?? '').toString() == 'T',
        genres: genres,
        countries: countries,
      );
    });
  }

  @override
  Future<FilterOptionsData> getFilterOptions() {
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'Filter_Option',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'apname': appName,
        },
        defaultErrorMessage: 'Filter options request failed',
      );
      _updateRotatingTokens(data);
      return FilterOptionsData(
        genres: _parseGenres(data['genre']),
        countries: _parseCountries(data['country']),
      );
    });
  }

  @override
  Future<MediaPage> search(SearchQuery query) {
    if (query.page < 1) {
      throw ArgumentError.value(query.page, 'page', 'page must be >= 1');
    }
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'filter_search',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'type': query.mediaType,
          'dub': query.dub,
          'genre': query.genre,
          'country': query.country,
          'imdb': query.imdb,
          'sort_by': query.sortBy,
          'year_from': query.yearFrom,
          'year_to': query.yearTo,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'StateSerie': query.stateSerie,
          'search_text': query.query,
          'apname': appName,
          'StateCheckSearchDagig': query.exact ? 'T' : 'F',
        },
        pageNo: query.page,
        defaultErrorMessage: 'Search request failed',
      );
      _updateRotatingTokens(data);
      final items = _parseMediaItems(data['all']);
      final isEnd = (data['is_end'] ?? '').toString() == 'T' || items.isEmpty;
      return MediaPage(items: items, isEnd: isEnd);
    });
  }

  @override
  Future<CollectionPage> getCollections({int page = 1}) {
    if (page < 1) {
      throw ArgumentError.value(page, 'page', 'page must be >= 1');
    }
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'collection_list',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'apname': appName,
        },
        pageNo: page,
        defaultErrorMessage: 'Collections list request failed',
      );
      _updateRotatingTokens(data);
      final items = <CollectionItem>[];
      for (final entry in parseJsonList(data['list'])) {
        if (entry is Map) {
          final col = CollectionItem.fromMap(Map<String, dynamic>.from(entry));
          if (col.id.trim().isNotEmpty || col.title.trim().isNotEmpty) {
            items.add(col);
          }
        }
      }
      final isEnd = items.isEmpty || (data['is_end'] ?? '').toString() == 'T';
      return CollectionPage(items: items, isEnd: isEnd);
    });
  }

  @override
  Future<MediaPage> getCollectionMovies(String collectionId, {int page = 1}) {
    final cleanId = collectionId.trim();
    if (cleanId.isEmpty) {
      throw ArgumentError.value(
        collectionId,
        'collectionId',
        'collectionId must not be empty',
      );
    }
    if (page < 1) {
      throw ArgumentError.value(page, 'page', 'page must be >= 1');
    }
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'collection_show',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'video_id': cleanId,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'apname': appName,
        },
        pageNo: page,
        defaultErrorMessage: 'Collection request failed',
      );
      _updateRotatingTokens(data);
      final items = _parseMediaItems(data['list']);
      return MediaPage(items: items, isEnd: items.isEmpty);
    });
  }

  @override
  Future<VideoDetails> getDetails(String videoId) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) {
      throw ArgumentError.value(videoId, 'videoId', 'videoId must not be empty');
    }
    return _enqueueRotating(() async {
      final data = await _postRotatingEndpoint(
        'vp1',
        'detials',
        () => <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'id': cleanId,
          'body': _body,
          'an': _an,
          'langueg': _resolveRequestLangueg(),
          'u_s': _uS,
          's_n': _sN,
          'is_mobile': '1',
          'apname': appName,
        },
        defaultErrorMessage: 'Details request failed',
      );
      _updateRotatingTokens(data);

      final detiles = parseJsonList(data['detiles']);
      if (detiles.isEmpty || detiles.first is! Map) {
        throw const DelfanApiException(
          'Missing detiles entry in details response',
        );
      }
      final detail = Map<String, dynamic>.from(detiles.first as Map);

      final cdn = CdnRewriteParts(
        htt: (detail['htt'] ?? '').toString(),
        videoSizer: (detail['video_sizer'] ?? '').toString(),
        searchPlay: (detail['search_play'] ?? '').toString(),
        ply: (detail['ply'] ?? '').toString(),
        haveHd: (detail['have_hd'] ?? '').toString(),
      );

      final subtitles = <SubtitleItem>[];
      for (final subObj in parseJsonList(detail['subtitles'])) {
        if (subObj is Map) {
          final sub = SubtitleItem.fromMap(Map<String, dynamic>.from(subObj));
          if (sub.link.isNotEmpty) {
            subtitles.add(sub);
          }
        }
      }

      final isMovie = (detail['is_movie'] ?? '').toString() == '1';
      final rawDownload = parseJsonList(detail['download_link']);
      final movieLinks = <MediaLink>[];
      final seasons = <Season>[];
      if (isMovie) {
        for (final linkObj in rawDownload) {
          if (linkObj is Map) {
            movieLinks.add(
              MediaLink.fromMap(Map<String, dynamic>.from(linkObj)),
            );
          }
        }
      } else {
        for (final seasonObj in rawDownload) {
          if (seasonObj is Map) {
            final sm = Map<String, dynamic>.from(seasonObj);
            final sessionTitle = (sm['session_title'] ?? '').toString();
            final links = <MediaLink>[];
            for (final linkObj in parseJsonList(sm['links'])) {
              if (linkObj is Map) {
                links.add(
                  MediaLink.fromMap(Map<String, dynamic>.from(linkObj)),
                );
              }
            }
            seasons.add(Season(sessionTitle: sessionTitle, links: links));
          }
        }
      }

      final related = _parseMediaItems(detail['related_movie']);
      final casts = <CastItem>[];
      for (final c in parseJsonList(data['casts'] ?? detail['casts'])) {
        if (c is Map) {
          casts.add(CastItem.fromMap(Map<String, dynamic>.from(c)));
        }
      }
      final comments = <CommentItem>[];
      for (final cm in parseJsonList(data['comments'] ?? detail['comments'])) {
        if (cm is Map) {
          final parsed = CommentItem.fromMap(Map<String, dynamic>.from(cm));
          if (parsed.comment.isNotEmpty || parsed.adminReply.isNotEmpty) {
            comments.add(parsed);
          }
        }
      }

      final resolvedId = (detail['id'] ?? '').toString().trim();
      final resolvedTitle =
          (detail['title'] ?? detail['name'] ?? '').toString();
      final resolvedImdb =
          (detail['imdb_rating'] ?? detail['imdb'] ?? '').toString();

      return VideoDetails(
        videoId: resolvedId.isNotEmpty ? resolvedId : cleanId,
        title: resolvedTitle,
        isMovie: isMovie,
        cdn: cdn,
        year: (detail['year'] ?? '').toString(),
        imdb: resolvedImdb,
        genre: (detail['genre'] ?? '').toString(),
        country: (detail['country'] ?? '').toString(),
        description: cleanHtmlText((detail['description'] ?? '').toString()),
        thumbnailUrl: (detail['thumbnail_url'] ?? '').toString(),
        trailerUrl: (detail['trailer_url'] ?? '').toString(),
        stateSerie: (detail['state_serie'] ?? '').toString(),
        isMultiSession: (detail['IsMultiSession'] ?? '').toString() == 'T',
        isFavorite: (detail['fav'] ?? '').toString() == 'T',
        subtitles: subtitles,
        movieLinks: movieLinks,
        seasons: seasons,
        relatedMovies: related,
        casts: casts,
        comments: comments,
      );
    });
  }

  @override
  Future<List<MediaItem>> getFavorites({int page = 1}) {
    if (page < 1) {
      throw ArgumentError.value(page, 'page', 'page must be >= 1');
    }
    return _enqueueRotating(() async {
      await _ensureBootstrappedInternal();
      Future<List<dynamic>> sendOnce() {
        final url = buildEndpointUrl(
          _activeBaseUrl,
          'favs',
          'show',
          pageNo: page,
        );
        return _postJsonArray(url, <String, String>{
          'user_name': _config.userName,
          'token': _config.token,
          'body': _body,
          'langueg': _resolveRequestLangueg(),
          'apname': appName,
        });
      }

      try {
        final rawList = await sendOnce();
        return _parseMediaItems(rawList);
      } on DelfanNetworkException {
        await _bootstrapInternal();
        final rawList = await sendOnce();
        return _parseMediaItems(rawList);
      }
    });
  }

  @override
  Future<bool> toggleFavorite(String videoId, {required bool add}) {
    final cleanId = videoId.trim();
    if (cleanId.isEmpty) {
      throw ArgumentError.value(videoId, 'videoId', 'videoId must not be empty');
    }
    return _enqueueRotating(() async {
      await _ensureBootstrappedInternal();
      final action = add ? 'new' : 'del';
      final url = buildEndpointUrl(_activeBaseUrl, 'favs', action);
      final rawList = await _postJsonArray(url, <String, String>{
        'user_name': _config.userName,
        'id': cleanId,
        'token': _config.token,
      });
      if (rawList.isNotEmpty && rawList.first is Map) {
        final first = Map<String, dynamic>.from(rawList.first as Map);
        final state = (first['state'] ?? '').toString();
        if (state == 'T') return true;
        if (state == 'Del') return false;
      }
      return add;
    });
  }
}
