import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'app_version.dart';
import 'desktop_install_detector.dart';
import 'update_checker_interface.dart';

final RegExp _unsafeUrlCharsRegex = RegExp(r'[\x00-\x20\x7f"\\]');
final RegExp _encodedTraversalRegex = RegExp(
  r'%(?:2e|2f|5c)',
  caseSensitive: false,
);

bool isAllowedGitHubReleaseUrl(
  String rawUrl, {
  String repoSlug = githubRepoSlug,
}) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty || _unsafeUrlCharsRegex.hasMatch(trimmed)) {
    return false;
  }
  final withoutQuery = trimmed.split(RegExp(r'[?#]')).first;
  if (_encodedTraversalRegex.hasMatch(withoutQuery)) {
    return false;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443) ||
      uri.host.toLowerCase() != 'github.com') {
    return false;
  }

  final slugParts = repoSlug
      .split('/')
      .map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toList();
  if (slugParts.length != 2) {
    return false;
  }

  // Reject any dot segments or empty interior segments in the raw path.
  final rawPath = uri.path;
  if (!rawPath.startsWith('/')) {
    return false;
  }
  final rawSegments = rawPath.substring(1).split('/');
  if (rawSegments.length < 4) {
    return false;
  }
  for (final seg in rawSegments) {
    if (seg.isEmpty || seg == '.' || seg == '..') {
      return false;
    }
  }
  return rawSegments[0].toLowerCase() == slugParts[0] &&
      rawSegments[1].toLowerCase() == slugParts[1] &&
      rawSegments[2].toLowerCase() == 'releases';
}

({String name, String downloadUrl}) pickPlatformReleaseAsset(
  List<dynamic> assets, {
  required String platformOs,
  DesktopInstallKind? installKind,
  String repoSlug = githubRepoSlug,
}) {
  final parsed = <({String name, String url})>[];
  for (final raw in assets) {
    if (raw is! Map) continue;
    final name = (raw['name'] ?? '').toString().trim();
    final url = (raw['browser_download_url'] ?? '').toString().trim();
    if (name.isEmpty ||
        !isAllowedGitHubReleaseUrl(url, repoSlug: repoSlug)) {
      continue;
    }
    parsed.add((name: name, url: url));
  }
  if (parsed.isEmpty) {
    return (name: '', downloadUrl: '');
  }

  ({String name, String url})? findFirst(bool Function(String lower) match) {
    for (final a in parsed) {
      if (match(a.name.toLowerCase())) {
        return a;
      }
    }
    return null;
  }

  final os = platformOs.toLowerCase();
  ({String name, String url})? chosen;
  if (os == 'android') {
    chosen =
        findFirst((n) => n.contains('android-arm64-v8a') && n.endsWith('.apk')) ??
        findFirst((n) => n.contains('android-universal') && n.endsWith('.apk')) ??
        findFirst((n) => n.endsWith('.apk'));
  } else if (os == 'windows') {
    chosen =
        findFirst((n) => n.contains('windows-x64') && n.endsWith('.zip')) ??
        findFirst((n) => n.endsWith('.zip')) ??
        findFirst((n) => n.endsWith('.exe'));
  } else if (os == 'linux') {
    switch (installKind) {
      case DesktopInstallKind.linuxPortableTarball:
        chosen =
            findFirst((n) => n.contains('linux-x64') && n.endsWith('.tar.gz')) ??
            findFirst((n) => n.endsWith('.appimage')) ??
            findFirst((n) => n.endsWith('_amd64.deb'));
      case DesktopInstallKind.linuxDebPackage:
        chosen =
            findFirst((n) => n.endsWith('_amd64.deb')) ??
            findFirst((n) => n.endsWith('.appimage')) ??
            findFirst((n) => n.contains('linux-x64') && n.endsWith('.tar.gz'));
      case DesktopInstallKind.linuxAppImage:
      case DesktopInstallKind.windowsPortable:
      case DesktopInstallKind.unsupported:
      case null:
        chosen =
            findFirst((n) => n.endsWith('.appimage')) ??
            findFirst((n) => n.endsWith('_amd64.deb')) ??
            findFirst((n) => n.contains('linux-x64') && n.endsWith('.tar.gz'));
    }
  }

  if (chosen == null) {
    return (name: '', downloadUrl: '');
  }
  return (name: chosen.name, downloadUrl: chosen.url);
}

class GitHubUpdateChecker implements UpdateCheckerInterface {
  GitHubUpdateChecker({
    http.Client? client,
    this.repoSlug = githubRepoSlug,
    this.currentVersion = appVersionName,
    String? platformOs,
    this.installKind,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _platformOs = platformOs ?? Platform.operatingSystem;

  final http.Client _client;
  final bool _ownsClient;
  final String repoSlug;
  final String _platformOs;
  final DesktopInstallKind? installKind;
  final Duration timeout;

  @override
  final String currentVersion;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async {
    final apiUrl = Uri.parse(
      'https://api.github.com/repos/$repoSlug/releases/latest',
    );
    try {
      final response = await _client
          .get(
            apiUrl,
            headers: <String, String>{
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'Delfan/$currentVersion',
            },
          )
          .timeout(timeout);

      if (response.statusCode != 200) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return null;
      }
      final tag = (decoded['tag_name'] ?? '').toString().trim();
      if (tag.isEmpty) {
        return null;
      }
      final latestVersion =
          tag.startsWith('v') || tag.startsWith('V') ? tag.substring(1) : tag;
      final rawHtmlUrl = (decoded['html_url'] ?? '').toString().trim();
      final releaseUrl = isAllowedGitHubReleaseUrl(
            rawHtmlUrl,
            repoSlug: repoSlug,
          )
          ? rawHtmlUrl
          : 'https://github.com/$repoSlug/releases/latest';

      final rawAssets = decoded['assets'];
      final parsedAssets = <ReleaseAssetInfo>[];
      var checksumsUrl = '';
      if (rawAssets is List) {
        for (final raw in rawAssets) {
          if (raw is! Map) continue;
          final name = (raw['name'] ?? '').toString().trim();
          final url = (raw['browser_download_url'] ?? '').toString().trim();
          if (name.isEmpty ||
              !isAllowedGitHubReleaseUrl(url, repoSlug: repoSlug)) {
            continue;
          }
          final rawSize = raw['size'];
          final sizeBytes = rawSize is int
              ? rawSize
              : int.tryParse((rawSize ?? '').toString());
          parsedAssets.add(
            ReleaseAssetInfo(
              name: name,
              downloadUrl: url,
              sizeBytes: (sizeBytes != null && sizeBytes > 0) ? sizeBytes : null,
            ),
          );
          if (name.toLowerCase() == 'sha256sums.txt' && checksumsUrl.isEmpty) {
            checksumsUrl = url;
          }
        }
      }
      final asset = rawAssets is List
          ? pickPlatformReleaseAsset(
              rawAssets,
              platformOs: _platformOs,
              installKind: installKind,
              repoSlug: repoSlug,
            )
          : (name: '', downloadUrl: '');

      var notes = (decoded['body'] ?? '').toString().trim();
      if (notes.length > 500) {
        notes = '${notes.substring(0, 500).trimRight()}...';
      }

      final publishedAt = DateTime.tryParse(
        (decoded['published_at'] ?? '').toString(),
      )?.toUtc();

      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        tagName: tag,
        releaseUrl: releaseUrl,
        recommendedAssetName: asset.name,
        recommendedDownloadUrl: asset.downloadUrl,
        checksumsUrl: checksumsUrl,
        assets: List<ReleaseAssetInfo>.unmodifiable(parsedAssets),
        releaseNotes: notes,
        publishedAt: publishedAt,
      );
    } on Object {
      return null;
    }
  }

  @override
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
