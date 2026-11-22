import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/models/account_info.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/api/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

String _md5(String input) => md5.convert(utf8.encode(input)).toString();

void main() {
  group('Protocol constants & URL helpers', () {
    test('constants match verified Delfan APK specification', () {
      expect(apiKey, 'pwep5d4sdoe0ewsosa7d563d');
      expect(defaultBaseUrl, 'http://googfilmazappfordownfilmmedis.xyz');
      expect(
        githubFallbackUrl,
        'https://raw.githubusercontent.com/fj2016/delfa/main/list',
      );
      expect(appVersionSalt, 'c215sfxd545fgs');
      expect(appVersion, '2');
      expect(versionSp, 'ورژن 2');
      expect(appName, 'Delfan');
    });

    test('isValidHttpUrl accepts only valid http/https URLs with host', () {
      expect(isValidHttpUrl('http://example.com'), isTrue);
      expect(isValidHttpUrl('https://cdn.example.org/path?x=1'), isTrue);
      expect(isValidHttpUrl('http://127.0.0.1:8080'), isTrue);

      expect(isValidHttpUrl(''), isFalse);
      expect(isValidHttpUrl('   '), isFalse);
      expect(isValidHttpUrl('https://'), isFalse);
      expect(isValidHttpUrl('http:///path'), isFalse);
      expect(isValidHttpUrl('ftp://example.com/file'), isFalse);
      expect(isValidHttpUrl('file:///etc/passwd'), isFalse);
      expect(isValidHttpUrl('javascript:alert(1)'), isFalse);
      expect(isValidHttpUrl(' https://example.com '), isFalse);
      expect(isValidHttpUrl('https://example.com\n'), isFalse);
      expect(isValidHttpUrl('https://example.com\r'), isFalse);
    });

    test('buildEndpointUrl trims trailing slashes and appends optional pageNo', () {
      expect(
        buildEndpointUrl('http://example.com/', 'users', 'login'),
        'http://example.com/app-plus/users.php?key=pwep5d4sdoe0ewsosa7d563d&action=login',
      );
      expect(
        buildEndpointUrl('https://host.tld///', 'vp1', 'movie_list', pageNo: 3),
        'https://host.tld/app-plus/vp1.php?key=pwep5d4sdoe0ewsosa7d563d&action=movie_list&pageno=3',
      );
      expect(
        buildEndpointUrl(
          'https://host.tld',
          'vp1',
          'detials',
          apiKey: 'customkey',
        ),
        'https://host.tld/app-plus/vp1.php?key=customkey&action=detials',
      );
    });
  });

  group('Hashing & body signing', () {
    test('md5Hex computes lowercase UTF-8 MD5 digest', () {
      expect(md5Hex('hello'), _md5('hello'));
      expect(md5Hex('ورژن 2'), _md5('ورژن 2'));
      expect(md5Hex('hello'), md5Hex('hello').toLowerCase());
    });

    test('computeAnHash parses int and string inputs and adds 101', () {
      final expected = _md5('${200 + 50 + 101}');
      expect(computeAnHash('50', '200'), expected);
      expect(computeAnHash(50, 200), expected);
      expect(computeAnHash(' 50 ', ' 200 '), expected);
      expect(computeAnHash('50', 200).length, 32);

      expect(() => computeAnHash('abc', '200'), throwsFormatException);
    });

    test('buildBody produces exact deterministic signature formula', () {
      const auth = 'AUTH_TOKEN_ABC';
      const randInt = 42;
      const timestamp = 'Mon Nov 22 15:00:00 UTC 2026';

      final prefix = _md5('42cotation');
      final suffix = _md5('${timestamp}cotation');
      final expected =
          '${prefix}AUTH_TOKEN_ABCfdaa94a151e2c5d474a290e8AUTH_TOKEN_ABCy87mdjsodonc215sfxd545fgs$suffix';

      expect(
        buildBody(auth, randInt: randInt, timestamp: timestamp),
        expected,
      );
    });

    test('buildBody generates valid random prefix and UTC timestamp when omitted', () {
      final generated = buildBody('RAW_AUTH');
      expect(generated, contains('RAW_AUTHfdaa94a151e2c5d474a290e8RAW_AUTH'));
      expect(generated, contains('y87mdjsodonc215sfxd545fgs'));
      // 32 (rand md5) + 8 + 24 + 8 + 11 + 14 + 32 (ts md5) = 129 chars
      expect(generated.length, 32 + 8 + 24 + 8 + 11 + 14 + 32);
    });
  });

  group('parseJsonList', () {
    test('handles null, native List copy, and JSON-encoded array strings', () {
      expect(parseJsonList(null), isEmpty);
      expect(parseJsonList(''), isEmpty);
      expect(parseJsonList('   '), isEmpty);

      final source = [
        {'id': '1'},
      ];
      final copied = parseJsonList(source);
      expect(copied, equals(source));
      copied.add({'id': '2'});
      expect(source.length, 1);

      expect(
        parseJsonList('[{"id": "10", "title": "Test"}]'),
        equals([
          {'id': '10', 'title': 'Test'},
        ]),
      );
    });

    test('throws DelfanApiException on malformed or non-array payloads', () {
      expect(() => parseJsonList('[invalid'), throwsA(isA<DelfanApiException>()));
      expect(() => parseJsonList('{"not": "list"}'), throwsA(isA<DelfanApiException>()));
      expect(() => parseJsonList('123'), throwsA(isA<DelfanApiException>()));
      expect(() => parseJsonList({'not': 'list'}), throwsA(isA<DelfanApiException>()));
    });
  });

  group('CDN rewrite & link access control', () {
    const parts = CdnRewriteParts(
      htt: 'https://',
      videoSizer: 'cdn1.',
      searchPlay: 'delfan',
      ply: '.xyz',
      haveHd: '/stream/',
    );

    test('rewriteCdnUrl matches Java 1-arg split semantics', () {
      expect(
        rewriteCdnUrl(
          'http://old.host.test/movies/2026/sample.mp4?token=abc&s=mpp',
          parts,
        ),
        'https://cdn1.delfan.xyz/stream/movies/2026/sample.mp4?token=abc&s=mpp',
      );
      expect(
        rewriteCdnUrl('http://old.host.test/movies/2026/sample.mp4///', parts),
        'https://cdn1.delfan.xyz/stream/movies/2026/sample.mp4',
      );
      expect(
        rewriteCdnUrl(
          'http://old.host.test/movies/sample.mp4',
          const CdnRewriteParts(htt: '', videoSizer: 'cdn.'),
        ),
        'http://old.host.test/movies/sample.mp4',
      );
      expect(rewriteCdnUrl('http://a/b', parts), 'http://a/b');
      expect(rewriteCdnUrl('', parts), '');
      expect(rewriteCdnUrl('http://example.com', parts), 'http://example.com');
      expect(rewriteCdnUrl('http://example.com/', parts), 'http://example.com/');
    });

    test('getPlayFlag and effectivePlayMode enforce exact fallback rules', () {
      const linkWithVlc = MediaLink(
        id: '1',
        name: '1080p',
        link: 'http://old.host/v/film.mp4',
        btnPlayOnline: 'TFT',
        btnPlayVlc: 'FFF',
      );
      const linkEmptyVlc = MediaLink(
        id: '2',
        name: '720p',
        link: 'http://old.host/v/film.mp4',
        btnPlayOnline: 'TFT',
        btnPlayVlc: '   ',
      );

      expect(getPlayFlag(linkWithVlc, 'mpp'), 'TFT');
      expect(getPlayFlag(linkWithVlc, 'vcp'), 'FFF');
      expect(() => getPlayFlag(linkWithVlc, 'bad'), throwsArgumentError);

      // vcp does NOT fall back when btnPlayVlc is non-empty (even if 'FFF')
      expect(effectivePlayMode(linkWithVlc, 'vcp'), 'vcp');
      // vcp falls back to mpp ONLY when btnPlayVlc.trim().isEmpty
      expect(effectivePlayMode(linkEmptyVlc, 'vcp'), 'mpp');
      expect(effectivePlayMode(linkEmptyVlc, 'mpp'), 'mpp');
      expect(() => effectivePlayMode(linkEmptyVlc, 'bad'), throwsArgumentError);
    });

    test('resolvePlayUrl handles TFT, TFF, TTT, TTF, F.. and VIP gating', () {
      const linkTft = MediaLink(
        id: '1',
        name: '1080p',
        link: 'http://old.host/v/film.mp4',
        end: '?k=123',
        btnPlayOnline: 'TFT',
        btnPlayVlc: 'TFF',
      );
      const linkTttAndTtf = MediaLink(
        id: '2',
        name: '720p',
        link: 'http://old.host/v/vip.mp4',
        end: '?k=456',
        btnPlayOnline: 'TTF',
        btnPlayVlc: 'TTT',
      );

      expect(
        resolvePlayUrl(linkTft, parts, mode: 'mpp'),
        'https://cdn1.delfan.xyz/stream/v/film.mp4?k=123&s=mpp',
      );
      expect(
        resolvePlayUrl(linkTft, parts, mode: 'vcp'),
        'http://old.host/v/film.mp4',
      );

      // VIP gating for TTT and TTF
      expect(
        () => resolvePlayUrl(
          linkTttAndTtf,
          parts,
          mode: 'mpp',
          isLoggedIn: false,
          isVip: false,
        ),
        throwsA(isA<VipRequiredException>()),
      );
      expect(
        () => resolvePlayUrl(
          linkTttAndTtf,
          parts,
          mode: 'vcp',
          isLoggedIn: true,
          isVip: false,
        ),
        throwsA(isA<VipRequiredException>()),
      );
      // VIP succeeds: TTF keeps direct link, TTT rewrites CDN
      expect(
        resolvePlayUrl(
          linkTttAndTtf,
          parts,
          mode: 'mpp',
          isLoggedIn: true,
          isVip: true,
        ),
        'http://old.host/v/vip.mp4',
      );
      expect(
        resolvePlayUrl(
          linkTttAndTtf,
          parts,
          mode: 'vcp',
          isLoggedIn: true,
          isVip: true,
        ),
        'https://cdn1.delfan.xyz/stream/v/vip.mp4?k=456&s=vcp',
      );

      // Disabled links
      for (final flag in ['FFF', 'FFT', 'FTF', 'FTT']) {
        final disabled = MediaLink(
          id: '3',
          name: 'Disabled',
          link: 'http://old.host/v/film.mp4',
          end: '?k=1',
          btnPlayOnline: flag,
          btnPlayVlc: flag,
        );
        expect(
          () => resolvePlayUrl(disabled, parts, mode: 'mpp'),
          throwsA(
            isA<DisabledLinkException>()
                .having((e) => e.flag, 'flag', flag)
                .having((e) => e.mode, 'mode', 'mpp'),
          ),
        );
        expect(
          resolvePlayUrl(disabled, parts, mode: 'mpp', forceRewrite: true),
          'https://cdn1.delfan.xyz/stream/v/film.mp4?k=1&s=mpp',
        );
      }

      // Empty link rejected even with forceRewrite
      const emptyLink = MediaLink(
        id: '4',
        name: 'Empty',
        link: '   ',
        btnPlayOnline: 'TFT',
      );
      expect(
        () => resolvePlayUrl(emptyLink, parts, mode: 'mpp'),
        throwsA(isA<DelfanApiException>()),
      );
      expect(
        () => resolvePlayUrl(emptyLink, parts, mode: 'mpp', forceRewrite: true),
        throwsA(isA<DelfanApiException>()),
      );
    });

    test('collectSubtitles merges, labels link subtitle, and deduplicates', () {
      const details = VideoDetails(
        videoId: '10',
        title: 'Sample',
        year: '2026',
        imdb: '8.0',
        genre: 'Drama',
        country: 'IR',
        description: '',
        thumbnailUrl: '',
        trailerUrl: '',
        isMovie: true,
        stateSerie: '',
        isMultiSession: false,
        isFavorite: false,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Persian', link: 'https://sub.test/fa.srt'),
          SubtitleItem(title: 'Empty', link: '   '),
          SubtitleItem(title: 'Persian Dup', link: 'https://sub.test/fa.srt '),
        ],
      );

      const linkWithSameSub = MediaLink(
        id: '1',
        name: '1080p',
        link: 'https://cdn.test/video.mp4',
        subtitle: 'https://sub.test/fa.srt',
      );
      const linkWithNewSub = MediaLink(
        id: '2',
        name: '720p',
        link: 'https://cdn.test/video720.mp4',
        subtitle: ' https://sub.test/en.srt ',
      );

      final mergedSame = collectSubtitles(details, linkWithSameSub);
      expect(mergedSame.length, 1);
      expect(mergedSame.first.title, 'Persian');

      final mergedNew = collectSubtitles(details, linkWithNewSub);
      expect(mergedNew.length, 2);
      expect(mergedNew[0].title, 'Persian');
      expect(mergedNew[1].title, 'Link subtitle');
      expect(mergedNew[1].link, 'https://sub.test/en.srt');
    });

    test('isPlayableSubtitleUrl & collectSubtitles filter compressed archive links', () {
      expect(isPlayableSubtitleUrl('https://sub.test/movie.srt'), isTrue);
      expect(isPlayableSubtitleUrl('https://sub.test/movie.vtt?t=1'), isTrue);
      expect(isPlayableSubtitleUrl('https://sub.test/movie.ass'), isTrue);
      expect(isPlayableSubtitleUrl('https://sub.test/download?id=42'), isTrue);
      expect(isPlayableSubtitleUrl('file:///tmp/sub.srt'), isFalse);
      expect(isPlayableSubtitleUrl('https://sub.test/pack.zip'), isFalse);
      expect(isPlayableSubtitleUrl('https://sub.test/pack.RAR?dl=1'), isFalse);
      expect(isPlayableSubtitleUrl('https://sub.test/pack.tar.gz'), isFalse);
      expect(isPlayableSubtitleUrl('https://sub.test/pack.7z'), isFalse);

      const details = VideoDetails(
        videoId: '11',
        title: 'Archive Test',
        isMovie: true,
        cdn: CdnRewriteParts(),
        subtitles: [
          SubtitleItem(title: 'Zip Pack', link: 'https://sub.test/fa.zip'),
          SubtitleItem(title: 'Rar Pack', link: 'https://sub.test/fa.rar'),
          SubtitleItem(title: 'SRT Sub', link: 'https://sub.test/fa.srt'),
        ],
      );
      const linkWithZip = MediaLink(
        id: '1',
        name: '1080p',
        link: 'https://cdn.test/video.mkv',
        subtitle: 'https://sub.test/archive.7z',
      );

      final collected = collectSubtitles(details, linkWithZip);
      expect(collected.length, 1);
      expect(collected.first.link, 'https://sub.test/fa.srt');
    });

    test('UserSession.isVip requires loggedIn and steteAccount == T', () {
      expect(
        const UserSession(loggedIn: true, steteAccount: 'T').isVip,
        isTrue,
      );
      expect(
        const UserSession(loggedIn: false, steteAccount: 'T').isVip,
        isFalse,
      );
      expect(
        const UserSession(loggedIn: true, steteAccount: 'F').isVip,
        isFalse,
      );
    });
  });
}
