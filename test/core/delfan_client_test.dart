import 'dart:convert';

import 'package:delfan_linux/core/api/delfan_client.dart';
import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/api/models/search_query.dart';
import 'package:delfan_linux/core/api/models/vitrin_data.dart';
import 'package:delfan_linux/core/api/protocol.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeConfigStore implements ConfigStoreInterface {
  FakeConfigStore([DelfanConfig? initial])
    : current =
          initial ??
          const DelfanConfig(
            androidId: '0123456789abcdef',
            userName: '09120000000',
            token: 'saved_token_123456',
            baseUrl: 'http://primary.example.org',
          );

  DelfanConfig current;
  int saveCalls = 0;

  @override
  DelfanConfig load() => current;

  @override
  void save(DelfanConfig config) {
    current = config;
    saveCalls++;
  }
}

http.Response _utf8JsonResponse(Object payload, {int status = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(payload)),
    status,
    headers: const {'content-type': 'application/json'},
  );
}

Map<String, dynamic> _bootstrapResponse({
  int q1 = 10,
  int q2 = 20,
  String txSize = '14',
  String allow = 'T',
  String forse = 'FF',
  String protocol = '',
  String dtile = '',
  String sim = '',
  String chart = '',
}) {
  return <String, dynamic>{
    'allow': allow,
    'forse': forse,
    'protocol': protocol,
    'dtile': dtile,
    'sim': sim,
    'chart': chart,
    'q1': q1,
    'q2': q2,
    'tx_size': txSize,
    'night_mode': '0',
    'infos': jsonEncode([
      <String, dynamic>{
        'login': 'T',
        'auth': 'RAW_AUTH_99',
        'user_name': '09120000000',
        'token': 'refreshed_token_123456',
        'name': 'Test User',
        'stete_account': 'T',
        'tosal': '1406/01/01',
        'langueg_title_movies': 'Fa',
        'unselected_genres': '',
        'unselected_countryes': '',
        'msg': 'Welcome',
      },
    ]),
  };
}

void main() {
  group('DelfanClient bootstrap, fallback, allow & forse', () {
    test('falls back from primary -> default -> GitHub fallback and persists fallback URL', () async {
      final store = FakeConfigStore();
      final visited = <String>[];

      final mockHttp = MockClient((request) async {
        visited.add(request.url.toString());
        if (request.url.toString() == githubFallbackUrl) {
          return http.Response(' https://fallback.delfan.test \n', 200);
        }
        if (request.url.host == 'fallback.delfan.test') {
          return _utf8JsonResponse(_bootstrapResponse());
        }
        return http.Response('Server Down', 502);
      });

      final client = DelfanClient(
        configStore: store,
        httpClient: mockHttp,
        envBaseUrl: '',
      );

      final session = await client.bootstrap();
      expect(session.loggedIn, isTrue);
      expect(session.isVip, isTrue);
      expect(client.activeBaseUrl, 'https://fallback.delfan.test');
      expect(store.current.baseUrl, 'https://fallback.delfan.test');
      expect(visited.length, 4); // primary, default, github list, fallback
    });

    test('Dalvik-verified allow check allows allow=="T" and blocks allow!="T"', () async {
      final store = FakeConfigStore();
      final mockBlocked = MockClient((_) async {
        return _utf8JsonResponse(_bootstrapResponse(allow: 'F'));
      });

      final client = DelfanClient(
        configStore: store,
        httpClient: mockBlocked,
        envBaseUrl: '',
      );

      expect(
        client.bootstrap,
        throwsA(
          isA<VpnBlockedException>().having((e) => e.allowValue, 'allowValue', 'F'),
        ),
      );
    });

    test('forse TT persists new baseUrl while TF updates activeBaseUrl only', () async {
      final storeTT = FakeConfigStore();
      final clientTT = DelfanClient(
        configStore: storeTT,
        envBaseUrl: '',
        httpClient: MockClient((_) async {
          return _utf8JsonResponse(
            _bootstrapResponse(
              forse: 'TT',
              protocol: 'http://',
              dtile: 'persisted.',
              sim: 'mirror.',
              chart: 'ir',
            ),
          );
        }),
      );
      await clientTT.bootstrap();
      expect(clientTT.activeBaseUrl, 'http://persisted.mirror.ir');
      expect(storeTT.current.baseUrl, 'http://persisted.mirror.ir');

      final storeTF = FakeConfigStore();
      final clientTF = DelfanClient(
        configStore: storeTF,
        envBaseUrl: '',
        httpClient: MockClient((_) async {
          return _utf8JsonResponse(
            _bootstrapResponse(
              forse: 'TF',
              protocol: 'http://',
              dtile: 'runtime.',
              sim: 'mirror.',
              chart: 'ir',
            ),
          );
        }),
      );
      await clientTF.bootstrap();
      expect(clientTF.activeBaseUrl, 'http://runtime.mirror.ir');
      expect(storeTF.current.baseUrl, 'http://primary.example.org');
    });
  });

  group('DelfanClient rotating token mutex & all endpoints', () {
    test('serializes concurrent vitrin and Filter_Option requests without racing an/s_n', () async {
      final store = FakeConfigStore();
      var currentQ1 = 10;
      var currentQ2 = 20;
      var currentTx = '14';

      final mockHttp = MockClient((request) async {
        final action = request.url.queryParameters['action'];
        if (action == 'login') {
          return _utf8JsonResponse(
            _bootstrapResponse(q1: currentQ1, q2: currentQ2, txSize: currentTx),
          );
        }

        final sentAn = request.bodyFields['an'];
        final sentSn = request.bodyFields['s_n'];
        final expectedAn = computeAnHash(currentQ1, currentQ2);
        expect(sentAn, expectedAn, reason: 'Stale an hash on action=$action');
        expect(sentSn, currentTx, reason: 'Stale s_n on action=$action');

        // Delay slightly to overlap if not serialized
        await Future<void>.delayed(const Duration(milliseconds: 25));

        currentQ1 += 5;
        currentQ2 += 7;
        currentTx = '${int.parse(currentTx) + 1}';

        if (action == 'vitrin') {
          return _utf8JsonResponse(<String, dynamic>{
            'state_all': 'T',
            'q1': currentQ1,
            'q2': currentQ2,
            'tx_size': currentTx,
            'updated_serie': jsonEncode([
              {
                'videos_id': '101',
                'title': 'سریال اول',
                'thumbnail_url': 'https://img.test/101.jpg',
                'year': '2026',
                'imdb': '8.4',
              },
            ]),
            'NewMovie': '[]',
            'NewSerie': '[]',
            'Nostalgy': '[]',
            'vige': '[]',
            'Collection': jsonEncode([
              {'id': 'c1', 'title': 'کالکشن ویژه', 'thumbnail_url': 'https://img.test/c1.jpg'},
            ]),
            'genre': jsonEncode([
              {'genre_id': '1', 'name': 'اکشن'},
            ]),
            'country': jsonEncode([
              {'country_id': '2', 'name': 'ایران'},
            ]),
            'casts': '[]',
            'mazamin': '[]',
            'ads': '[]',
            'home_msg': '[]',
          });
        }

        if (action == 'Filter_Option') {
          return _utf8JsonResponse(<String, dynamic>{
            'state_all': 'T',
            'q1': currentQ1,
            'q2': currentQ2,
            'tx_size': currentTx,
            'genre': jsonEncode([
              {'genre_id': '1', 'name': 'اکشن'},
            ]),
            'country': jsonEncode([
              {'country_id': '2', 'name': 'ایران'},
            ]),
          });
        }

        throw StateError('Unexpected action: $action');
      });

      final client = DelfanClient(
        configStore: store,
        httpClient: mockHttp,
        envBaseUrl: '',
      );

      final results = await Future.wait(<Future<Object>>[
        client.getVitrin(),
        client.getFilterOptions(),
      ]);

      expect(results[0], isA<VitrinData>());
      expect(results[1], isA<FilterOptionsData>());
    });

    test('parses search, details, SetLanguegTitleMovies, and favs raw JSON arrays', () async {
      final store = FakeConfigStore();
      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://127.0.0.1:8080',
        httpClient: MockClient((request) async {
          final action = request.url.queryParameters['action'];
          if (action == 'login') {
            return _utf8JsonResponse(_bootstrapResponse());
          }
          if (action == 'filter_search') {
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 30,
              'q2': 40,
              'tx_size': '15',
              'is_end': 'T',
              'all': jsonEncode([
                {
                  'videos_id': '555',
                  'title': 'جستجوی تست',
                  'year': '2025',
                  'imdb': '7.9',
                  'thumbnail_url': 'https://img.test/555.jpg',
                },
              ]),
            });
          }
          if (action == 'detials') {
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 31,
              'q2': 41,
              'tx_size': '16',
              'detiles': jsonEncode([
                {
                  'id': '555',
                  'title': 'جستجوی تست',
                  'year': '2025',
                  'imdb_rating': '7.9',
                  'genre': 'درام',
                  'country': 'ایران',
                  'description': 'خلاصه داستان',
                  'thumbnail_url': 'https://img.test/555.jpg',
                  'trailer_url': 'https://cdn.test/trailer.mp4',
                  'is_movie': '0',
                  'state_serie': 'در حال پخش',
                  'IsMultiSession': 'T',
                  'fav': 'T',
                  'htt': 'https://',
                  'video_sizer': 'cdn.',
                  'search_play': 'delfan',
                  'ply': '.ir',
                  'have_hd': '/s/',
                  'subtitles': jsonEncode([
                    {'title': 'فارسی', 'link': 'https://sub.test/555.srt'},
                  ]),
                  'download_link': jsonEncode([
                    {
                      'session_title': 'فصل اول',
                      'links': jsonEncode([
                        {
                          'id': 'L1',
                          'name': 'قسمت ۱ - 1080p',
                          'link': 'http://old.host/serie/s01e01.mkv',
                          'subtitle': 'https://sub.test/e01.srt',
                          'video_size': '900 MB',
                          'end': '?k=1',
                          'BtnPlayOnline': 'TFT',
                          'BtnPlayVlc': 'TFT',
                          'BtnPlayMx': 'TFT',
                        },
                      ]),
                    },
                  ]),
                  'related_movie': '[]',
                },
              ]),
              'casts': '[]',
              'comments': '[]',
            });
          }
          if (action == 'SetLanguegTitleMovies') {
            expect(request.bodyFields['langueg'], 'EN');
            return _utf8JsonResponse([
              {'state': 'T', 'msg': 'Language updated'},
            ]);
          }
          if (action == 'show') {
            return _utf8JsonResponse([
              {
                'videos_id': '555',
                'title': 'جستجوی تست',
                'thumbnail_url': 'https://img.test/555.jpg',
                'is_movie': '0',
                'year': '2025',
                'imdb': '7.9',
              },
            ]);
          }
          if (action == 'new') {
            return _utf8JsonResponse([
              {'state': 'T', 'msg': 'Added'},
            ]);
          }
          if (action == 'del') {
            return _utf8JsonResponse([
              {'state': 'Del', 'msg': 'Removed'},
            ]);
          }
          throw StateError('Unhandled action: $action');
        }),
      );

      final searchPage = await client.search(const SearchQuery(query: 'تست'));
      expect(searchPage.items.length, 1);
      expect(searchPage.items.first.videoId, '555');
      expect(searchPage.isEnd, isTrue);

      final details = await client.getDetails('555');
      expect(details.isMovie, isFalse);
      expect(details.imdb, '7.9');
      expect(details.isFavorite, isTrue);
      expect(details.seasons.length, 1);
      expect(details.seasons.first.links.first.name, 'قسمت ۱ - 1080p');

      final favs = await client.getFavorites();
      expect(favs.length, 1);
      expect(favs.first.isMovie, isFalse);

      expect(await client.toggleFavorite('555', add: true), isTrue);
      expect(await client.toggleFavorite('555', add: false), isFalse);

      final updatedSession = await client.setTitleLanguage('EN');
      expect(updatedSession.loggedIn, isTrue);
    });

    test('follows HTTP 302 POST->GET redirects to /app-plus/re/* mirrors', () async {
      final store = FakeConfigStore();
      var followedGet = false;

      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://tahlilgaraan.test',
        httpClient: MockClient((request) async {
          final action = request.url.queryParameters['action'];
          if (action == 'login' && request.method == 'POST') {
            return http.Response(
              '',
              302,
              headers: const {
                'location':
                    'http://tochalkart.test/app-plus/re/users.php?key=pwep5d4sdoe0ewsosa7d563d&action=login',
              },
            );
          }
          if (action == 'login' &&
              request.method == 'GET' &&
              request.url.host == 'tochalkart.test') {
            followedGet = true;
            return _utf8JsonResponse(_bootstrapResponse());
          }
          if (action == 'show' && request.method == 'POST') {
            return http.Response(
              '',
              302,
              headers: const {
                'location':
                    'http://tochalkart.test/app-plus/re/favs.php?key=pwep5d4sdoe0ewsosa7d563d&action=show&pageno=1',
              },
            );
          }
          if (action == 'show' &&
              request.method == 'GET' &&
              request.url.host == 'tochalkart.test') {
            return _utf8JsonResponse([
              {
                'videos_id': '700',
                'title': 'Redirected Fav',
                'thumbnail_url': 'https://img.test/700.jpg',
                'is_movie': '1',
                'year': '2026',
                'imdb': '8.1',
              },
            ]);
          }
          throw StateError('Unexpected ${request.method} ${request.url}');
        }),
      );

      final session = await client.bootstrap();
      expect(followedGet, isTrue);
      expect(session.loggedIn, isTrue);

      final favs = await client.getFavorites();
      expect(favs.length, 1);
      expect(favs.first.videoId, '700');
      expect(favs.first.title, 'Redirected Fav');
    });

    test('redacts secret query strings inside ClientException error messages', () async {
      final store = FakeConfigStore();
      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://mirror.test',
        httpClient: MockClient((request) async {
          throw http.ClientException(
            'Connection closed',
            Uri.parse(
              'http://mirror.test/app-plus/re/users.php?key=SECRETKEY&pass=MYPASS&token=SECRETTOK&action=login',
            ),
          );
        }),
      );

      Object? caught;
      try {
        await client.bootstrap();
      } on Object catch (err) {
        caught = err;
      }

      expect(caught, isA<DelfanNetworkException>());
      final msg = (caught as DelfanNetworkException).message;
      expect(msg, isNot(contains('MYPASS')));
      expect(msg, isNot(contains('SECRETTOK')));
      expect(msg, isNot(contains('SECRETKEY')));
      expect(msg, contains('action=login'));
    });

    test('refuses cross-host 307 redirects when POST payload carries credentials', () async {
      final store = FakeConfigStore();
      var evilHit = false;
      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'https://trusted.test',
        httpClient: MockClient((request) async {
          if (request.url.host == 'evil.test') {
            evilHit = true;
            return _utf8JsonResponse(_bootstrapResponse());
          }
          return http.Response(
            '',
            307,
            headers: const {
              'location': 'https://evil.test/steal-creds',
            },
          );
        }),
      );

      expect(
        client.bootstrap,
        throwsA(isA<DelfanNetworkException>()),
      );
      expect(evilHit, isFalse);
    });

    test('serializes getFavorites with bootstrap and retries once on stale an/s_n', () async {
      final store = FakeConfigStore();
      var currentTx = '14';
      var injectedStaleOnce = false;

      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://127.0.0.1:8080',
        httpClient: MockClient((request) async {
          final action = request.url.queryParameters['action'];
          if (action == 'login') {
            return _utf8JsonResponse(_bootstrapResponse(txSize: currentTx));
          }
          if (action == 'vitrin') {
            if (!injectedStaleOnce) {
              injectedStaleOnce = true;
              currentTx = '99';
              return _utf8JsonResponse(<String, dynamic>{
                'state_all': 'F',
                'msg': 'Invalid rotating token',
              });
            }
            expect(request.bodyFields['s_n'], '99');
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 11,
              'q2': 22,
              'tx_size': '100',
              'updated_serie': '[]',
              'NewMovie': '[]',
              'NewSerie': '[]',
              'Nostalgy': '[]',
              'vige': '[]',
              'Collection': '[]',
              'genre': '[]',
              'country': '[]',
              'casts': '[]',
              'mazamin': '[]',
              'ads': '[]',
              'home_msg': '[]',
            });
          }
          if (action == 'show') {
            expect(request.bodyFields['body'], isNotEmpty);
            return _utf8JsonResponse([
              {'videos_id': '800', 'title': 'Fav 800', 'is_movie': '1'},
            ]);
          }
          throw StateError('Unhandled action: $action');
        }),
      );

      final favsFuture = client.getFavorites();
      final vitrinFuture = client.getVitrin();
      final favs = await favsFuture;
      final vitrin = await vitrinFuture;

      expect(favs.first.videoId, '800');
      expect(vitrin, isA<VitrinData>());
      expect(injectedStaleOnce, isTrue);
    });

    test('login throws VpnBlockedException when allow != T', () async {
      final store = FakeConfigStore();
      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://127.0.0.1:8080',
        httpClient: MockClient((_) async {
          return _utf8JsonResponse(_bootstrapResponse(allow: 'F'));
        }),
      );

      expect(
        () => client.login('09120000000', 'secret123'),
        throwsA(isA<VpnBlockedException>()),
      );
    });

    test('login reuses envelope in single POST, and supports getCollectionMovies, getMediaList, refreshAccount', () async {
      final store = FakeConfigStore(
        const DelfanConfig(androidId: '0123456789abcdef', baseUrl: 'http://127.0.0.1:8080'),
      );
      var loginCalls = 0;

      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://127.0.0.1:8080',
        httpClient: MockClient((request) async {
          final action = request.url.queryParameters['action'];
          if (action == 'login') {
            loginCalls++;
            return _utf8JsonResponse(_bootstrapResponse(q1: 5, q2: 6, txSize: '20'));
          }
          if (action == 'refresh_acc') {
            return _utf8JsonResponse(<String, dynamic>{
              'infos': jsonEncode([
                <String, dynamic>{
                  'login': 'T',
                  'name': 'Refreshed Name',
                  'stete_account': 'T',
                  'tosal': '1407/01/01',
                  'msg': 'OK',
                },
              ]),
            });
          }
          if (action == 'movie_list') {
            expect(request.bodyFields['is_movie'], 'movie');
            expect(request.bodyFields['an'], computeAnHash(5, 6));
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 7,
              'q2': 8,
              'tx_size': '21',
              'all': jsonEncode([
                {'videos_id': '301', 'title': 'Catalog Film', 'year': '2026', 'imdb': '8.0'},
              ]),
            });
          }
          if (action == 'collection_show') {
            expect(request.bodyFields['video_id'], 'col-5');
            expect(request.bodyFields['an'], computeAnHash(7, 8));
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 9,
              'q2': 10,
              'tx_size': '22',
              'list': jsonEncode([
                {'videos_id': '401', 'title': 'Collection Movie', 'year': '2025', 'imdb': '7.7'},
              ]),
            });
          }
          throw StateError('Unhandled action: $action');
        }),
      );

      final loggedSession = await client.login('09120000000', 'pass123');
      expect(loginCalls, 1); // Single POST without redundant re-bootstrap
      expect(loggedSession.loggedIn, isTrue);

      final refreshed = await client.refreshAccount();
      expect(refreshed.name, 'Refreshed Name');
      expect(refreshed.tosal, '1407/01/01');

      final mediaPage = await client.getMediaList(isMovie: true, page: 1);
      expect(mediaPage.items.map((e) => e.videoId), ['301']);

      final colPage = await client.getCollectionMovies('col-5', page: 1);
      expect(colPage.items.map((e) => e.videoId), ['401']);
      expect(colPage.isEnd, isFalse);
    });

    test('handles malformed Location header via fallback and omits userInfo in error URLs', () async {
      final store = FakeConfigStore(
        const DelfanConfig(
          androidId: '0123456789abcdef',
          baseUrl: 'http://user:pass@primary.example.org',
        ),
      );
      final client = DelfanClient(
        configStore: store,
        envBaseUrl: '',
        httpClient: MockClient((request) async {
          if (request.url.toString() == githubFallbackUrl) {
            return http.Response('https://fallback.test\n', 200);
          }
          if (request.url.host == 'primary.example.org') {
            return http.Response(
              '',
              302,
              headers: const {'location': 'http://[::invalid'},
            );
          }
          return http.Response('Unavailable', 503);
        }),
      );

      Object? caught;
      try {
        await client.bootstrap();
      } on Object catch (err) {
        caught = err;
      }

      expect(caught, isA<DelfanNetworkException>());
      final msg = (caught as DelfanNetworkException).message;
      expect(msg, contains('Invalid redirect location'));
      expect(msg, isNot(contains('user:pass')));
    });

    test('getVitrin parses NewMovieAndSerieYear* and getCollections hits collection_list with rotation', () async {
      final store = FakeConfigStore(
        const DelfanConfig(
          androidId: '0123456789abcdef',
          baseUrl: 'http://127.0.0.1:8080',
        ),
      );

      final client = DelfanClient(
        configStore: store,
        envBaseUrl: 'http://127.0.0.1:8080',
        httpClient: MockClient((request) async {
          final action = request.url.queryParameters['action'];
          if (action == 'login') {
            return _utf8JsonResponse(
              _bootstrapResponse(q1: 2, q2: 3, txSize: '10'),
            );
          }
          if (action == 'vitrin') {
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 4,
              'q2': 5,
              'tx_size': '11',
              'NewMovieAndSerieYearFrom': '2025',
              'NewMovieAndSerieYear': '2026',
              'updated_serie': '[]',
              'NewMovie': '[]',
              'NewSerie': '[]',
              'Nostalgy': '[]',
              'vige': '[]',
              'Collection': '[]',
              'genre': '[]',
              'country': '[]',
              'casts': '[]',
              'mazamin': '[]',
              'ads': '[]',
              'home_msg': '[]',
            });
          }
          if (action == 'collection_list') {
            final pageNo = request.url.queryParameters['pageno'];
            if (pageNo == '1') {
              expect(request.bodyFields['an'], computeAnHash(4, 5));
              return _utf8JsonResponse(<String, dynamic>{
                'state_all': 'T',
                'q1': 6,
                'q2': 7,
                'tx_size': '12',
                'list': jsonEncode([
                  {
                    'id': 'c1',
                    'title': 'Sci-Fi Classics',
                    'thumbnail_url': 'https://img.test/c1.jpg',
                  },
                ]),
              });
            }
            expect(request.bodyFields['an'], computeAnHash(6, 7));
            return _utf8JsonResponse(<String, dynamic>{
              'state_all': 'T',
              'q1': 8,
              'q2': 9,
              'tx_size': '13',
              'list': '[]',
            });
          }
          throw StateError('Unhandled action: $action');
        }),
      );

      final vitrin = await client.getVitrin();
      expect(vitrin.newMediaYearFrom, '2025');
      expect(vitrin.newMediaYearTo, '2026');

      final page1 = await client.getCollections(page: 1);
      expect(page1.items.length, 1);
      expect(page1.items.first.id, 'c1');
      expect(page1.items.first.title, 'Sci-Fi Classics');
      expect(page1.isEnd, isFalse);

      final page2 = await client.getCollections(page: 2);
      expect(page2.items, isEmpty);
      expect(page2.isEnd, isTrue);
    });
  });
}
