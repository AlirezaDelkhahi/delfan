import '../api/models/media_details.dart';

enum ExternalPlayerTarget {
  vlc,
  mpv,
  custom,
}

class ExternalLaunchResult {
  const ExternalLaunchResult({
    required this.executable,
    required this.args,
    required this.resolvedStreamUrl,
    this.subtitleTempPath,
  });

  final String executable;
  final List<String> args;
  final String resolvedStreamUrl;
  final String? subtitleTempPath;
}

abstract interface class ExternalPlayerInterface {
  String? resolveExecutable(String executableName);

  Future<ExternalLaunchResult> launch({
    required ExternalPlayerTarget target,
    required MediaLink link,
    required CdnRewriteParts cdn,
    String? subtitleUrl,
    String? mediaTitle,
    String? customExecutablePath,
    bool isLoggedIn = false,
    bool isVip = false,
  });

  void close();
}
