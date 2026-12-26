import 'package:delfan_linux/core/api/models/filter_options.dart';
import 'package:delfan_linux/core/player/details_tags.dart';
import 'package:delfan_linux/core/player/download_handoff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizePersianForMatch', () {
    test('normalizes Arabic letters, zero-width chars, whitespace, and case', () {
      expect(
        normalizePersianForMatch('  \u200cعلمي\u200d   تخيلي\u200e و  كمدي ة\u200f\ufeff  '),
        'علمی تخیلی و کمدی ه',
      );
      expect(normalizePersianForMatch('  Sci-Fi   Drama  '), 'sci-fi drama');
      expect(normalizePersianForMatch('\u200c\u200f   \ufeff'), '');
    });
  });

  group('splitTagValues', () {
    test('splits on supported separators, drops empties, and deduplicates', () {
      expect(
        splitTagValues('Action, اکشن، Drama / drama | اكشن •  • \u200c • Sci-Fi'),
        <String>['Action', 'اکشن', 'Drama', 'Sci-Fi'],
      );
      expect(splitTagValues('  , ، / | • '), isEmpty);
    });
  });

  group('matchGenreId and matchCountryId', () {
    const genres = <GenreOption>[
      GenreOption(id: '  ', name: 'درام'),
      GenreOption(id: ' 12 ', name: 'درام'),
      GenreOption(id: '15', name: 'علمي\u200cتخيلي'),
      GenreOption(id: '20', name: 'Action'),
      GenreOption(id: '21', name: 'action'),
    ];
    const countries = <CountryOption>[
      CountryOption(id: ' ', name: 'ایران'),
      CountryOption(id: ' 98 ', name: 'ايران'),
      CountryOption(id: '1', name: 'آمريكا'),
    ];

    test('matches normalized genre names and returns first non-empty trimmed id', () {
      expect(matchGenreId('درام', genres), '12');
      expect(matchGenreId('علمی تخیلی', genres), isNull);
      expect(matchGenreId('علمیتخیلی', genres), '15');
      expect(matchGenreId('  ACTION  ', genres), '20');
      expect(matchGenreId('Horror', genres), isNull);
      expect(matchGenreId('  \u200c ', genres), isNull);
    });

    test('matches normalized country names and returns first non-empty trimmed id', () {
      expect(matchCountryId('ایران', countries), '98');
      expect(matchCountryId('آمریکا', countries), '1');
      expect(matchCountryId('فرانسه', countries), isNull);
      expect(matchCountryId('', countries), isNull);
    });
  });

  group('buildImdbSearchUrl', () {
    test('builds encoded HTTPS IMDb find URL with optional year', () {
      expect(
        buildImdbSearchUrl(title: 'Dune', year: '2021'),
        'https://www.imdb.com/find/?q=Dune+2021',
      );
      expect(
        buildImdbSearchUrl(title: '  Inception  '),
        'https://www.imdb.com/find/?q=Inception',
      );
      expect(
        buildImdbSearchUrl(title: '  The Matrix  ', year: ' 1999 '),
        'https://www.imdb.com/find/?q=The+Matrix+1999',
      );
      final parsed = Uri.parse(buildImdbSearchUrl(title: 'پوست شیر', year: '1401'));
      expect(parsed.scheme, 'https');
      expect(parsed.host, 'www.imdb.com');
      expect(parsed.path, '/find/');
      expect(parsed.queryParameters['q'], 'پوست شیر 1401');
    });
  });

  group('isAllowedImdbUrl', () {
    test('accepts strict HTTPS www.imdb.com /find URLs', () {
      expect(isAllowedImdbUrl('https://www.imdb.com/find/?q=dune'), isTrue);
      expect(isAllowedImdbUrl('https://www.imdb.com/find?q=dune'), isTrue);
      expect(isAllowedImdbUrl('https://www.imdb.com:443/find/?q=dune'), isTrue);
      expect(isAllowedImdbUrl('https://WWW.IMDB.COM/find/?q=dune+2021'), isTrue);
    });

    test('rejects unsafe, non-HTTPS, wrong host/port/path, userInfo, and encoded traversal', () {
      expect(isAllowedImdbUrl(''), isFalse);
      expect(isAllowedImdbUrl('http://www.imdb.com/find/?q=dune'), isFalse);
      expect(isAllowedImdbUrl('https://imdb.com/find/?q=dune'), isFalse);
      expect(isAllowedImdbUrl('https://evil.com/find/?q=dune'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com.evil.com/find/?q=dune'), isFalse);
      expect(isAllowedImdbUrl('https://user:pass@www.imdb.com/find/?q=dune'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com:8443/find/?q=dune'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/%2e%2e/name/nm1/'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/%2E/'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/?q=a%2fb'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/?q=a%5cb'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/title/tt1160419/'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/extra'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/?q=a b'), isFalse);
      expect(isAllowedImdbUrl('https://www.imdb.com/find/?q=a"b'), isFalse);
      expect(isAllowedImdbUrl(r'https://www.imdb.com/find/?q=a\b'), isFalse);
    });
  });

  group('isSafeExternalHttpUrl', () {
    test('accepts clean HTTP and HTTPS URLs', () {
      expect(isSafeExternalHttpUrl('https://cdn.example.com/v/movie.mkv?a=1&b=2'), isTrue);
      expect(isSafeExternalHttpUrl('http://cdn.example.com:8080/video.mp4'), isTrue);
    });

    test('rejects unsafe schemes, control/whitespace/quote/backslash chars, userInfo, and empty host', () {
      expect(isSafeExternalHttpUrl(''), isFalse);
      expect(isSafeExternalHttpUrl('file:///etc/passwd'), isFalse);
      expect(isSafeExternalHttpUrl('javascript:alert(1)'), isFalse);
      expect(isSafeExternalHttpUrl('data:text/html,hi'), isFalse);
      expect(isSafeExternalHttpUrl(' https://example.com/a'), isFalse);
      expect(isSafeExternalHttpUrl('https://example.com/a '), isFalse);
      expect(isSafeExternalHttpUrl('https://example.com/a b'), isFalse);
      expect(isSafeExternalHttpUrl('https://example.com/a\nb'), isFalse);
      expect(isSafeExternalHttpUrl('https://example.com/a\tb'), isFalse);
      expect(isSafeExternalHttpUrl('https://example.com/a\x7fb'), isFalse);
      expect(isSafeExternalHttpUrl('https://example.com/a"b'), isFalse);
      expect(isSafeExternalHttpUrl(r'https://example.com/a\b'), isFalse);
      expect(isSafeExternalHttpUrl('https://user:pass@example.com/a'), isFalse);
      expect(isSafeExternalHttpUrl('https:///path'), isFalse);
    });
  });

  group('sanitizeDownloadFilename', () {
    test('extracts allowed lowercase extensions from streamUrl path', () {
      expect(
        sanitizeDownloadFilename('Dune', streamUrl: 'https://cdn.test/a/file.MKV?token=1'),
        'Dune.mkv',
      );
      expect(
        sanitizeDownloadFilename('Dune', streamUrl: 'https://cdn.test/a/file.m4v'),
        'Dune.m4v',
      );
      expect(
        sanitizeDownloadFilename('Dune', streamUrl: 'https://cdn.test/a/file.webm'),
        'Dune.webm',
      );
      expect(
        sanitizeDownloadFilename('Dune', streamUrl: 'https://cdn.test/a/file.ts'),
        'Dune.ts',
      );
      expect(
        sanitizeDownloadFilename('Dune', streamUrl: 'https://cdn.test/a/file.avi'),
        'Dune.mp4',
      );
      expect(
        sanitizeDownloadFilename('Dune', streamUrl: 'https://cdn.test/dir.mkv/stream'),
        'Dune.mp4',
      );
      expect(sanitizeDownloadFilename('Dune'), 'Dune.mp4');
    });

    test('strips unsafe characters, collapses whitespace, and trims edge dots/underscores', () {
      expect(
        sanitizeDownloadFilename(
          '._<>:"/\\|?*\x00\x1f;\$`\'\t  My   Movie:  Part 1  ._',
          streamUrl: 'https://cdn.test/movie.mkv',
        ),
        'My_Movie_Part_1.mkv',
      );
    });

    test('clamps base length to 80 chars and falls back to fanoos_video', () {
      final longName = sanitizeDownloadFilename('a' * 120, streamUrl: 'https://cdn.test/x.mp4');
      expect(longName, '${'a' * 80}.mp4');

      final edgeClamped = sanitizeDownloadFilename(
        '${'a' * 79}__b',
        streamUrl: 'https://cdn.test/x.mp4',
      );
      expect(edgeClamped, '${'a' * 79}.mp4');

      expect(sanitizeDownloadFilename('...___ <>:"\$;`\''), 'fanoos_video.mp4');
      expect(sanitizeDownloadFilename('   '), 'fanoos_video.mp4');
    });
  });

  group('shellSingleQuote and download commands', () {
    test('wraps value in single quotes and safely escapes embedded single quotes', () {
      expect(shellSingleQuote('plain'), "'plain'");
      expect(shellSingleQuote(''), "''");
      expect(shellSingleQuote("it's&\$;test"), r"'it'\''s&$;test'");
    });

    test('builds curl and aria2c commands with ExoPlayerLib UA and safe quoting', () {
      const url = "https://cdn.example.com/v?a=1&b=\$x;c=d'e";
      const filename = "My&\$'Movie;1.mkv";

      final curl = buildCurlDownloadCommand(url, filename: filename);
      expect(
        curl,
        "curl -L -A 'ExoPlayerLib/2.19.1' "
        "-o 'My&\$'\\''Movie;1.mkv' "
        "'https://cdn.example.com/v?a=1&b=\$x;c=d'\\''e'",
      );

      final aria2c = buildAria2cDownloadCommand(url, filename: filename);
      expect(
        aria2c,
        "aria2c -x 8 -s 8 --user-agent='ExoPlayerLib/2.19.1' "
        "-o 'My&\$'\\''Movie;1.mkv' "
        "'https://cdn.example.com/v?a=1&b=\$x;c=d'\\''e'",
      );

      final info = ResolvedDownloadInfo(
        directUrl: url,
        fallbackUrl: 'https://fallback.example.com/v',
        filename: filename,
        curlCommand: curl,
        aria2Command: aria2c,
      );
      expect(info.directUrl, url);
      expect(info.fallbackUrl, 'https://fallback.example.com/v');
      expect(info.filename, filename);
      expect(info.curlCommand, curl);
      expect(info.aria2Command, aria2c);
    });

    test('builds Windows PowerShell-safe curl.exe and aria2c commands with doubled quotes', () {
      const url = "https://cdn.example.com/v?a=1&b=\$x;c=d'e";
      const filename = "My'Movie.mkv";

      expect(powerShellSingleQuote("it's&\$;test"), "'it''s&\$;test'");

      final winCurl = buildCurlDownloadCommand(
        url,
        filename: filename,
        isWindows: true,
      );
      expect(
        winCurl,
        "curl.exe -L -A 'ExoPlayerLib/2.19.1' "
        "-o 'My''Movie.mkv' "
        "'https://cdn.example.com/v?a=1&b=\$x;c=d''e'",
      );

      final winAria = buildAria2cDownloadCommand(
        url,
        filename: filename,
        isWindows: true,
      );
      expect(
        winAria,
        "aria2c -x 8 -s 8 '--user-agent=ExoPlayerLib/2.19.1' "
        "-o 'My''Movie.mkv' "
        "'https://cdn.example.com/v?a=1&b=\$x;c=d''e'",
      );
    });
  });
}
