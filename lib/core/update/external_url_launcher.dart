import 'dart:io';

import 'package:flutter/services.dart';

import 'github_update_checker.dart';

abstract interface class ExternalUrlLauncherInterface {
  Future<bool> openUrl(String url);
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
    try {
      if (Platform.isAndroid) {
        final ok = await _channel.invokeMethod<bool>(
          'openUrl',
          <String, String>{'url': clean},
        );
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
