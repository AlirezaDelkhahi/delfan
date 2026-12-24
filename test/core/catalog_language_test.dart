import 'dart:convert';
import 'dart:io';

import 'package:delfan_linux/core/api/delfan_client.dart';
import 'package:delfan_linux/core/l10n/catalog_labels.dart';
import 'package:delfan_linux/core/storage/config_store.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

class _MemConfigStore implements ConfigStoreInterface {
  _MemConfigStore(this.current);
  DelfanConfig current;

  @override
  DelfanConfig load() => current;

  @override
  void save(DelfanConfig config) => current = config;
}

http.Response _json(Object payload) => http.Response.bytes(
  utf8.encode(jsonEncode(payload)),
  200,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('DelfanConfig.effectiveApiTitleLanguage', () {
    test('maps auto/fa/en strictly to case-sensitive EN or Fa', () {
      const base = DelfanConfig(androidId: '0123456789abcdef');
      expect(base.copyWith(uiLocale: 'en', titleLanguage: 'auto').effectiveApiTitleLanguage, 'EN');
      expect(base.copyWith(uiLocale: 'fa', titleLanguage: 'auto').effectiveApiTitleLanguage, 'Fa');
      expect(base.copyWith(uiLocale: 'fa', titleLanguage: 'en').effectiveApiTitleLanguage, 'EN');
      expect(base.copyWith(uiLocale: 'en', titleLanguage: 'fa').effectiveApiTitleLanguage, 'Fa');
    });
  });

  group('FileConfigStore title_language persistence', () {
    test('persists valid values and falls back to auto for invalid values', () {
      final dir = Directory.systemTemp.createTempSync('delfan_lang_cfg_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = p.join(dir.path, 'config.json');
      final store = FileConfigStore(filePath: path);

      final initial = store.load();
      expect(initial.titleLanguage, 'auto');

      store.save(initial.copyWith(uiLocale: 'en', titleLanguage: 'en'));
      expect(store.load().titleLanguage, 'en');

      File(path).writeAsStringSync(
        jsonEncode({'android_id': '0123456789abcdef', 'ui_locale': 'en', 'title_language': 'invalid'}),
      );
      expect(store.load().titleLanguage, 'auto');
    });
  });

  group('DelfanClient guest langueg resolution', () {
    test('sends exact EN when English is active and switches dynamically to Fa', () async {
      final store = _MemConfigStore(
        const DelfanConfig(
          androidId: '0123456789abcdef',
          uiLocale: 'en',
          titleLanguage: 'auto',
          baseUrl: 'https://api.test',
        ),
      );
      final observedLangueg = <String, List<String>>{};
      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'https://api.test',
        httpClient: MockClient((request) async {
          final action = request.url.queryParameters['action'] ?? '';
          if (action == 'login') {
            return _json({
              'allow': 'T',
              'q1': '1',
              'q2': '2',
              'night_mode': '0',
              'tx_size': '1',
              'infos': jsonEncode([
                {'login': 'F', 'auth': 'guest_auth_token'},
              ]),
            });
          }
          observedLangueg
              .putIfAbsent(action, () => <String>[])
              .add(request.bodyFields['langueg'] ?? '');
          if (action == 'vitrin') {
            return _json({
              'state_all': 'T',
              'q1': '1',
              'q2': '2',
              'tx_size': '1',
              'vige': '[]',
              'updated_serie': '[]',
              'NewMovie': '[]',
              'NewSerie': '[]',
              'Nostalgy': '[]',
              'Collection': '[]',
              'genre': '[]',
              'country': '[]',
              'casts': '[]',
              'mazamin': '[]',
            });
          }
          if (action == 'movie_list') {
            return _json({
              'state_all': 'T',
              'q1': '1',
              'q2': '2',
              'tx_size': '1',
              'all': '[]',
              'is_end': 'T',
            });
          }
          if (action == 'detials') {
            return _json({
              'state_all': 'T',
              'q1': '1',
              'q2': '2',
              'tx_size': '1',
              'detiles': jsonEncode([
                {'id': '123', 'title': 'Avengers : Doomsday', 'is_movie': '1'},
              ]),
            });
          }
          return _json({'state_all': 'T'});
        }),
      );

      await client.bootstrap();
      await client.getVitrin();
      await client.getMediaList(isMovie: true);
      await client.getDetails('123');

      expect(observedLangueg['vitrin'], ['EN']);
      expect(observedLangueg['movie_list'], ['EN']);
      expect(observedLangueg['detials'], ['EN']);

      // Explicit override to Fa even while uiLocale stays en.
      store.save(store.current.copyWith(titleLanguage: 'fa'));
      await client.getVitrin();
      expect(observedLangueg['vitrin'], ['EN', 'Fa']);

      // Explicit override to EN even while uiLocale switches to fa.
      store.save(store.current.copyWith(uiLocale: 'fa', titleLanguage: 'en'));
      await client.getVitrin();
      expect(observedLangueg['vitrin'], ['EN', 'Fa', 'EN']);
    });
  });

  group('catalog_labels', () {
    test('localizes Delfan genres and countries in EN and preserves FA and unknowns', () {
      expect(localizeGenreName('اکشن', isPersian: false), 'Action');
      expect(localizeGenreName('علمی\u200cتخیلی', isPersian: false), 'Sci-Fi');
      expect(localizeGenreName('كمدي', isPersian: false), 'Comedy');
      expect(localizeGenreName('اکشن', isPersian: true), 'اکشن');
      expect(localizeGenreName('ژانر ناشناخته', isPersian: false), 'ژانر ناشناخته');

      expect(localizeCountryName('امریکا', isPersian: false), 'USA');
      expect(localizeCountryName('آمریکا', isPersian: false), 'USA');
      expect(localizeCountryName('کره جنوبی', isPersian: false), 'South Korea');
      expect(localizeCountryName('انگلستان', isPersian: false), 'UK');
      expect(localizeCountryName('امریکا', isPersian: true), 'امریکا');
      expect(localizeCountryName('کشور خاص', isPersian: false), 'کشور خاص');
    });
  });
}
