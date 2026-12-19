import 'dart:async';

import 'package:delfan_linux/core/player/stream_url_resolver.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('resolveFinalStreamUrl', () {
    test('follows multi-hop 302 redirects from play.php to final CDN URL', () async {
      final visitedMethods = <String>[];
      final seenUserAgents = <String?>[];
      final client = MockClient((request) async {
        visitedMethods.add('${request.method} ${request.url}');
        seenUserAgents.add(request.headers['User-Agent']);
        if (request.url.host == 'googfilmazappfordownfilmmedis.xyz') {
          return http.Response(
            '',
            302,
            headers: {
              'location':
                  'http://dl2-tdmm.cloudcdn.site/movies/film.mkv?hash=hop1',
            },
          );
        }
        if (request.url.host == 'dl2-tdmm.cloudcdn.site') {
          return http.Response(
            '',
            302,
            headers: {
              'location': 'http://dl2.tdmm2.ir/movies/film.mkv?hash=final',
            },
          );
        }
        return http.Response('', 200);
      });

      final resolved = await resolveFinalStreamUrl(
        'http://googfilmazappfordownfilmmedis.xyz/play-link/play.php?&t=movie&i=69745&ap=Delfan',
        httpClient: client,
      );

      expect(resolved, 'http://dl2.tdmm2.ir/movies/film.mkv?hash=final');
      expect(visitedMethods, [
        'HEAD http://googfilmazappfordownfilmmedis.xyz/play-link/play.php?&t=movie&i=69745&ap=Delfan',
        'HEAD http://dl2-tdmm.cloudcdn.site/movies/film.mkv?hash=hop1',
        'HEAD http://dl2.tdmm2.ir/movies/film.mkv?hash=final',
      ]);
      expect(seenUserAgents, everyElement(streamPlayerUserAgent));
    });

    test('falls back to GET Range bytes=0-0 when HEAD returns 405 or 501', () async {
      final methods = <String>[];
      final ranges = <String?>[];
      final client = MockClient((request) async {
        methods.add(request.method);
        ranges.add(request.headers['Range']);
        if (request.url.host == 'mirror.test' && request.method == 'HEAD') {
          return http.Response('', 405);
        }
        if (request.url.host == 'mirror.test' && request.method == 'GET') {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://cdn.final.test/video.mkv'},
          );
        }
        return http.Response('', 200);
      });

      final resolved = await resolveFinalStreamUrl(
        'http://mirror.test/play.php?id=1',
        httpClient: client,
      );

      expect(resolved, 'https://cdn.final.test/video.mkv');
      expect(methods, ['HEAD', 'GET', 'HEAD']);
      expect(ranges[1], 'bytes=0-0');
    });

    test('fails open on network error and rejects non-HTTP redirect schemes', () async {
      final errClient = MockClient((request) async {
        throw TimeoutException('timed out');
      });
      final raw = 'http://mirror.test/play.php?id=2';
      expect(
        await resolveFinalStreamUrl(raw, httpClient: errClient),
        raw,
      );

      final unsafeClient = MockClient((request) async {
        return http.Response('', 302, headers: {'location': 'file:///etc/passwd'});
      });
      expect(
        await resolveFinalStreamUrl(raw, httpClient: unsafeClient),
        raw,
      );
      expect(
        await resolveFinalStreamUrl('file:///tmp/local.mkv'),
        'file:///tmp/local.mkv',
      );
    });

    test('handles 501 fallback, uppercase Location, relative redirects, and maxRedirects cap', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/start' && request.method == 'HEAD') {
          return http.Response('', 501);
        }
        if (request.url.path == '/start' && request.method == 'GET') {
          expect(request.headers['Range'], 'bytes=0-0');
          return http.Response(
            '',
            307,
            headers: {'Location': '/edge/stream.mkv?token=1'},
          );
        }
        if (request.url.path == '/edge/stream.mkv') {
          return http.Response(
            '',
            302,
            headers: {'Location': 'https://cdn2.mirror.test/final.mkv'},
          );
        }
        return http.Response('', 200);
      });

      final resolved = await resolveFinalStreamUrl(
        'https://origin.mirror.test/start',
        httpClient: client,
      );
      expect(resolved, 'https://cdn2.mirror.test/final.mkv');

      var hopCounter = 0;
      final loopingClient = MockClient((request) async {
        hopCounter += 1;
        return http.Response(
          '',
          302,
          headers: {'Location': 'https://loop.test/hop/$hopCounter'},
        );
      });
      final capped = await resolveFinalStreamUrl(
        'https://loop.test/hop/0',
        httpClient: loopingClient,
        maxRedirects: 2,
      );
      expect(capped, 'https://loop.test/hop/2');
    });

    test('falls back to GET Range bytes=0-0 when HEAD returns 400 or 403', () async {
      for (final status in const <int>[400, 403]) {
        final methods = <String>[];
        final ranges = <String?>[];
        final client = MockClient((request) async {
          methods.add(request.method);
          ranges.add(request.headers['Range']);
          expect(request.headers['User-Agent'], streamPlayerUserAgent);
          if (request.url.host == 'strict.proxy.test' &&
              request.method == 'HEAD') {
            return http.Response('', status);
          }
          if (request.url.host == 'strict.proxy.test' &&
              request.method == 'GET') {
            return http.Response(
              '',
              302,
              headers: {'location': 'https://cdn.final.test/direct.mkv'},
            );
          }
          return http.Response('', 200);
        });

        final resolved = await resolveFinalStreamUrl(
          'http://strict.proxy.test/play.php?id=$status',
          httpClient: client,
        );

        expect(resolved, 'https://cdn.final.test/direct.mkv');
        expect(methods, ['HEAD', 'GET', 'HEAD']);
        expect(ranges[1], 'bytes=0-0');
      }
    });
  });
}
