import 'app_version.dart';

class ReleaseAssetInfo {
  const ReleaseAssetInfo({
    required this.name,
    required this.downloadUrl,
    this.sizeBytes,
  });

  final String name;
  final String downloadUrl;
  final int? sizeBytes;
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseUrl,
    this.recommendedAssetName = '',
    this.recommendedDownloadUrl = '',
    this.checksumsUrl = '',
    this.assets = const <ReleaseAssetInfo>[],
    this.releaseNotes = '',
    this.publishedAt,
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseUrl;
  final String recommendedAssetName;
  final String recommendedDownloadUrl;
  final String checksumsUrl;
  final List<ReleaseAssetInfo> assets;
  final String releaseNotes;
  final DateTime? publishedAt;

  bool get hasUpdate => compareSemVer(latestVersion, currentVersion) > 0;
  String get bestActionUrl =>
      recommendedDownloadUrl.isNotEmpty ? recommendedDownloadUrl : releaseUrl;

  ReleaseAssetInfo? findAsset(bool Function(String lowerName) predicate) {
    for (final asset in assets) {
      if (predicate(asset.name.toLowerCase())) {
        return asset;
      }
    }
    return null;
  }
}

abstract interface class UpdateCheckerInterface {
  String get currentVersion;
  Future<AppUpdateInfo?> checkForUpdate();
  void close();
}

class NoopUpdateChecker implements UpdateCheckerInterface {
  const NoopUpdateChecker({this.currentVersion = appVersionName});

  @override
  final String currentVersion;

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => null;

  @override
  void close() {}
}
