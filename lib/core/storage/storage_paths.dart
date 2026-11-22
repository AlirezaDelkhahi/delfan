import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'config_store.dart';
import 'history_store.dart';

Future<({String configPath, String historyPath})> resolveStoragePaths({
  bool? isMobileOverride,
  Future<Directory> Function()? supportDirProvider,
}) async {
  final isMobile = isMobileOverride ?? (Platform.isAndroid || Platform.isIOS);
  if (isMobile) {
    final dir = await (supportDirProvider ?? getApplicationSupportDirectory)();
    return (
      configPath: p.join(dir.path, 'config.json'),
      historyPath: p.join(dir.path, 'history.json'),
    );
  }
  return (
    configPath: defaultConfigFilePath(),
    historyPath: defaultHistoryFilePath(),
  );
}

Future<Directory?> resolveSubtitleCacheDir({
  bool? isMobileOverride,
  Future<Directory> Function()? tempDirProvider,
}) async {
  final isMobile = isMobileOverride ?? (Platform.isAndroid || Platform.isIOS);
  if (!isMobile) {
    return null;
  }
  final dir = await (tempDirProvider ?? getTemporaryDirectory)();
  return Directory(p.join(dir.path, 'delfan-subs'));
}
