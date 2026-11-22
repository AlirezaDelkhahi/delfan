import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/api/delfan_client.dart';
import 'core/api/delfan_exceptions.dart';
import 'core/player/external_player_launcher.dart';
import 'core/player/stream_url_resolver.dart';
import 'core/storage/config_store.dart';
import 'core/storage/history_store.dart';
import 'core/storage/storage_paths.dart';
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
  final apiClient = DelfanClient(configStore: configStore);
  final externalPlayer = ExternalPlayerLauncher(
    subtitleTempRoot: subtitleCacheDir,
    streamUrlResolver: resolveFinalStreamUrl,
  );

  final appController = AppStateController(
    api: apiClient,
    configStore: configStore,
    historyStore: historyStore,
    externalPlayer: externalPlayer,
    initialWarning: startupWarning,
  )..initialize();

  runApp(
    ChangeNotifierProvider<AppStateController>(
      create: (_) => appController,
      child: const DelfanApp(),
    ),
  );
}
