import 'dart:convert';
import 'dart:io';

import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/api/models/media_details.dart';
import 'package:delfan_linux/core/player/external_player_interface.dart';
import 'package:delfan_linux/core/player/external_player_launcher.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

void main() {
  group('ExternalPlayerLauncher', () {
    late Directory tempDir;

    const cdn = CdnRewriteParts(
      htt: 'https://',
      videoSizer: 'cdn.',
      searchPlay: 'delfan',
      ply: '.ir',
      haveHd: '/dl/',
    );

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('delfan_ext_player_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('launches VLC in vcp mode and downloads remote .srt to private temp file', () async {
      String? launchedExe;
      List<String>? launchedArgs;

      final mockHttp = MockClient((request) async {
        expect(request.url.toString(), 'https://subs.example.org/fa.srt');
        return http.Response.bytes(
          utf8.encode('1\n00:00:01,000 --> 00:00:03,000\nسلام\n'),
          200,
        );
      });

      final launcher = ExternalPlayerLauncher(
        httpClient: mockHttp,
        subtitleTempRoot: tempDir,
        executableResolver: (name) => name == 'vlc' ? '/usr/bin/vlc' : null,
        processStarter: (exe, args) async {
          launchedExe = exe;
          launchedArgs = args;
        },
      );

      const link = MediaLink(
        id: '10',
        name: '1080p',
        link: 'http://old.mirror/movies/film.mkv',
        end: '?token=1',
        btnPlayOnline: 'TFT',
        btnPlayVlc: 'TFT',
      );

      final res = await launcher.launch(
        target: ExternalPlayerTarget.vlc,
        link: link,
        cdn: cdn,
        subtitleUrl: 'https://subs.example.org/fa.srt',
        mediaTitle: 'Test Movie',
      );

      expect(launchedExe, '/usr/bin/vlc');
      expect(
        res.resolvedStreamUrl,
        'https://cdn.delfan.ir/dl/movies/film.mkv?token=1&s=vcp',
      );
      expect(res.subtitleTempPath, isNotNull);
      expect(File(res.subtitleTempPath!).existsSync(), isTrue);
      expect(
        launchedArgs,
        equals(<String>[
          '--meta-title=Test Movie',
          '--sub-file=${res.subtitleTempPath}',
          '--',
          'https://cdn.delfan.ir/dl/movies/film.mkv?token=1&s=vcp',
        ]),
      );
    });

    test('VLC falls back to mpp mode when BtnPlayVlc is empty', () async {
      final launcher = ExternalPlayerLauncher(
        executableResolver: (_) => '/usr/bin/vlc',
        processStarter: (_, _) async {},
      );

      const link = MediaLink(
        id: '11',
        name: '720p',
        link: 'http://old.mirror/movies/film720.mkv',
        end: '?token=2',
        btnPlayOnline: 'TFT',
        btnPlayVlc: '',
      );

      final res = await launcher.launch(
        target: ExternalPlayerTarget.vlc,
        link: link,
        cdn: cdn,
      );

      expect(
        res.resolvedStreamUrl,
        'https://cdn.delfan.ir/dl/movies/film720.mkv?token=2&s=mpp',
      );
    });

    test('enforces VIP and disabled link checks and rejects non-HTTP schemes', () async {
      final launcher = ExternalPlayerLauncher(
        executableResolver: (_) => '/usr/bin/mpv',
        processStarter: (_, _) async {},
      );

      const vipLink = MediaLink(
        id: '12',
        name: '1080p VIP',
        link: 'http://old.mirror/movies/vip.mkv',
        btnPlayOnline: 'TTT',
      );
      expect(
        () => launcher.launch(
          target: ExternalPlayerTarget.mpv,
          link: vipLink,
          cdn: cdn,
          isLoggedIn: true,
          isVip: false,
        ),
        throwsA(isA<VipRequiredException>()),
      );

      const badSchemeLink = MediaLink(
        id: '13',
        name: 'Bad Scheme',
        link: 'file:///etc/passwd',
        btnPlayOnline: 'TFF',
      );
      expect(
        () => launcher.launch(
          target: ExternalPlayerTarget.mpv,
          link: badSchemeLink,
          cdn: cdn,
        ),
        throwsA(isA<DelfanApiException>()),
      );
    });

    test('rejects oversized subtitle downloads exceeding maxSubtitleBytes', () async {
      final mockHttp = MockClient((_) async {
        return http.Response(List<int>.filled(1024, 65).toString(), 200);
      });

      final launcher = ExternalPlayerLauncher(
        httpClient: mockHttp,
        subtitleTempRoot: tempDir,
        maxSubtitleBytes: 64,
        executableResolver: (_) => '/usr/bin/vlc',
        processStarter: (_, _) async {},
      );

      const link = MediaLink(
        id: '14',
        name: '1080p',
        link: 'https://cdn.delfan.ir/dl/movies/film.mkv',
        btnPlayOnline: 'TFF',
        btnPlayVlc: 'TFF',
      );

      expect(
        () => launcher.launch(
          target: ExternalPlayerTarget.vlc,
          link: link,
          cdn: cdn,
          subtitleUrl: 'https://subs.example.org/huge.srt',
        ),
        throwsA(isA<DelfanApiException>()),
      );
    });

    test('preserves .vtt subtitle extension and strips control chars from mediaTitle', () async {
      List<String>? launchedArgs;
      final mockHttp = MockClient((_) async {
        return http.Response('WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nHi\n', 200);
      });

      final launcher = ExternalPlayerLauncher(
        httpClient: mockHttp,
        subtitleTempRoot: tempDir,
        executableResolver: (_) => '/usr/bin/vlc',
        processStarter: (_, args) async {
          launchedArgs = args;
        },
      );

      const link = MediaLink(
        id: '15',
        name: '720p',
        link: 'https://cdn.delfan.ir/dl/movies/film.mkv',
        btnPlayOnline: 'TFF',
        btnPlayVlc: 'TFF',
      );

      final res = await launcher.launch(
        target: ExternalPlayerTarget.vlc,
        link: link,
        cdn: cdn,
        subtitleUrl: 'https://subs.example.org/track.vtt?v=1',
        mediaTitle: 'Bad\nTitle\x00Name',
      );

      expect(res.subtitleTempPath, endsWith('.vtt'));
      expect(launchedArgs?.first, '--meta-title=Bad Title Name');
    });

    test('launches mpv with force-media-title and subtitle URL and launches custom player', () async {
      String? launchedExe;
      List<String>? launchedArgs;

      final launcher = ExternalPlayerLauncher(
        executableResolver: (name) =>
            (name == 'mpv' || name == '/usr/bin/celluloid') ? name : null,
        processStarter: (exe, args) async {
          launchedExe = exe;
          launchedArgs = args;
        },
      );

      expect(launcher.resolveExecutable('/usr/bin/celluloid'), '/usr/bin/celluloid');
      expect(launcher.resolveExecutable('/nonexistent/player'), isNull);

      const link = MediaLink(
        id: '16',
        name: '1080p',
        link: 'https://cdn.delfan.ir/dl/movies/film.mkv',
        btnPlayOnline: 'TFF',
      );

      await launcher.launch(
        target: ExternalPlayerTarget.mpv,
        link: link,
        cdn: cdn,
        subtitleUrl: 'https://subs.example.org/fa.srt',
        mediaTitle: 'Mpv\tTitle',
      );
      expect(launchedExe, 'mpv');
      expect(launchedArgs, [
        '--force-media-title=Mpv Title',
        '--sub-file=https://subs.example.org/fa.srt',
        '--',
        'https://cdn.delfan.ir/dl/movies/film.mkv',
      ]);

      await launcher.launch(
        target: ExternalPlayerTarget.custom,
        link: link,
        cdn: cdn,
        customExecutablePath: '/usr/bin/celluloid',
      );
      expect(launchedExe, '/usr/bin/celluloid');
      expect(launchedArgs, ['--', 'https://cdn.delfan.ir/dl/movies/film.mkv']);
    });

    test('buildExternalPlayerEnvironment restores original LD_LIBRARY_PATH and strips AppImage vars', () {
      final restored = buildExternalPlayerEnvironment(<String, String>{
        'PATH': '/usr/bin',
        'LIBMPV_LIBRARY_PATH': '/tmp/.mount_Delfan/usr/lib/libmpv.so.1',
        'DELFAN_ORIG_LD_LIBRARY_PATH': '/custom/lib',
        'DELFAN_APPDIR': '/tmp/.mount_Delfan',
        'LD_LIBRARY_PATH': '/tmp/.mount_Delfan/usr/lib:/custom/lib',
      });
      expect(restored.containsKey('LIBMPV_LIBRARY_PATH'), isFalse);
      expect(restored.containsKey('DELFAN_ORIG_LD_LIBRARY_PATH'), isFalse);
      expect(restored.containsKey('DELFAN_APPDIR'), isFalse);
      expect(restored['LD_LIBRARY_PATH'], '/custom/lib');

      final unsetOrig = buildExternalPlayerEnvironment(<String, String>{
        'DELFAN_ORIG_LD_LIBRARY_PATH': '__UNSET__',
        'LD_LIBRARY_PATH': '/tmp/.mount_Delfan/usr/lib',
      });
      expect(unsetOrig.containsKey('LD_LIBRARY_PATH'), isFalse);

      final filteredAppDir = buildExternalPlayerEnvironment(<String, String>{
        'APPDIR': '/tmp/.mount_Delfan',
        'LD_LIBRARY_PATH': '/tmp/.mount_Delfan/usr/lib:/usr/local/lib',
      });
      expect(filteredAppDir['LD_LIBRARY_PATH'], '/usr/local/lib');

      final fanoosPrecedence = buildExternalPlayerEnvironment(<String, String>{
        'FANOOS_APPDIR': '/opt/fanoos',
        'DELFAN_APPDIR': '/opt/delfan-linux',
        'LD_LIBRARY_PATH': '/opt/fanoos/usr/lib:/opt/delfan-linux/usr/lib:/usr/lib',
      });
      expect(fanoosPrecedence.containsKey('FANOOS_APPDIR'), isFalse);
      expect(fanoosPrecedence.containsKey('DELFAN_APPDIR'), isFalse);
      expect(
        fanoosPrecedence['LD_LIBRARY_PATH'],
        '/opt/delfan-linux/usr/lib:/usr/lib',
      );
    });

    test('Android VLC resolves redirects, caches .srt locally, and rejects mpv/custom', () async {
      String? launchedUrl;
      String? launchedTitle;
      String? launchedSubPath;
      String? launchedSubUrl;

      final mockHttp = MockClient((request) async {
        expect(request.url.toString(), 'https://subs.example.org/persian.srt');
        return http.Response.bytes(
          utf8.encode('1\n00:00:01,000 --> 00:00:03,000\nزیرنویس\n'),
          200,
        );
      });

      final launcher = ExternalPlayerLauncher(
        httpClient: mockHttp,
        subtitleTempRoot: tempDir,
        isAndroidOverride: true,
        streamUrlResolver: (raw) async {
          expect(raw, contains('/play.php?id=5'));
          return 'https://dl.cdn.test/direct_video.mkv?hash=abc';
        },
        androidVlcLauncher: ({
          required String streamUrl,
          String? title,
          String? subtitlePath,
          String? subtitleUrl,
        }) async {
          launchedUrl = streamUrl;
          launchedTitle = title;
          launchedSubPath = subtitlePath;
          launchedSubUrl = subtitleUrl;
        },
      );

      const link = MediaLink(
        id: '50',
        name: '1080p',
        link: 'http://mirror.test/play.php?id=5',
        btnPlayOnline: 'TFF',
        btnPlayVlc: 'TFF',
      );

      final res = await launcher.launch(
        target: ExternalPlayerTarget.vlc,
        link: link,
        cdn: cdn,
        subtitleUrl: 'https://subs.example.org/persian.srt',
        mediaTitle: 'Android\nMovie',
      );

      expect(res.executable, 'org.videolan.vlc');
      expect(
        res.resolvedStreamUrl,
        'https://dl.cdn.test/direct_video.mkv?hash=abc',
      );
      expect(launchedUrl, 'https://dl.cdn.test/direct_video.mkv?hash=abc');
      expect(launchedTitle, 'Android Movie');
      expect(launchedSubUrl, 'https://subs.example.org/persian.srt');
      expect(launchedSubPath, isNotNull);
      expect(File(launchedSubPath!).existsSync(), isTrue);

      await expectLater(
        () => launcher.launch(
          target: ExternalPlayerTarget.mpv,
          link: link,
          cdn: cdn,
        ),
        throwsA(isA<DelfanException>()),
      );
      await expectLater(
        () => launcher.launch(
          target: ExternalPlayerTarget.custom,
          link: link,
          cdn: cdn,
          customExecutablePath: '/usr/bin/mpv',
        ),
        throwsA(isA<DelfanException>()),
      );
    });

    test('resolveExecutableForPlatform finds Windows .exe on quoted PATH and default VLC/mpv dirs', () {
      final pathDir = Directory(p.join(tempDir.path, 'bin with space'))
        ..createSync(recursive: true);
      final customExe = File(p.join(pathDir.path, 'myplayer.exe'))
        ..writeAsStringSync('stub');

      final progFiles = Directory(p.join(tempDir.path, 'Program Files'))
        ..createSync(recursive: true);
      final vlcDir = Directory(p.join(progFiles.path, 'VideoLAN', 'VLC'))
        ..createSync(recursive: true);
      final vlcExe = File(p.join(vlcDir.path, 'vlc.exe'))
        ..writeAsStringSync('stub');

      final localAppData = Directory(p.join(tempDir.path, 'LocalAppData'))
        ..createSync(recursive: true);
      final mpvDir = Directory(p.join(localAppData.path, 'Programs', 'mpv'))
        ..createSync(recursive: true);
      final mpvExe = File(p.join(mpvDir.path, 'mpv.exe'))
        ..writeAsStringSync('stub');

      final env = <String, String>{
        'Path': '"${pathDir.path}";${p.join(tempDir.path, 'missing')}',
        'ProgramFiles': progFiles.path,
        'LOCALAPPDATA': localAppData.path,
      };

      expect(
        resolveExecutableForPlatform(
          'myplayer',
          isWindows: true,
          environment: env,
        ),
        customExe.path,
      );
      expect(
        resolveExecutableForPlatform(
          'vlc',
          isWindows: true,
          environment: env,
        ),
        vlcExe.path,
      );
      expect(
        resolveExecutableForPlatform(
          'mpv',
          isWindows: true,
          environment: env,
        ),
        mpvExe.path,
      );
      expect(
        resolveExecutableForPlatform(
          '"${customExe.path}"',
          isWindows: true,
          environment: env,
        ),
        customExe.path,
      );
      File(p.join(pathDir.path, 'batchonly.cmd')).writeAsStringSync('stub');
      expect(
        resolveExecutableForPlatform(
          'batchonly',
          isWindows: true,
          environment: env,
        ),
        isNull,
      );
      expect(
        resolveExecutableForPlatform(
          'nonexistent-player',
          isWindows: true,
          environment: env,
        ),
        isNull,
      );
    });
  });
}
