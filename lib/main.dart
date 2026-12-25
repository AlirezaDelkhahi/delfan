import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api/content_exclusion_service.dart';
import 'core/api/delfan_client.dart';
import 'core/api/delfan_exceptions.dart';
import 'core/player/external_player_launcher.dart';
import 'core/player/stream_url_resolver.dart';
import 'core/storage/config_store.dart';
import 'core/storage/content_exclusion_store.dart';
import 'core/storage/history_store.dart';
import 'core/storage/library_store.dart';
import 'core/storage/storage_paths.dart';
import 'core/update/desktop_app_updater.dart';
import 'core/update/desktop_install_detector.dart';
import 'core/update/external_url_launcher.dart';
import 'core/update/github_update_checker.dart';
import 'features/shell/app_state_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  final paths = await resolveStoragePaths();
  final subtitleCacheDir = await resolveSubtitleCacheDir();
  final configStore = FileConfigStore(filePath: paths.configPath);
  String? startupWarning;
  try {
    configStore.load();
  } on DelfanException {
    final cfgFile = File(configStore.filePath);
    if (cfgFile.existsSync()) {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      try {
        cfgFile.renameSync('${configStore.filePath}.corrupt.$stamp');
      } on Object {
        // Fallback to overwriting cleanly if rename fails.
        cfgFile.deleteSync();
      }
    }
    configStore.load();
    startupWarning =
        'Corrupt configuration file was backed up and reset to defaults.';
  }

  final historyStore = FileHistoryStore(filePath: paths.historyPath);
  final libraryStore = FileLibraryStore(filePath: paths.libraryPath);
  final exclusionStore = FileContentExclusionStore(
    filePath: paths.excludedIdsPath,
  );
  final apiClient = DelfanClient(configStore: configStore);
  final exclusionService = ApiContentExclusionService(
    api: apiClient,
    store: exclusionStore,
  );
  final externalPlayer = ExternalPlayerLauncher(
    subtitleTempRoot: subtitleCacheDir,
  );
  final installTarget = detectDesktopInstallTarget();
  final updateChecker = GitHubUpdateChecker(installKind: installTarget.kind);
  final appUpdater = DesktopAppUpdater(installTarget: installTarget);
  const externalUrlLauncher = PlatformExternalUrlLauncher();

  final appController = AppStateController(
    api: apiClient,
    configStore: configStore,
    historyStore: historyStore,
    libraryStore: libraryStore,
    contentExclusionService: exclusionService,
    externalPlayer: externalPlayer,
    updateChecker: updateChecker,
    appUpdater: appUpdater,
    externalUrlLauncher: externalUrlLauncher,
    streamUrlResolver: resolveFinalStreamUrl,
    configFilePath: paths.configPath,
    initialWarning: startupWarning,
  )..initialize();

  runApp(
    ChangeNotifierProvider<AppStateController>(
      create: (_) => appController,
      child: const DelfanApp(),
    ),
  );
}
