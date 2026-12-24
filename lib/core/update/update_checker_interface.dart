import 'app_version.dart';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.releaseUrl,
    this.recommendedAssetName = '',
    this.recommendedDownloadUrl = '',
    this.releaseNotes = '',
    this.publishedAt,
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String releaseUrl;
  final String recommendedAssetName;
  final String recommendedDownloadUrl;
  final String releaseNotes;
  final DateTime? publishedAt;

  bool get hasUpdate => compareSemVer(latestVersion, currentVersion) > 0;
  String get bestActionUrl =>
      recommendedDownloadUrl.isNotEmpty ? recommendedDownloadUrl : releaseUrl;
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
