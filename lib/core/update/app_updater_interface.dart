import 'desktop_install_detector.dart';
import 'update_checker_interface.dart';

enum UpdateInstallPhase {
  idle,
  downloading,
  verifying,
  installing,
  completed,
  error,
}

class UpdateInstallProgress {
  const UpdateInstallProgress({
    this.phase = UpdateInstallPhase.idle,
    this.downloadedBytes = 0,
    this.totalBytes,
    this.errorMessage,
  });

  final UpdateInstallPhase phase;
  final int downloadedBytes;
  final int? totalBytes;
  final String? errorMessage;

  double? get fraction {
    final total = totalBytes;
    if (total == null || total <= 0) {
      return null;
    }
    return (downloadedBytes / total).clamp(0.0, 1.0);
  }
}

class UpdateCancelledException implements Exception {
  const UpdateCancelledException();

  @override
  String toString() => 'Update cancelled.';
}

class UpdateCancellationToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

abstract interface class AppUpdaterInterface {
  bool get isSupported;
  DesktopInstallTarget get installTarget;
  bool canUpdateFrom(AppUpdateInfo info);

  Future<void> downloadAndInstall(
    AppUpdateInfo info, {
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  });

  void close();
}

class NoopAppUpdater implements AppUpdaterInterface {
  const NoopAppUpdater();

  @override
  bool get isSupported => false;

  @override
  DesktopInstallTarget get installTarget => DesktopInstallTarget.unsupported;

  @override
  bool canUpdateFrom(AppUpdateInfo info) => false;

  @override
  Future<void> downloadAndInstall(
    AppUpdateInfo info, {
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {}

  @override
  void close() {}
}
