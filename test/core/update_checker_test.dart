import 'dart:convert';

import 'package:delfan_linux/core/update/app_version.dart';
import 'package:delfan_linux/core/update/desktop_install_detector.dart';
import 'package:delfan_linux/core/update/github_update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('compareSemVer', () {
    test('handles prefixes, build metadata, numeric order, and pre-release', () {
      expect(compareSemVer('v1.0.5', '1.0.4'), greaterThan(0));
      expect(compareSemVer('1.10.0', '1.2.9'), greaterThan(0));
      expect(compareSemVer('1.0.5+10', 'v1.0.5'), 0);
      expect(compareSemVer('1.0.5', '1.0.5-beta.1'), greaterThan(0));
      expect(compareSemVer('1.0.5-beta.2', '1.0.5-beta.1'), greaterThan(0));
      expect(compareSemVer('1.0.4', '1.0.5'), lessThan(0));
    });
  });

  group('isAllowedGitHubReleaseUrl', () {
    test('allows only strict HTTPS release URLs under the repo on github.com', () {
      expect(
        isAllowedGitHubReleaseUrl(
          'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan.apk',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://github.com/AlirezaDelkhahi/delfan/releases/tag/v1.0.6',
        ),
        isTrue,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://objects.githubusercontent.com/github-production-release-asset/abc',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://github.com/AlirezaDelkhahi/delfan/../../evil/repo/releases/download/v1/malware.apk',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://github.com/AlirezaDelkhahi/delfan/%2e%2e/%2e%2e/evil/repo/releases/tag/v1',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://user@github.com/AlirezaDelkhahi/delfan/releases/tag/v1.0.6',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://github.com:8443/AlirezaDelkhahi/delfan/releases/tag/v1.0.6',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'https://github.com/AlirezaDelkhahi/delfan/issues/1',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl(
          'http://github.com/AlirezaDelkhahi/delfan/releases/tag/v1.0.6',
        ),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl('https://github.com/other/repo/releases/latest'),
        isFalse,
      );
      expect(
        isAllowedGitHubReleaseUrl('https://evil.example/delfan.apk'),
        isFalse,
      );
    });
  });

  group('pickPlatformReleaseAsset', () {
    const assets = <Map<String, dynamic>>[
      {
        'name': 'delfan-1.0.6-android-armeabi-v7a.apk',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan-1.0.6-android-armeabi-v7a.apk',
      },
      {
        'name': 'delfan-1.0.6-android-arm64-v8a.apk',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan-1.0.6-android-arm64-v8a.apk',
      },
      {
        'name': 'delfan-1.0.6-android-universal.apk',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan-1.0.6-android-universal.apk',
      },
      {
        'name': 'delfan-1.0.6-windows-x64.zip',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan-1.0.6-windows-x64.zip',
      },
      {
        'name': 'delfan-linux_1.0.6_amd64.deb',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan-linux_1.0.6_amd64.deb',
      },
      {
        'name': 'delfan-linux-1.0.6-linux-x64.tar.gz',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/delfan-linux-1.0.6-linux-x64.tar.gz',
      },
      {
        'name': 'Delfan-Linux-x86_64.AppImage',
        'browser_download_url':
            'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/Delfan-Linux-x86_64.AppImage',
      },
      {
        'name': 'malicious.AppImage',
        'browser_download_url': 'https://evil.example/malicious.AppImage',
      },
    ];

    test('selects preferred asset per OS and ignores disallowed URLs', () {
      expect(
        pickPlatformReleaseAsset(assets, platformOs: 'android').name,
        'delfan-1.0.6-android-arm64-v8a.apk',
      );
      expect(
        pickPlatformReleaseAsset(assets, platformOs: 'windows').name,
        'delfan-1.0.6-windows-x64.zip',
      );
      expect(
        pickPlatformReleaseAsset(assets, platformOs: 'linux').name,
        'Delfan-Linux-x86_64.AppImage',
      );
      expect(
        pickPlatformReleaseAsset(
          assets,
          platformOs: 'linux',
          installKind: DesktopInstallKind.linuxPortableTarball,
        ).name,
        'delfan-linux-1.0.6-linux-x64.tar.gz',
      );
      expect(
        pickPlatformReleaseAsset(
          assets,
          platformOs: 'linux',
          installKind: DesktopInstallKind.linuxDebPackage,
        ).name,
        'delfan-linux_1.0.6_amd64.deb',
      );
      expect(
        pickPlatformReleaseAsset(
          assets,
          platformOs: 'linux',
          installKind: DesktopInstallKind.linuxAppImage,
        ).name,
        'Delfan-Linux-x86_64.AppImage',
      );
    });
  });

  group('GitHubUpdateChecker', () {
    test('parses latest release update and detects up-to-date state', () async {
      final mockClient = MockClient((req) async {
        expect(req.headers['Accept'], 'application/vnd.github+json');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'tag_name': 'v1.0.6',
            'html_url':
                'https://github.com/AlirezaDelkhahi/delfan/releases/tag/v1.0.6',
            'body': 'Release notes line',
            'published_at': '2026-12-25T00:00:00Z',
            'assets': [
              {
                'name': 'Delfan-Linux-x86_64.AppImage',
                'size': 99000111,
                'browser_download_url':
                    'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/Delfan-Linux-x86_64.AppImage',
              },
              {
                'name': 'SHA256SUMS.txt',
                'size': 512,
                'browser_download_url':
                    'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/SHA256SUMS.txt',
              },
              {
                'name': 'disallowed.AppImage',
                'size': 123,
                'browser_download_url': 'https://evil.example/disallowed.AppImage',
              },
            ],
          }),
          200,
        );
      });

      final checker = GitHubUpdateChecker(
        client: mockClient,
        currentVersion: '1.0.5',
        platformOs: 'linux',
      );
      final info = await checker.checkForUpdate();
      expect(info, isNotNull);
      expect(info!.hasUpdate, isTrue);
      expect(info.latestVersion, '1.0.6');
      expect(info.recommendedAssetName, 'Delfan-Linux-x86_64.AppImage');
      expect(
        info.checksumsUrl,
        'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.6/SHA256SUMS.txt',
      );
      expect(info.assets.length, 2);
      expect(info.assets.first.sizeBytes, 99000111);

      final sameVersionChecker = GitHubUpdateChecker(
        client: mockClient,
        currentVersion: '1.0.6',
        platformOs: 'linux',
      );
      final sameInfo = await sameVersionChecker.checkForUpdate();
      expect(sameInfo, isNotNull);
      expect(sameInfo!.hasUpdate, isFalse);
    });

    test('fails open gracefully on HTTP 404 or 429', () async {
      final client = MockClient((_) async => http.Response('rate limited', 429));
      final checker = GitHubUpdateChecker(
        client: client,
        currentVersion: '1.0.5',
        platformOs: 'android',
      );
      expect(await checker.checkForUpdate(), isNull);
    });
  });
}
