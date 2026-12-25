import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'config_store.dart';
import 'content_exclusion_store.dart';
import 'history_store.dart';
import 'library_store.dart';

Future<
  ({
    String configPath,
    String historyPath,
    String libraryPath,
    String excludedIdsPath,
  })
>
resolveStoragePaths({
  bool? isMobileOverride,
  bool? useAppSupportOverride,
  Future<Directory> Function()? supportDirProvider,
}) async {
  final useAppSupport =
      useAppSupportOverride ??
      isMobileOverride ??
      (Platform.isAndroid || Platform.isIOS || Platform.isWindows);
  if (useAppSupport) {
    final dir = await (supportDirProvider ?? getApplicationSupportDirectory)();
    return (
      configPath: p.join(dir.path, 'config.json'),
      historyPath: p.join(dir.path, 'history.json'),
      libraryPath: p.join(dir.path, 'library.json'),
      excludedIdsPath: p.join(dir.path, 'excluded_ids.json'),
    );
  }
  return (
    configPath: defaultConfigFilePath(),
    historyPath: defaultHistoryFilePath(),
    libraryPath: defaultLibraryFilePath(),
    excludedIdsPath: defaultExcludedIdsFilePath(),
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
