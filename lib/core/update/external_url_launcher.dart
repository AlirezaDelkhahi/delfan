import 'dart:io';

import 'package:flutter/services.dart';

import '../player/download_handoff.dart'
    show isAllowedImdbUrl, isSafeExternalHttpUrl;
import 'github_update_checker.dart';

abstract interface class ExternalUrlLauncherInterface {
  Future<bool> openUrl(String url);
  Future<bool> openImdbUrl(String url);
  Future<bool> openDownloadUrl(String url, {String? title});
}

class PlatformExternalUrlLauncher implements ExternalUrlLauncherInterface {
  const PlatformExternalUrlLauncher();

  static const MethodChannel _channel = MethodChannel(
    'com.delfan/external_player',
  );

  @override
  Future<bool> openUrl(String url) async {
    final clean = url.trim();
    if (!isAllowedGitHubReleaseUrl(clean)) {
      return false;
    }
    return _launchPlatformUrl(clean, androidMethod: 'openUrl');
  }

  @override
  Future<bool> openImdbUrl(String url) async {
    final clean = url.trim();
    if (!isAllowedImdbUrl(clean)) {
      return false;
    }
    return _launchPlatformUrl(clean, androidMethod: 'openImdbUrl');
  }

  @override
  Future<bool> openDownloadUrl(String url, {String? title}) async {
    final clean = url.trim();
    if (!isSafeExternalHttpUrl(clean)) {
      return false;
    }
    return _launchPlatformUrl(
      clean,
      androidMethod: 'openDownloadUrl',
      title: title,
    );
  }

  Future<bool> _launchPlatformUrl(
    String clean, {
    required String androidMethod,
    String? title,
  }) async {
    try {
      if (Platform.isAndroid) {
        final cleanTitle = title?.trim();
        final args = <String, String>{
          'url': clean,
          if (androidMethod == 'openDownloadUrl' &&
              cleanTitle != null &&
              cleanTitle.isNotEmpty)
            'title': cleanTitle,
        };
        final ok = await _channel.invokeMethod<bool>(androidMethod, args);
        return ok == true;
      }
      if (Platform.isLinux) {
        await Process.start(
          'xdg-open',
          <String>[clean],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isWindows) {
        await Process.start(
          'rundll32',
          <String>['url.dll,FileProtocolHandler', clean],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      return false;
    } on Object {
      return false;
    }
  }
}
