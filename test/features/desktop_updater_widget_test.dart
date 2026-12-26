import 'dart:async';

import 'package:delfan_linux/app.dart';
import 'package:delfan_linux/core/api/delfan_exceptions.dart';
import 'package:delfan_linux/core/storage/config_store_interface.dart';
import 'package:delfan_linux/core/storage/library_store_interface.dart';
import 'package:delfan_linux/core/update/app_updater_interface.dart';
import 'package:delfan_linux/core/update/desktop_install_detector.dart';
import 'package:delfan_linux/core/update/update_checker_interface.dart';
import 'package:delfan_linux/features/shell/app_state_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'details_selection_test.dart'
    show InMemoryConfigStore, InMemoryHistoryStore, StubApi, StubExternalPlayer;

class _StaticUpdateChecker implements UpdateCheckerInterface {
  const _StaticUpdateChecker(this.info);
  final AppUpdateInfo info;

  @override
  String get currentVersion => '1.0.7';

  @override
  Future<AppUpdateInfo?> checkForUpdate() async => info;

  @override
  void close() {}
}

class _FakeAppUpdater implements AppUpdaterInterface {
  _FakeAppUpdater({required this.supported});

  final bool supported;
  Completer<void>? pendingCompleter;
  void Function(UpdateInstallProgress)? lastOnProgress;
  UpdateCancellationToken? lastToken;
  int startCount = 0;

  @override
  bool get isSupported => supported;

  @override
  DesktopInstallTarget get installTarget => supported
      ? const DesktopInstallTarget(
          kind: DesktopInstallKind.linuxAppImage,
          installPath: '/home/ali/Delfan.AppImage',
        )
      : DesktopInstallTarget.unsupported;

  @override
  bool canUpdateFrom(AppUpdateInfo info) => supported && info.hasUpdate;

  @override
  Future<void> downloadAndInstall(
    AppUpdateInfo info, {
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {
    startCount++;
    lastOnProgress = onProgress;
    lastToken = cancelToken;
    pendingCompleter = Completer<void>();
    onProgress(
      const UpdateInstallProgress(
        phase: UpdateInstallPhase.downloading,
        downloadedBytes: 5 * 1024 * 1024,
        totalBytes: 10 * 1024 * 1024,
      ),
    );
    void onCancel() {
      final c = pendingCompleter;
      if (c != null && !c.isCompleted) {
        c.completeError(const UpdateCancelledException());
      }
    }

    cancelToken.addListener(onCancel);
    try {
      await pendingCompleter!.future;
    } finally {
      cancelToken.removeListener(onCancel);
    }
  }

  @override
  void close() {}
}

AppUpdateInfo _releaseInfo() => const AppUpdateInfo(
  currentVersion: '1.0.7',
  latestVersion: '1.0.8',
  tagName: 'v1.0.8',
  releaseUrl: 'https://github.com/AlirezaDelkhahi/delfan/releases/tag/v1.0.8',
  recommendedAssetName: 'Delfan-Linux-x86_64.AppImage',
  recommendedDownloadUrl:
      'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
  checksumsUrl:
      'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.8/SHA256SUMS.txt',
  assets: [
    ReleaseAssetInfo(
      name: 'Delfan-Linux-x86_64.AppImage',
      downloadUrl:
          'https://github.com/AlirezaDelkhahi/delfan/releases/download/v1.0.8/Delfan-Linux-x86_64.AppImage',
    ),
  ],
);

void main() {
  testWidgets(
    'Settings and banner support in-app Update Now, progress, cancel, and retry on error',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final updater = _FakeAppUpdater(supported: true);
      final cfg = InMemoryConfigStore()
        ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'en');
      final controller = AppStateController(
        api: StubApi(),
        configStore: cfg,
        historyStore: InMemoryHistoryStore(),
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
        updateChecker: _StaticUpdateChecker(_releaseInfo()),
        appUpdater: updater,
      );
      await controller.initialize();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: const DelfanApp(enableNativePlayerEngine: false),
        ),
      );
      await tester.pumpAndSettle();

      // Banner shows Update Now when supported.
      expect(find.byKey(const ValueKey('update_banner_install_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('update_banner_download_btn')), findsNothing);

      // Navigate to Settings via desktop top-bar gear button and start in-app update.
      await tester.tap(find.byKey(const ValueKey('desktop_settings_btn')));
      await tester.pumpAndSettle();

      final installBtn = find.byKey(const ValueKey('settings_install_update_btn'));
      final settingsScrollable = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        installBtn,
        300,
        scrollable: settingsScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(installBtn);
      await tester.pump();

      expect(updater.startCount, 1);
      expect(find.byKey(const ValueKey('settings_update_progress_bar')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings_update_status_text')), findsOneWidget);
      expect(find.textContaining('5.0 / 10.0 MB'), findsOneWidget);
      expect(find.byKey(const ValueKey('update_banner_status_text')), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);

      // Cancel returns to idle Update Now.
      await tester.tap(find.byKey(const ValueKey('settings_cancel_update_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings_install_update_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings_update_progress_bar')), findsNothing);

      // Error state shows Retry Update and error message.
      await tester.tap(find.byKey(const ValueKey('settings_install_update_btn')));
      await tester.pump();
      updater.pendingCompleter!.completeError(
        const DelfanException('Update checksum verification failed.'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings_update_error_text')), findsOneWidget);
      expect(find.textContaining('Update checksum verification failed.'), findsOneWidget);
      expect(find.text('Retry Update'), findsOneWidget);
    },
  );

  testWidgets(
    '360x740 EN LTR and FA RTL update UI renders with zero overflow and falls back to Download when unsupported',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final updater = _FakeAppUpdater(supported: true);
      final cfg = InMemoryConfigStore()
        ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'fa');
      final controller = AppStateController(
        api: StubApi(),
        configStore: cfg,
        historyStore: InMemoryHistoryStore(),
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
        updateChecker: _StaticUpdateChecker(_releaseInfo()),
        appUpdater: updater,
      );
      await controller.initialize();

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: controller,
          child: const DelfanApp(enableNativePlayerEngine: false),
        ),
      );
      await tester.pumpAndSettle();

      // Start update in compact FA RTL banner.
      await tester.tap(find.byKey(const ValueKey('update_banner_install_btn')));
      await tester.pump();
      expect(find.byKey(const ValueKey('update_banner_cancel_btn')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('update_banner_cancel_btn')));
      await tester.pumpAndSettle();

      // Unsupported updater falls back to browser Download buttons.
      final fallbackController = AppStateController(
        api: StubApi(),
        configStore: InMemoryConfigStore()
          ..current = const DelfanConfig(androidId: 'id123456', uiLocale: 'en'),
        historyStore: InMemoryHistoryStore(),
        libraryStore: InMemoryLibraryStore(),
        externalPlayer: StubExternalPlayer(),
        updateChecker: _StaticUpdateChecker(_releaseInfo()),
        appUpdater: _FakeAppUpdater(supported: false),
      );
      await fallbackController.initialize();
      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateController>.value(
          value: fallbackController,
          child: const DelfanApp(enableNativePlayerEngine: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('update_banner_download_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('update_banner_install_btn')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
