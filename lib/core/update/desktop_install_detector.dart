import 'dart:io';

import 'package:path/path.dart' as p;

import '../player/external_player_launcher.dart' show defaultResolveExecutable;

enum DesktopInstallKind {
  linuxAppImage,
  linuxPortableTarball,
  linuxDebPackage,
  windowsPortable,
  unsupported,
}

class DesktopInstallTarget {
  const DesktopInstallTarget({
    required this.kind,
    this.installPath = '',
    this.executableName = '',
  });

  static const DesktopInstallTarget unsupported = DesktopInstallTarget(
    kind: DesktopInstallKind.unsupported,
  );

  final DesktopInstallKind kind;
  final String installPath;
  final String executableName;

  bool get canSelfUpdate => kind != DesktopInstallKind.unsupported;
}

bool _defaultFileExists(String path) => File(path).existsSync();

bool _defaultDirExists(String path) => Directory(path).existsSync();

bool _defaultIsDirWritable(String dirPath) {
  final dir = Directory(dirPath);
  if (!dir.existsSync()) {
    return false;
  }
  final probePath = p.join(
    dirPath,
    '.fanoos-write-probe-$pid-${DateTime.now().microsecondsSinceEpoch}',
  );
  final probe = File(probePath);
  try {
    probe.createSync(exclusive: true);
    probe.deleteSync();
    return true;
  } on Object {
    try {
      if (probe.existsSync()) {
        probe.deleteSync();
      }
    } on Object {
      // Ignore cleanup errors during writability probe.
    }
    return false;
  }
}

bool _defaultIsDebPackageInstalled([String packageName = 'fanoos']) {
  try {
    final result = Process.runSync(
      'dpkg-query',
      <String>['-W', r'-f=${Status}', packageName],
      runInShell: false,
    );
    if (result.exitCode != 0) {
      return false;
    }
    return result.stdout.toString().contains('install ok installed');
  } on Object {
    return false;
  }
}

DesktopInstallTarget detectDesktopInstallTarget({
  String? platformOs,
  Map<String, String>? environment,
  String? resolvedExecutable,
  bool Function(String path)? fileExists,
  bool Function(String path)? dirExists,
  bool Function(String path)? isDirWritable,
  bool Function()? isDebPackageInstalled,
  String? Function(String executableName)? isExecutableAvailable,
}) {
  final os = (platformOs ?? Platform.operatingSystem).toLowerCase();
  if (os != 'linux' && os != 'windows') {
    return DesktopInstallTarget.unsupported;
  }

  final env = environment ?? Platform.environment;
  final exe = (resolvedExecutable ?? Platform.resolvedExecutable).trim();
  final checkFile = fileExists ?? _defaultFileExists;
  final checkDir = dirExists ?? _defaultDirExists;
  final checkWritable = isDirWritable ?? _defaultIsDirWritable;
  final checkDeb = isDebPackageInstalled ??
      (() =>
          _defaultIsDebPackageInstalled('fanoos') ||
          _defaultIsDebPackageInstalled('delfan-linux'));
  final resolveExec = isExecutableAvailable ?? defaultResolveExecutable;

  if (os == 'linux') {
    final appImagePath = (env['APPIMAGE'] ?? '').trim();
    if (appImagePath.isNotEmpty && checkFile(appImagePath)) {
      final parentDir = p.posix.dirname(appImagePath);
      if (parentDir.isNotEmpty && checkWritable(parentDir)) {
        return DesktopInstallTarget(
          kind: DesktopInstallKind.linuxAppImage,
          installPath: appImagePath,
        );
      }
    }

    var candidateRoot = (env['FANOOS_APPDIR'] ?? '').trim();
    if (candidateRoot.isEmpty) {
      candidateRoot = (env['DELFAN_APPDIR'] ?? '').trim();
    }
    if (candidateRoot.isEmpty && exe.isNotEmpty) {
      final normalizedExe = p.posix.normalize(exe);
      if (normalizedExe.endsWith('/usr/bin/fanoos') ||
          normalizedExe.endsWith('/usr/bin/delfan_linux')) {
        candidateRoot = p.posix.dirname(
          p.posix.dirname(p.posix.dirname(normalizedExe)),
        );
      }
    }

    if (candidateRoot.isNotEmpty) {
      final normalizedRoot = p.posix.normalize(candidateRoot);
      final hasFanoos = checkFile(p.posix.join(normalizedRoot, 'fanoos')) &&
          checkFile(p.posix.join(normalizedRoot, 'usr', 'bin', 'fanoos'));
      final hasLegacy =
          checkFile(p.posix.join(normalizedRoot, 'delfan-linux')) &&
          checkFile(p.posix.join(normalizedRoot, 'usr', 'bin', 'delfan_linux'));
      if (hasFanoos || hasLegacy) {
        final exeName = hasFanoos ? 'fanoos' : 'delfan-linux';
        if (checkWritable(normalizedRoot)) {
          return DesktopInstallTarget(
            kind: DesktopInstallKind.linuxPortableTarball,
            installPath: normalizedRoot,
            executableName: exeName,
          );
        }
        if ((normalizedRoot == '/opt/fanoos' ||
                normalizedRoot == '/opt/delfan-linux') &&
            checkDeb()) {
          final canInstallDeb =
              (resolveExec('pkexec') != null &&
                  resolveExec('apt-get') != null) ||
              resolveExec('xdg-open') != null;
          if (canInstallDeb) {
            return DesktopInstallTarget(
              kind: DesktopInstallKind.linuxDebPackage,
              installPath: normalizedRoot,
              executableName: '/usr/bin/$exeName',
            );
          }
        }
      }
    }

    return DesktopInstallTarget.unsupported;
  }

  // Windows portable bundle detection.
  if (exe.isEmpty) {
    return DesktopInstallTarget.unsupported;
  }
  final winCtx = p.windows;
  final normalizedExe = winCtx.normalize(exe);
  final exeName = winCtx.basename(normalizedExe);
  if (!exeName.toLowerCase().endsWith('.exe')) {
    return DesktopInstallTarget.unsupported;
  }
  final installDir = winCtx.dirname(normalizedExe);
  final lowerDir = installDir.toLowerCase();
  if (lowerDir.endsWith(r'build\windows\x64\runner\release') ||
      lowerDir.endsWith(r'build\windows\x64\runner\debug') ||
      lowerDir.endsWith(r'build\windows\x64\runner\profile')) {
    return DesktopInstallTarget.unsupported;
  }
  final flutterDll = winCtx.join(installDir, 'flutter_windows.dll');
  final dataDir = winCtx.join(installDir, 'data');
  if (checkFile(flutterDll) && checkDir(dataDir) && checkWritable(installDir)) {
    return DesktopInstallTarget(
      kind: DesktopInstallKind.windowsPortable,
      installPath: installDir,
      executableName: exeName,
    );
  }
  return DesktopInstallTarget.unsupported;
}
