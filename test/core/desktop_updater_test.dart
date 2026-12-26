import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/update/app_updater_interface.dart';
import 'package:delfan_linux/core/update/desktop_app_updater.dart';
import 'package:delfan_linux/core/update/desktop_install_detector.dart';
import 'package:delfan_linux/core/update/update_checker_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;

String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

AppUpdateInfo _sampleUpdate({
  required String assetName,
  required String assetUrl,
  String checksumsUrl =
      'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/SHA256SUMS.txt',
  int? sizeBytes,
}) {
  return AppUpdateInfo(
    currentVersion: '1.0.7',
    latestVersion: '1.0.8',
    tagName: 'v1.0.8',
    releaseUrl:
        'https://github.com/AlirezaDelkhahi/fanoos/releases/tag/v1.0.8',
    recommendedAssetName: assetName,
    recommendedDownloadUrl: assetUrl,
    checksumsUrl: checksumsUrl,
    assets: <ReleaseAssetInfo>[
      ReleaseAssetInfo(
        name: assetName,
        downloadUrl: assetUrl,
        sizeBytes: sizeBytes,
      ),
      ReleaseAssetInfo(name: 'SHA256SUMS.txt', downloadUrl: checksumsUrl),
    ],
  );
}

class _StreamingFakeClient extends http.BaseClient {
  _StreamingFakeClient(this._handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
  _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _handler(request);
}

void main() {
  group('detectDesktopInstallTarget', () {
    test('returns unsupported for Android and macOS', () {
      expect(
        detectDesktopInstallTarget(platformOs: 'android').canSelfUpdate,
        isFalse,
      );
      expect(
        detectDesktopInstallTarget(platformOs: 'macos').canSelfUpdate,
        isFalse,
      );
    });

    test('detects Linux AppImage when APPIMAGE exists and dir is writable', () {
      final writable = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {'APPIMAGE': '/home/ali/Apps/Delfan.AppImage'},
        resolvedExecutable: '/tmp/.mount_delfan/usr/bin/delfan_linux',
        fileExists: (path) => path == '/home/ali/Apps/Delfan.AppImage',
        isDirWritable: (path) => path == '/home/ali/Apps',
      );
      expect(writable.kind, DesktopInstallKind.linuxAppImage);
      expect(writable.installPath, '/home/ali/Apps/Delfan.AppImage');

      final readOnly = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {'APPIMAGE': '/ro/Delfan.AppImage'},
        fileExists: (path) => path == '/ro/Delfan.AppImage',
        isDirWritable: (_) => false,
      );
      expect(readOnly.kind, DesktopInstallKind.unsupported);
    });

    test('detects Linux portable tarball vs .deb vs Arch /opt vs dev bundle', () {
      final portable = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {'DELFAN_APPDIR': '/home/ali/delfan-portable'},
        fileExists: (path) =>
            path == '/home/ali/delfan-portable/delfan-linux' ||
            path == '/home/ali/delfan-portable/usr/bin/delfan_linux',
        isDirWritable: (path) => path == '/home/ali/delfan-portable',
      );
      expect(portable.kind, DesktopInstallKind.linuxPortableTarball);
      expect(portable.installPath, '/home/ali/delfan-portable');

      final deb = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {},
        resolvedExecutable: '/opt/delfan-linux/usr/bin/delfan_linux',
        fileExists: (path) =>
            path == '/opt/delfan-linux/delfan-linux' ||
            path == '/opt/delfan-linux/usr/bin/delfan_linux',
        isDirWritable: (_) => false,
        isDebPackageInstalled: () => true,
        isExecutableAvailable: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
      );
      expect(deb.kind, DesktopInstallKind.linuxDebPackage);
      expect(deb.executableName, '/usr/bin/delfan-linux');

      final archOpt = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {},
        resolvedExecutable: '/opt/delfan-linux/usr/bin/delfan_linux',
        fileExists: (path) =>
            path == '/opt/delfan-linux/delfan-linux' ||
            path == '/opt/delfan-linux/usr/bin/delfan_linux',
        isDirWritable: (_) => false,
        isDebPackageInstalled: () => false,
      );
      expect(archOpt.kind, DesktopInstallKind.unsupported);

      final devBundle = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {},
        resolvedExecutable:
            '/home/ali/delfan-linux/build/linux/x64/release/bundle/delfan_linux',
        fileExists: (_) => true,
        isDirWritable: (_) => true,
      );
      expect(devBundle.kind, DesktopInstallKind.unsupported);

      final fanoosPortable = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {
          'FANOOS_APPDIR': '/home/ali/fanoos-portable',
          'DELFAN_APPDIR': '/home/ali/legacy-delfan',
        },
        fileExists: (path) =>
            path == '/home/ali/fanoos-portable/fanoos' ||
            path == '/home/ali/fanoos-portable/usr/bin/fanoos' ||
            path == '/home/ali/legacy-delfan/delfan-linux' ||
            path == '/home/ali/legacy-delfan/usr/bin/delfan_linux',
        isDirWritable: (path) => path == '/home/ali/fanoos-portable',
      );
      expect(fanoosPortable.kind, DesktopInstallKind.linuxPortableTarball);
      expect(fanoosPortable.installPath, '/home/ali/fanoos-portable');
      expect(fanoosPortable.executableName, 'fanoos');

      final fanoosDeb = detectDesktopInstallTarget(
        platformOs: 'linux',
        environment: const {},
        resolvedExecutable: '/opt/fanoos/usr/bin/fanoos',
        fileExists: (path) =>
            path == '/opt/fanoos/fanoos' ||
            path == '/opt/fanoos/usr/bin/fanoos',
        isDirWritable: (_) => false,
        isDebPackageInstalled: () => true,
        isExecutableAvailable: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
      );
      expect(fanoosDeb.kind, DesktopInstallKind.linuxDebPackage);
      expect(fanoosDeb.installPath, '/opt/fanoos');
      expect(fanoosDeb.executableName, '/usr/bin/fanoos');
    });

    test('detects Windows portable zip vs read-only vs dev build', () {
      final portable = detectDesktopInstallTarget(
        platformOs: 'windows',
        environment: const {},
        resolvedExecutable: r'C:\Users\Ali\Apps\Delfan\delfan.exe',
        fileExists: (path) =>
            path == r'C:\Users\Ali\Apps\Delfan\flutter_windows.dll',
        dirExists: (path) => path == r'C:\Users\Ali\Apps\Delfan\data',
        isDirWritable: (path) => path == r'C:\Users\Ali\Apps\Delfan',
      );
      expect(portable.kind, DesktopInstallKind.windowsPortable);
      expect(portable.installPath, r'C:\Users\Ali\Apps\Delfan');
      expect(portable.executableName, 'delfan.exe');

      final readOnly = detectDesktopInstallTarget(
        platformOs: 'windows',
        environment: const {},
        resolvedExecutable: r'C:\Program Files\Delfan\delfan.exe',
        fileExists: (_) => true,
        dirExists: (_) => true,
        isDirWritable: (_) => false,
      );
      expect(readOnly.kind, DesktopInstallKind.unsupported);

      final devBuild = detectDesktopInstallTarget(
        platformOs: 'windows',
        environment: const {},
        resolvedExecutable:
            r'C:\repo\build\windows\x64\runner\Release\delfan.exe',
        fileExists: (_) => true,
        dirExists: (_) => true,
        isDirWritable: (_) => true,
      );
      expect(devBuild.kind, DesktopInstallKind.unsupported);
    });
  });

  group('helpers', () {
    test('parseSha256Sums parses binary and text lines and ignores unsafe paths', () {
      final h1 = 'A' * 64;
      final h2 = 'b' * 64;
      final sums = parseSha256Sums(
        '# comment\n'
        '$h1  Delfan-Linux-x86_64.AppImage\n'
        '$h2 *delfan-1.0.8-windows-x64.zip\n'
        '${'c' * 64}  ../evil.AppImage\n'
        'not-a-valid-line\n',
      );
      expect(sums['Delfan-Linux-x86_64.AppImage'], 'a' * 64);
      expect(sums['delfan-1.0.8-windows-x64.zip'], 'b' * 64);
      expect(sums.length, 2);
    });

    test('isAllowedGitHubDownloadRedirectUrl enforces strict HTTPS GitHub hosts', () {
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://objects.githubusercontent.com/github-production-release-asset/123',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/asset',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/Delfan.AppImage',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'http://objects.githubusercontent.com/insecure',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://evil.example/Delfan.AppImage',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://githubusercontent.com/bare',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://evil.githubusercontent.com/asset',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://user@objects.githubusercontent.com/asset',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/github-production-release-asset/1467440743/616d1d2e-375f-4d13-8e0a-b493984d8fa2?sp=r&sv=2018-11-09&rsct=application%2Foctet-stream&sig=%2B8sjpkmr3Vf%2F%2BwIMK%3D&response-content-type=application%2Foctet-stream',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/github-production-release-asset/%2e%2e/secret?rsct=application%2Foctet-stream',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://evil.example/file?rsct=application%2Foctet-stream',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/a//b?rsct=application%2Foctet-stream',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/github-production-release-asset/%2E%2E/secret',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/a%2Fb/file',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/a%5Cb/file',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/dir/',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com:8443/a/b',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://release-assets.githubusercontent.com/a#%2e%2e?x=1',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.10/SHA256SUMS.txt?rsct=application%2Foctet-stream',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubDownloadRedirectUrl(
          'https://github.com/AlirezaDelkhahi/fanoos/releases/download/%2e%2e/SHA256SUMS.txt?rsct=application%2Foctet-stream',
        ),
        isFalse,
      );
    });

    test('follows realistic GitHub 302 redirect with percent-encoded query params', () async {
      final tmpDir = Directory.systemTemp.createTempSync('delfan_upd_redir_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });
      final appImage = File(p.join(tmpDir.path, 'Delfan.AppImage'))
        ..writeAsBytesSync(const <int>[1, 2, 3]);
      final payloadBytes = Uint8List.fromList(utf8.encode('fake-appimage-v108'));
      final checksumText =
          '${_sha256Hex(payloadBytes)}  Delfan-Linux-x86_64.AppImage\n';
      var redirectFollowed = false;

      final client = _StreamingFakeClient((request) async {
        final url = request.url.toString();
        if (url.endsWith('/SHA256SUMS.txt')) {
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode(checksumText)),
            200,
          );
        }
        if (url.endsWith('/Delfan-Linux-x86_64.AppImage')) {
          return http.StreamedResponse(
            const Stream<List<int>>.empty(),
            302,
            headers: const {
              'location':
                  'https://release-assets.githubusercontent.com/github-production-release-asset/1467440743/abc?rsct=application%2Foctet-stream&sig=%2B8sjpkmr3Vf%2F%2BwIMK%3D',
            },
          );
        }
        if (request.url.host == 'release-assets.githubusercontent.com') {
          redirectFollowed = true;
          return http.StreamedResponse(
            Stream<List<int>>.value(payloadBytes),
            200,
            contentLength: payloadBytes.length,
          );
        }
        return http.StreamedResponse(const Stream<List<int>>.empty(), 404);
      });

      final updater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxAppImage,
          installPath: appImage.path,
          executableName: appImage.path,
        ),
        httpClient: client,
        tempRoot: tmpDir,
        detachedProcessStarter: (_, _, {environment, includeParentEnvironment = true, workingDirectory}) async {},
        exitApp: (_) {},
      );

      await updater.downloadAndInstall(
        _sampleUpdate(
          assetName: 'Delfan-Linux-x86_64.AppImage',
          assetUrl:
              'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
          sizeBytes: payloadBytes.length,
        ),
        onProgress: (_) {},
        cancelToken: UpdateCancellationToken(),
      );
      expect(redirectFollowed, isTrue);
    });

    test('validateTarVerboseLine enforces safe entry types and link targets', () {
      expect(
        validateTarVerboseLine(
          '-rwxr-xr-x 0/0 123 2026-12-25 00:00 delfan-1.0.8/delfan-linux',
        ),
        isNull,
      );
      expect(
        validateTarVerboseLine(
          'drwxr-xr-x 0/0 0 2026-12-25 00:00 delfan-1.0.8/usr/lib/',
        ),
        isNull,
      );
      expect(
        validateTarVerboseLine(
          'lrwxrwxrwx 0/0 0 2026-12-25 00:00 delfan-1.0.8/usr/lib/libfoo.so -> libfoo.so.1',
        ),
        isNull,
      );
      expect(
        validateTarVerboseLine(
          'lrwxrwxrwx 0/0 0 2026-12-25 00:00 delfan/bad -> ../../etc/passwd',
        ),
        isNotNull,
      );
      expect(
        validateTarVerboseLine(
          'lrwxrwxrwx 0/0 0 2026-12-25 00:00 delfan/abs -> /etc/passwd',
        ),
        isNotNull,
      );
      expect(
        validateTarVerboseLine(
          'hrw-r--r-- 0/0 0 2026-12-25 00:00 delfan/hard link to /etc/passwd',
        ),
        isNotNull,
      );
      expect(
        validateTarVerboseLine(
          'crw-rw-rw- 0/0 1,3 2026-12-25 00:00 delfan/null',
        ),
        isNotNull,
      );
      expect(
        validateTarVerboseLine(
          'prw-r--r-- 0/0 0 2026-12-25 00:00 delfan/fifo',
        ),
        isNotNull,
      );
    });

    test('isSafeTarMemberPath rejects traversal, absolute, NUL, and drive paths', () {
      expect(isSafeTarMemberPath('delfan-1.0.8/usr/bin/delfan_linux'), isTrue);
      expect(isSafeTarMemberPath('../escape'), isFalse);
      expect(isSafeTarMemberPath('a/../../escape'), isFalse);
      expect(isSafeTarMemberPath('/etc/passwd'), isFalse);
      expect(isSafeTarMemberPath(r'\windows\system32'), isFalse);
      expect(isSafeTarMemberPath(r'C:\Windows\foo'), isFalse);
      expect(isSafeTarMemberPath('bad\u0000name'), isFalse);
      expect(isSafeTarMemberPath(''), isFalse);
    });

    test('buildCleanRelaunchEnvironment clears AppImage and libmpv overrides', () {
      final env = buildCleanRelaunchEnvironment(const <String, String>{
        'APPIMAGE': '/home/ali/Delfan.AppImage',
        'APPDIR': '/tmp/.mount_delfan',
        'OWD': '/home/ali',
        'ARGV0': './Delfan.AppImage',
        'DELFAN_APPDIR': '/tmp/.mount_delfan',
        'LIBMPV_LIBRARY_PATH': '/tmp/.mount_delfan/usr/lib/libmpv.so.2',
        'DELFAN_ORIG_LD_LIBRARY_PATH': '/usr/local/lib',
        'LD_LIBRARY_PATH': '/tmp/.mount_delfan/usr/lib:/usr/local/lib',
        'HOME': '/home/ali',
      });
      expect(env.containsKey('APPIMAGE'), isFalse);
      expect(env.containsKey('APPDIR'), isFalse);
      expect(env.containsKey('OWD'), isFalse);
      expect(env.containsKey('ARGV0'), isFalse);
      expect(env.containsKey('DELFAN_APPDIR'), isFalse);
      expect(env.containsKey('LIBMPV_LIBRARY_PATH'), isFalse);
      expect(env.containsKey('DELFAN_ORIG_LD_LIBRARY_PATH'), isFalse);
      expect(env['LD_LIBRARY_PATH'], '/usr/local/lib');
      expect(env['HOME'], '/home/ali');
    });
  });

  group('DesktopAppUpdater', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('delfan_updater_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('AppImage happy path follows 302 redirect, verifies SHA-256, chmods, swaps atomically, relaunches, exits', () async {
      final appImage = File(p.join(tempDir.path, 'Delfan-Linux-x86_64.AppImage'))
        ..writeAsStringSync('old-appimage');
      final newBytes = utf8.encode('new-appimage-binary-payload-v1.0.8');
      final newHash = _sha256Hex(newBytes);

      final client = _StreamingFakeClient((req) async {
        final u = req.url.toString();
        if (u.endsWith('/SHA256SUMS.txt')) {
          return http.StreamedResponse(
            Stream.value(utf8.encode('$newHash  Delfan-Linux-x86_64.AppImage\n')),
            200,
          );
        }
        if (u.startsWith('https://github.com/')) {
          return http.StreamedResponse(
            const Stream<List<int>>.empty(),
            302,
            headers: const {
              'location':
                  'https://objects.githubusercontent.com/releases/Delfan.AppImage',
            },
          );
        }
        if (u == 'https://objects.githubusercontent.com/releases/Delfan.AppImage') {
          return http.StreamedResponse(
            Stream.fromIterable([newBytes.sublist(0, 10), newBytes.sublist(10)]),
            200,
            contentLength: newBytes.length,
          );
        }
        return http.StreamedResponse(const Stream.empty(), 404);
      });

      final commands = <String>[];
      String? relaunchedExe;
      Map<String, String>? relaunchedEnv;
      int? exitedCode;

      final updater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxAppImage,
          installPath: appImage.path,
        ),
        httpClient: client,
        environment: const {
          'APPIMAGE': '/old/Delfan.AppImage',
          'APPDIR': '/tmp/.mount_old',
          'DELFAN_ORIG_LD_LIBRARY_PATH': '__UNSET__',
          'LD_LIBRARY_PATH': '/tmp/.mount_old/usr/lib',
        },
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async {
          commands.add('$exe ${args.join(' ')}');
          return ProcessResult(0, 0, '', '');
        },
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          relaunchedExe = exe;
          relaunchedEnv = environment;
        },
        exitApp: (code) => exitedCode = code,
      );

      final phases = <UpdateInstallPhase>[];
      final info = _sampleUpdate(
        assetName: 'Delfan-Linux-x86_64.AppImage',
        assetUrl:
            'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
        sizeBytes: newBytes.length,
      );
      await updater.downloadAndInstall(
        info,
        onProgress: (p) => phases.add(p.phase),
        cancelToken: UpdateCancellationToken(),
      );

      expect(appImage.readAsBytesSync(), newBytes);
      expect(commands.single, startsWith('chmod 0755 '));
      expect(relaunchedExe, appImage.path);
      expect(relaunchedEnv?.containsKey('APPIMAGE'), isFalse);
      expect(relaunchedEnv?.containsKey('LD_LIBRARY_PATH'), isFalse);
      expect(exitedCode, 0);
      expect(phases, containsAllInOrder([
        UpdateInstallPhase.downloading,
        UpdateInstallPhase.verifying,
        UpdateInstallPhase.installing,
        UpdateInstallPhase.completed,
      ]));
    });

    test('AppImage checksum mismatch preserves old binary and cleans up .part file', () async {
      final appImage = File(p.join(tempDir.path, 'Delfan.AppImage'))
        ..writeAsStringSync('keep-me');
      final badBytes = utf8.encode('corrupted-payload');

      final client = MockClient((req) async {
        if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
          return http.Response('${'0' * 64}  Delfan-Linux-x86_64.AppImage\n', 200);
        }
        return http.Response.bytes(badBytes, 200);
      });

      final updater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxAppImage,
          installPath: appImage.path,
        ),
        httpClient: client,
        exitApp: (_) => fail('must not exit on bad checksum'),
      );

      await expectLater(
        updater.downloadAndInstall(
          _sampleUpdate(
            assetName: 'Delfan-Linux-x86_64.AppImage',
            assetUrl:
                'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
          ),
          onProgress: (_) {},
          cancelToken: UpdateCancellationToken(),
        ),
        throwsA(isA<DelfanException>()),
      );

      expect(appImage.readAsStringSync(), 'keep-me');
      final remaining = tempDir.listSync().map((e) => p.basename(e.path)).toList();
      expect(remaining, <String>['Delfan.AppImage']);
    });

    test('rejects disallowed redirect host and insecure http redirect', () async {
      final appImage = File(p.join(tempDir.path, 'Delfan.AppImage'))
        ..writeAsStringSync('old');

      for (final badLocation in const [
        'https://evil.example/malware.AppImage',
        'http://objects.githubusercontent.com/plain-http',
      ]) {
        final client = _StreamingFakeClient((req) async {
          if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
            return http.StreamedResponse(
              const Stream<List<int>>.empty(),
              302,
              headers: {'location': badLocation},
            );
          }
          return http.StreamedResponse(const Stream.empty(), 404);
        });
        final updater = DesktopAppUpdater(
          installTarget: DesktopInstallTarget(
            kind: DesktopInstallKind.linuxAppImage,
            installPath: appImage.path,
          ),
          httpClient: client,
        );
        await expectLater(
          updater.downloadAndInstall(
            _sampleUpdate(
              assetName: 'Delfan-Linux-x86_64.AppImage',
              assetUrl:
                  'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
            ),
            onProgress: (_) {},
            cancelToken: UpdateCancellationToken(),
          ),
          throwsA(isA<DelfanException>()),
        );
      }
    });

    test('mid-download cancellation aborts stream and cleans up .part file', () async {
      final appImage = File(p.join(tempDir.path, 'Delfan.AppImage'))
        ..writeAsStringSync('old');
      final controller = StreamController<List<int>>();
      final token = UpdateCancellationToken();

      final client = _StreamingFakeClient((req) async {
        if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
          return http.StreamedResponse(
            Stream.value(utf8.encode('${'a' * 64}  Delfan-Linux-x86_64.AppImage\n')),
            200,
          );
        }
        return http.StreamedResponse(
          controller.stream,
          200,
          contentLength: 1000,
        );
      });

      final updater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxAppImage,
          installPath: appImage.path,
        ),
        httpClient: client,
      );

      final future = updater.downloadAndInstall(
        _sampleUpdate(
          assetName: 'Delfan-Linux-x86_64.AppImage',
          assetUrl:
              'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
        ),
        onProgress: (_) {},
        cancelToken: token,
      );

      controller.add(Uint8List(32));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      token.cancel();

      await expectLater(future, throwsA(isA<UpdateCancelledException>()));
      await controller.close();
      final remaining = tempDir.listSync().map((e) => p.basename(e.path)).toList();
      expect(remaining, <String>['Delfan.AppImage']);
    });

    test('Linux tarball rejects tar-slip entries and spawns positional /bin/sh updater on valid tarball', () async {
      final installRoot = Directory(p.join(tempDir.path, 'installed'))
        ..createSync();
      final stageWork = Directory(p.join(tempDir.path, 'work'))..createSync();

      // Test tar-slip rejection.
      final dummyBytes = utf8.encode('tarball');
      final dummyHash = _sha256Hex(dummyBytes);
      final slipUpdater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxPortableTarball,
          installPath: installRoot.path,
          executableName: 'delfan-linux',
        ),
        tempRoot: stageWork,
        httpClient: MockClient((req) async {
          if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
            return http.Response('$dummyHash  delfan-linux-1.0.8-linux-x64.tar.gz\n', 200);
          }
          return http.Response.bytes(dummyBytes, 200);
        }),
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async {
          if (exe == 'tar' && args.contains('-tvzf')) {
            return ProcessResult(
              0,
              0,
              '-rwxr-xr-x 0/0 10 2026-12-25 00:00 delfan/delfan-linux\n'
                  '-rw-r--r-- 0/0 10 2026-12-25 00:00 ../escape\n',
              '',
            );
          }
          return ProcessResult(0, 0, '', '');
        },
      );

      await expectLater(
        slipUpdater.downloadAndInstall(
          _sampleUpdate(
            assetName: 'delfan-linux-1.0.8-linux-x64.tar.gz',
            assetUrl:
                'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/delfan-linux-1.0.8-linux-x64.tar.gz',
          ),
          onProgress: (_) {},
          cancelToken: UpdateCancellationToken(),
        ),
        throwsA(isA<DelfanException>()),
      );

      // Build a real valid .tar.gz fixture.
      final fixtureParent = Directory(p.join(tempDir.path, 'fixture'))..createSync();
      final pkgRoot = Directory(p.join(fixtureParent.path, 'delfan-linux-1.0.8-linux-x64'))
        ..createSync();
      File(p.join(pkgRoot.path, 'delfan-linux')).writeAsStringSync('#!/bin/sh\n');
      final binDir = Directory(p.join(pkgRoot.path, 'usr', 'bin'))..createSync(recursive: true);
      File(p.join(binDir.path, 'delfan_linux')).writeAsStringSync('bin');
      final tarFile = File(p.join(tempDir.path, 'real.tar.gz'));
      final tarRes = Process.runSync(
        'tar',
        <String>['-czf', tarFile.path, '-C', fixtureParent.path, 'delfan-linux-1.0.8-linux-x64'],
      );
      expect(tarRes.exitCode, 0);
      final tarBytes = tarFile.readAsBytesSync();
      final tarHash = _sha256Hex(tarBytes);

      String? spawnedExe;
      List<String>? spawnedArgs;
      int? exitedCode;

      final validUpdater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxPortableTarball,
          installPath: installRoot.path,
          executableName: 'delfan-linux',
        ),
        tempRoot: stageWork,
        httpClient: MockClient((req) async {
          if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
            return http.Response('$tarHash  delfan-linux-1.0.8-linux-x64.tar.gz\n', 200);
          }
          return http.Response.bytes(tarBytes, 200);
        }),
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          spawnedExe = exe;
          spawnedArgs = args;
        },
        exitApp: (code) => exitedCode = code,
      );

      await validUpdater.downloadAndInstall(
        _sampleUpdate(
          assetName: 'delfan-linux-1.0.8-linux-x64.tar.gz',
          assetUrl:
              'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/delfan-linux-1.0.8-linux-x64.tar.gz',
        ),
        onProgress: (_) {},
        cancelToken: UpdateCancellationToken(),
      );

      expect(spawnedExe, '/bin/sh');
      expect(spawnedArgs?.length, 5);
      expect(spawnedArgs![2], installRoot.path);
      expect(File(spawnedArgs![0]).existsSync(), isTrue);
      expect(exitedCode, 0);

      // Verify Fanoos payload is accepted and script cleanly swaps legacy delfan-linux -> fanoos.
      final fanoosFixtureParent = Directory(p.join(tempDir.path, 'fanoos_fix'))..createSync();
      final fanoosPkgRoot = Directory(p.join(fanoosFixtureParent.path, 'fanoos-1.2.0-linux-x64'))
        ..createSync();
      File(p.join(fanoosPkgRoot.path, 'fanoos')).writeAsStringSync('#!/bin/sh\n');
      final fanoosBinDir = Directory(p.join(fanoosPkgRoot.path, 'usr', 'bin'))
        ..createSync(recursive: true);
      File(p.join(fanoosBinDir.path, 'fanoos')).writeAsStringSync('new-fanoos-bin');
      final fanoosTar = File(p.join(tempDir.path, 'fanoos.tar.gz'));
      final fanoosTarRes = Process.runSync(
        'tar',
        <String>['-czf', fanoosTar.path, '-C', fanoosFixtureParent.path, 'fanoos-1.2.0-linux-x64'],
      );
      expect(fanoosTarRes.exitCode, 0);
      final fanoosTarBytes = fanoosTar.readAsBytesSync();
      final fanoosTarHash = _sha256Hex(fanoosTarBytes);
      List<String>? fanoosArgs;
      final fanoosUpdater = DesktopAppUpdater(
        installTarget: DesktopInstallTarget(
          kind: DesktopInstallKind.linuxPortableTarball,
          installPath: installRoot.path,
          executableName: 'delfan-linux',
        ),
        tempRoot: stageWork,
        httpClient: MockClient((req) async {
          if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
            return http.Response('$fanoosTarHash  fanoos-1.2.0-linux-x64.tar.gz\n', 200);
          }
          return http.Response.bytes(fanoosTarBytes, 200);
        }),
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          fanoosArgs = args;
        },
        exitApp: (_) {},
      );
      await fanoosUpdater.downloadAndInstall(
        _sampleUpdate(
          assetName: 'fanoos-1.2.0-linux-x64.tar.gz',
          assetUrl:
              'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.2.0/fanoos-1.2.0-linux-x64.tar.gz',
        ),
        onProgress: (_) {},
        cancelToken: UpdateCancellationToken(),
      );
      expect(fanoosArgs, isNotNull);
      final swapTemp = Directory(p.join(tempDir.path, 'swap_tmp'))..createSync();
      final swapInstall = Directory(p.join(tempDir.path, 'swap_install'))..createSync();
      File(p.join(swapInstall.path, 'delfan-linux')).writeAsStringSync('#!/bin/sh\necho old\n');
      final oldUsrBin = Directory(p.join(swapInstall.path, 'usr', 'bin'))..createSync(recursive: true);
      File(p.join(oldUsrBin.path, 'delfan_linux')).writeAsStringSync('old-bin');
      final swapPayload = Directory(p.join(swapTemp.path, 'payload'))..createSync();
      final newLauncher = File(p.join(swapPayload.path, 'fanoos'))..writeAsStringSync('#!/bin/sh\necho new\n');
      Process.runSync('chmod', ['0755', newLauncher.path]);
      final newUsrBin = Directory(p.join(swapPayload.path, 'usr', 'bin'))..createSync(recursive: true);
      File(p.join(newUsrBin.path, 'fanoos')).writeAsStringSync('new-bin');
      final swapScript = File(p.join(swapTemp.path, 'apply.sh'))
        ..writeAsStringSync(buildLinuxTarballUpdaterScript());
      final swapRun = Process.runSync('/bin/sh', [
        swapScript.path,
        '999999',
        swapInstall.path,
        swapPayload.path,
        swapTemp.path,
      ]);
      expect(swapRun.exitCode, 0, reason: swapRun.stderr.toString());
      expect(File(p.join(swapInstall.path, 'fanoos')).existsSync(), isTrue);
      expect(File(p.join(swapInstall.path, 'usr', 'bin', 'fanoos')).readAsStringSync(), 'new-bin');
      expect(swapTemp.existsSync(), isFalse);
    });

    test('Linux .deb runs pkexec apt-get, handles exit 126 cancel, and falls back to xdg-open', () async {
      final debBytes = utf8.encode('fake-deb-package');
      final debHash = _sha256Hex(debBytes);
      final workDir = Directory(p.join(tempDir.path, 'deb_work'))..createSync();
      final info = _sampleUpdate(
        assetName: 'delfan-linux_1.0.8_amd64.deb',
        assetUrl:
            'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/delfan-linux_1.0.8_amd64.deb',
      );

      MockClient makeClient() => MockClient((req) async {
        if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
          return http.Response('$debHash  delfan-linux_1.0.8_amd64.deb\n', 200);
        }
        return http.Response.bytes(debBytes, 200);
      });

      // Exit 126 -> UpdateCancelledException & cleans up temp dir.
      final cancelUpdater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxDebPackage,
          installPath: '/opt/delfan-linux',
          executableName: '/usr/bin/delfan-linux',
        ),
        tempRoot: workDir,
        httpClient: makeClient(),
        executableResolver: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async {
          if (exe == '/usr/bin/pkexec') {
            expect(args.sublist(0, 4), <String>[
              '/usr/bin/apt-get',
              'install',
              '-y',
              '--',
            ]);
            return ProcessResult(0, 126, '', 'dismissed');
          }
          return ProcessResult(0, 0, '', '');
        },
      );
      await expectLater(
        cancelUpdater.downloadAndInstall(
          info,
          onProgress: (_) {},
          cancelToken: UpdateCancellationToken(),
        ),
        throwsA(isA<UpdateCancelledException>()),
      );
      expect(workDir.listSync(), isEmpty);

      // Exit 127 -> DelfanException (not silent cancel) & cleans up temp dir.
      final polkitFailUpdater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxDebPackage,
          installPath: '/opt/delfan-linux',
          executableName: '/usr/bin/delfan-linux',
        ),
        tempRoot: workDir,
        httpClient: makeClient(),
        executableResolver: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async {
          if (exe == '/usr/bin/pkexec') {
            return ProcessResult(0, 127, '', 'no polkit agent');
          }
          return ProcessResult(0, 0, '', '');
        },
      );
      await expectLater(
        polkitFailUpdater.downloadAndInstall(
          info,
          onProgress: (_) {},
          cancelToken: UpdateCancellationToken(),
        ),
        throwsA(isA<DelfanException>()),
      );
      expect(workDir.listSync(), isEmpty);

      // Failed chmod aborts before pkexec apt-get.
      final chmodFailUpdater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxDebPackage,
          installPath: '/opt/delfan-linux',
          executableName: '/usr/bin/delfan-linux',
        ),
        tempRoot: workDir,
        httpClient: makeClient(),
        executableResolver: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async {
          if (exe == 'chmod') {
            return ProcessResult(0, 1, '', 'chmod denied');
          }
          fail('must not invoke $exe after chmod failure');
        },
      );
      await expectLater(
        chmodFailUpdater.downloadAndInstall(
          info,
          onProgress: (_) {},
          cancelToken: UpdateCancellationToken(),
        ),
        throwsA(isA<DelfanException>()),
      );
      expect(workDir.listSync(), isEmpty);

      // Exit 0 -> cleans up temp dir BEFORE exitApp(0) (since exit(0) skips finally).
      String? relaunched;
      int? exitedCode;
      List<FileSystemEntity>? remainingAtExit;
      final okUpdater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxDebPackage,
          installPath: '/opt/delfan-linux',
          executableName: '/usr/bin/delfan-linux',
        ),
        tempRoot: workDir,
        httpClient: makeClient(),
        fileExists: (_) => false,
        executableResolver: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async =>
            ProcessResult(0, 0, '', ''),
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          relaunched = exe;
        },
        exitApp: (code) {
          remainingAtExit = workDir.listSync();
          exitedCode = code;
        },
      );
      await okUpdater.downloadAndInstall(
        info,
        onProgress: (_) {},
        cancelToken: UpdateCancellationToken(),
      );
      expect(relaunched, '/usr/bin/delfan-linux');
      expect(exitedCode, 0);
      expect(remainingAtExit, isEmpty);

      // When /usr/bin/fanoos exists after upgrading legacy .deb, relaunch /usr/bin/fanoos.
      String? upgradedRelaunched;
      final upgradedDebUpdater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxDebPackage,
          installPath: '/opt/delfan-linux',
          executableName: '/usr/bin/delfan-linux',
        ),
        tempRoot: workDir,
        httpClient: makeClient(),
        fileExists: (path) => path == '/usr/bin/fanoos',
        executableResolver: (name) =>
            name == 'pkexec' || name == 'apt-get' ? '/usr/bin/$name' : null,
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async =>
            ProcessResult(0, 0, '', ''),
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          upgradedRelaunched = exe;
        },
        exitApp: (_) {},
      );
      await upgradedDebUpdater.downloadAndInstall(
        info,
        onProgress: (_) {},
        cancelToken: UpdateCancellationToken(),
      );
      expect(upgradedRelaunched, '/usr/bin/fanoos');

      // No pkexec -> falls back to xdg-open and keeps .deb on disk.
      String? openedBy;
      List<String>? openedArgs;
      final fallbackPhases = <UpdateInstallPhase>[];
      final fallbackUpdater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxDebPackage,
          installPath: '/opt/delfan-linux',
          executableName: '/usr/bin/delfan-linux',
        ),
        tempRoot: workDir,
        httpClient: makeClient(),
        executableResolver: (name) => name == 'xdg-open' ? '/usr/bin/xdg-open' : null,
        processRunner: (exe, args, {environment, includeParentEnvironment = true}) async =>
            ProcessResult(0, 0, '', ''),
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          openedBy = exe;
          openedArgs = args;
        },
        exitApp: (_) => fail('should not exit on xdg-open fallback'),
      );
      await fallbackUpdater.downloadAndInstall(
        info,
        onProgress: (p) => fallbackPhases.add(p.phase),
        cancelToken: UpdateCancellationToken(),
      );
      expect(openedBy, '/usr/bin/xdg-open');
      expect(File(openedArgs!.single).existsSync(), isTrue);
      expect(fallbackPhases.last, UpdateInstallPhase.completed);
    });

    test('Windows portable zip writes safe param PowerShell script and launches detached', () async {
      final zipBytes = utf8.encode('fake-windows-zip');
      final zipHash = _sha256Hex(zipBytes);
      final workDir = Directory(p.join(tempDir.path, 'win_work'))..createSync();

      String? spawnedExe;
      List<String>? spawnedArgs;
      int? exitedCode;

      final updater = DesktopAppUpdater(
        installTarget: const DesktopInstallTarget(
          kind: DesktopInstallKind.windowsPortable,
          installPath: r'C:\Users\Ali\Apps\Delfan',
          executableName: 'delfan.exe',
        ),
        tempRoot: workDir,
        httpClient: MockClient((req) async {
          if (req.url.toString().endsWith('/SHA256SUMS.txt')) {
            return http.Response('$zipHash  delfan-1.0.8-windows-x64.zip\n', 200);
          }
          return http.Response.bytes(zipBytes, 200);
        }),
        environment: const {},
        executableResolver: (name) =>
            name == 'powershell.exe' ? 'powershell.exe' : null,
        detachedProcessStarter: (exe, args, {environment, includeParentEnvironment = true, workingDirectory}) async {
          spawnedExe = exe;
          spawnedArgs = args;
        },
        exitApp: (code) => exitedCode = code,
      );

      await updater.downloadAndInstall(
        _sampleUpdate(
          assetName: 'delfan-1.0.8-windows-x64.zip',
          assetUrl:
              'https://github.com/AlirezaDelkhahi/fanoos/releases/download/v1.0.8/delfan-1.0.8-windows-x64.zip',
        ),
        onProgress: (_) {},
        cancelToken: UpdateCancellationToken(),
      );

      expect(spawnedExe, 'powershell.exe');
      expect(spawnedArgs, isNotNull);
      final fileFlagIdx = spawnedArgs!.indexOf('-File');
      expect(fileFlagIdx, greaterThan(0));
      final scriptPath = spawnedArgs![fileFlagIdx + 1];
      final scriptText = File(scriptPath).readAsStringSync();
      expect(scriptText, contains('param('));
      expect(scriptText, contains('StartsWith(\$stageFull'));
      expect(scriptText, contains(r'.fanoos-update-backup'));
      expect(scriptText, contains(r"$candidateNames = @($ExeName, 'fanoos.exe', 'delfan.exe')"));
      expect(scriptText, contains(r"($launchExeName -ne $ExeName) -and ($ExeName -ieq 'delfan.exe')"));
      expect(scriptText, contains(r'$exePath = Join-Path $InstallDir $launchExeName'));
      expect(scriptText, contains(r'Get-ChildItem -LiteralPath $payloadDir -Force'));
      expect(scriptText, contains(r'Copy-Item -LiteralPath $item.FullName'));
      expect(scriptText, isNot(contains(r'Copy-Item -Path')));
      expect(scriptText, isNot(contains(r'C:\Users\Ali\Apps\Delfan')));
      expect(spawnedArgs![fileFlagIdx + 4], r'C:\Users\Ali\Apps\Delfan');
      expect(spawnedArgs![fileFlagIdx + 6], 'delfan.exe');
      expect(exitedCode, 0);
    });
  });
}
