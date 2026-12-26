import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../api/delfan_exceptions.dart';
import '../player/external_player_launcher.dart'
    show
        ExecutableResolver,
        buildExternalPlayerEnvironment,
        defaultResolveExecutable;
import 'app_updater_interface.dart';
import 'app_version.dart';
import 'desktop_install_detector.dart';
import 'github_update_checker.dart';
import 'update_checker_interface.dart';

typedef UpdateProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
  bool includeParentEnvironment,
});

typedef UpdateDetachedProcessStarter = Future<void> Function(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
  bool includeParentEnvironment,
  String? workingDirectory,
});

typedef AppExitCallback = void Function(int exitCode);

final RegExp _unsafeRedirectCharsRegex = RegExp(r'[\x00-\x20\x7f"\\]');
final RegExp _encodedRedirectTraversalRegex = RegExp(
  r'%(?:2e|2f|5c)',
  caseSensitive: false,
);
const Set<String> _allowedGitHubAssetHosts = <String>{
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
  'github-releases.githubusercontent.com',
};
final RegExp _tarVerboseLineRegex = RegExp(
  r'^([\-dlhcbps])[rwxstST\-]{9}[.+@]?\s+\S+\s+\S+\s+\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}(?::\d{2})?\s+(.+)$',
);
final RegExp _sha256LineRegex = RegExp(
  r'^([0-9a-fA-F]{64})\s+\*?([^\s/\\]+)$',
);
final RegExp _windowsDrivePrefixRegex = RegExp(r'^[A-Za-z]:');

bool isAllowedGitHubDownloadRedirectUrl(
  String rawUrl, {
  String repoSlug = githubRepoSlug,
}) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty || _unsafeRedirectCharsRegex.hasMatch(trimmed)) {
    return false;
  }
  final withoutQuery = trimmed.split(RegExp(r'[?#]')).first;
  if (_encodedRedirectTraversalRegex.hasMatch(withoutQuery)) {
    return false;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.userInfo.isNotEmpty ||
      (uri.hasPort && uri.port != 443)) {
    return false;
  }
  final host = uri.host.toLowerCase();
  if (host == 'github.com') {
    return isAllowedGitHubReleaseUrl(trimmed, repoSlug: repoSlug);
  }
  if (!_allowedGitHubAssetHosts.contains(host)) {
    return false;
  }
  final rawPath = uri.path;
  if (!rawPath.startsWith('/') || rawPath.length < 2) {
    return false;
  }
  for (final seg in rawPath.substring(1).split('/')) {
    if (seg.isEmpty || seg == '.' || seg == '..') {
      return false;
    }
  }
  return true;
}

Map<String, String> parseSha256Sums(String content) {
  final sums = <String, String>{};
  for (final rawLine in content.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) {
      continue;
    }
    final match = _sha256LineRegex.firstMatch(line);
    if (match == null) {
      continue;
    }
    final hash = match.group(1)!.toLowerCase();
    final filename = match.group(2)!;
    if (filename == '.' || filename == '..') {
      continue;
    }
    sums[filename] = hash;
  }
  return sums;
}

Map<String, String> buildCleanRelaunchEnvironment(
  Map<String, String> parentEnv,
) {
  final env = buildExternalPlayerEnvironment(parentEnv);
  env.remove('APPIMAGE');
  env.remove('APPDIR');
  env.remove('OWD');
  env.remove('ARGV0');
  return env;
}

bool isSafeTarMemberPath(String entry) {
  if (entry.isEmpty || entry.contains('\u0000')) {
    return false;
  }
  if (entry.startsWith('/') ||
      entry.startsWith(r'\') ||
      _windowsDrivePrefixRegex.hasMatch(entry)) {
    return false;
  }
  final parts = entry.split(RegExp(r'[/\\]'));
  for (final part in parts) {
    if (part == '..') {
      return false;
    }
  }
  return true;
}

/// Validates a `LC_ALL=C tar -tvzf` listing line, returning null if safe or an
/// error description if the entry uses unsafe types, traversal, or escaping links.
String? validateTarVerboseLine(String line) {
  final trimmed = line.trimRight();
  if (trimmed.isEmpty) {
    return null;
  }
  final match = _tarVerboseLineRegex.firstMatch(trimmed);
  if (match == null) {
    return 'Unrecognized tar archive entry: $trimmed';
  }
  final typeChar = match.group(1)!;
  final remainder = match.group(2)!;
  if (typeChar != '-' && typeChar != 'd' && typeChar != 'l') {
    return 'Unsupported tar entry type ($typeChar): $remainder';
  }
  if (typeChar == 'l') {
    final arrowIdx = remainder.indexOf(' -> ');
    if (arrowIdx < 0) {
      return 'Malformed symlink entry: $remainder';
    }
    final linkName = remainder.substring(0, arrowIdx);
    final linkTarget = remainder.substring(arrowIdx + 4);
    if (!isSafeTarMemberPath(linkName)) {
      return 'Unsafe symlink path: $linkName';
    }
    if (linkTarget.isEmpty ||
        linkTarget.contains('\u0000') ||
        linkTarget.startsWith('/') ||
        linkTarget.startsWith(r'\') ||
        _windowsDrivePrefixRegex.hasMatch(linkTarget) ||
        linkTarget.split(RegExp(r'[/\\]')).contains('..')) {
      return 'Unsafe symlink target: $linkTarget';
    }
    return null;
  }
  if (!isSafeTarMemberPath(remainder)) {
    return 'Unsafe archive entry path: $remainder';
  }
  return null;
}

/// Positional-arg POSIX updater script for Linux portable tarball installs.
/// Args: $1=oldPid, $2=installRoot, $3=payloadDir, $4=tempDir.
String buildLinuxTarballUpdaterScript() {
  return r'''#!/bin/sh
set -eu

OLD_PID="$1"
INSTALL_ROOT="$2"
PAYLOAD_DIR="$3"
TEMP_DIR="$4"

i=0
while [ "$i" -lt 30 ]; do
  if ! kill -0 "$OLD_PID" 2>/dev/null; then
    break
  fi
  sleep 0.5
  i=$((i + 1))
done

if [ -f "$PAYLOAD_DIR/fanoos" ] && [ -f "$PAYLOAD_DIR/usr/bin/fanoos" ]; then
  NEW_LAUNCHER="fanoos"
  NEW_BIN="fanoos"
elif [ -f "$PAYLOAD_DIR/delfan-linux" ] && [ -f "$PAYLOAD_DIR/usr/bin/delfan_linux" ]; then
  NEW_LAUNCHER="delfan-linux"
  NEW_BIN="delfan_linux"
else
  rm -rf "$TEMP_DIR"
  exit 1
fi

OLD_LAUNCHER=""
if [ -f "$INSTALL_ROOT/$NEW_LAUNCHER" ]; then
  OLD_LAUNCHER="$NEW_LAUNCHER"
elif [ -f "$INSTALL_ROOT/fanoos" ]; then
  OLD_LAUNCHER="fanoos"
elif [ -f "$INSTALL_ROOT/delfan-linux" ]; then
  OLD_LAUNCHER="delfan-linux"
fi

USR_BAK="$INSTALL_ROOT/usr.bak"
LAUNCHER_BAK="$INSTALL_ROOT/.fanoos-launcher.bak"
rm -rf "$USR_BAK" "$LAUNCHER_BAK"

rollback() {
  if [ -d "$USR_BAK" ]; then
    rm -rf "$INSTALL_ROOT/usr"
    mv "$USR_BAK" "$INSTALL_ROOT/usr" || true
  fi
  if [ -n "$OLD_LAUNCHER" ] && [ -f "$LAUNCHER_BAK" ]; then
    rm -f "$INSTALL_ROOT/$NEW_LAUNCHER" "$INSTALL_ROOT/$OLD_LAUNCHER"
    mv "$LAUNCHER_BAK" "$INSTALL_ROOT/$OLD_LAUNCHER" || true
  fi
  rm -rf "$TEMP_DIR"
}

if [ -d "$INSTALL_ROOT/usr" ]; then
  if ! mv "$INSTALL_ROOT/usr" "$USR_BAK"; then
    rm -rf "$TEMP_DIR"
    exit 1
  fi
fi
if [ -n "$OLD_LAUNCHER" ] && [ -f "$INSTALL_ROOT/$OLD_LAUNCHER" ]; then
  if ! mv "$INSTALL_ROOT/$OLD_LAUNCHER" "$LAUNCHER_BAK"; then
    rollback
    exit 1
  fi
fi

if ! mv "$PAYLOAD_DIR/usr" "$INSTALL_ROOT/usr"; then
  rollback
  exit 1
fi
if ! mv "$PAYLOAD_DIR/$NEW_LAUNCHER" "$INSTALL_ROOT/$NEW_LAUNCHER"; then
  rollback
  exit 1
fi

chmod 0755 "$INSTALL_ROOT/$NEW_LAUNCHER" "$INSTALL_ROOT/usr/bin/$NEW_BIN" || true
rm -rf "$USR_BAK" "$LAUNCHER_BAK" "$TEMP_DIR"

"$INSTALL_ROOT/$NEW_LAUNCHER" >/dev/null 2>&1 &
''';
}

/// Positional-arg PowerShell updater script for Windows portable zip installs.
String buildWindowsPortableUpdaterScript() {
  return r'''param(
  [int]$OldPid,
  [string]$ZipPath,
  [string]$InstallDir,
  [string]$TempDir,
  [string]$ExeName
)

$ErrorActionPreference = 'Stop'

$deadline = (Get-Date).AddSeconds(30)
while ((Get-Date) -lt $deadline) {
  $proc = Get-Process -Id $OldPid -ErrorAction SilentlyContinue
  if (-not $proc) {
    break
  }
  Start-Sleep -Milliseconds 300
}
Start-Sleep -Milliseconds 500

$stageDir = Join-Path $TempDir 'stage'
if (Test-Path -LiteralPath $stageDir) {
  Remove-Item -LiteralPath $stageDir -Recurse -Force
}
New-Item -ItemType Directory -Path $stageDir -Force | Out-Null

Add-Type -AssemblyName System.IO.Compression.FileSystem
$stageFull = [System.IO.Path]::GetFullPath($stageDir)
if (-not $stageFull.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
  $stageFull = $stageFull + [System.IO.Path]::DirectorySeparatorChar
}

$archive = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
try {
  foreach ($entry in $archive.Entries) {
    if ([string]::IsNullOrEmpty($entry.FullName)) {
      continue
    }
    $destPath = [System.IO.Path]::GetFullPath((Join-Path $stageDir $entry.FullName))
    if (-not $destPath.StartsWith($stageFull, [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "Unsafe zip entry path: $($entry.FullName)"
    }
    if ($entry.FullName.EndsWith('/') -or $entry.FullName.EndsWith('\')) {
      New-Item -ItemType Directory -Path $destPath -Force | Out-Null
    } else {
      $parent = Split-Path -Path $destPath -Parent
      if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
      }
      [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destPath, $true)
    }
  }
} finally {
  $archive.Dispose()
}

$payloadDir = $null
$launchExeName = $ExeName
$candidateNames = @($ExeName, 'fanoos.exe', 'delfan.exe') | Select-Object -Unique
foreach ($cand in $candidateNames) {
  if ((Test-Path -LiteralPath (Join-Path $stageDir $cand)) -and
      (Test-Path -LiteralPath (Join-Path $stageDir 'flutter_windows.dll'))) {
    $payloadDir = $stageDir
    $launchExeName = $cand
    break
  }
}
if (-not $payloadDir) {
  $dirs = Get-ChildItem -LiteralPath $stageDir -Directory -Recurse
  foreach ($d in $dirs) {
    foreach ($cand in $candidateNames) {
      if ((Test-Path -LiteralPath (Join-Path $d.FullName $cand)) -and
          (Test-Path -LiteralPath (Join-Path $d.FullName 'flutter_windows.dll'))) {
        $payloadDir = $d.FullName
        $launchExeName = $cand
        break
      }
    }
    if ($payloadDir) {
      break
    }
  }
}

if (-not $payloadDir) {
  throw "Extracted archive does not contain $ExeName (or fanoos.exe) and flutter_windows.dll."
}

$backupDir = Join-Path $InstallDir '.fanoos-update-backup'
if (Test-Path -LiteralPath $backupDir) {
  Remove-Item -LiteralPath $backupDir -Recurse -Force
}
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

$payloadItems = @(Get-ChildItem -LiteralPath $payloadDir -Force)
$backedUpNames = New-Object System.Collections.Generic.List[string]
$copiedNames = New-Object System.Collections.Generic.List[string]
try {
  foreach ($item in $payloadItems) {
    $destItem = Join-Path $InstallDir $item.Name
    if (Test-Path -LiteralPath $destItem) {
      $bakItem = Join-Path $backupDir $item.Name
      Move-Item -LiteralPath $destItem -Destination $bakItem -Force
      $backedUpNames.Add($item.Name)
    }
  }
  if (($launchExeName -ne $ExeName) -and ($ExeName -ieq 'delfan.exe')) {
    $legacyExe = Join-Path $InstallDir $ExeName
    if (Test-Path -LiteralPath $legacyExe) {
      $bakLegacy = Join-Path $backupDir $ExeName
      Move-Item -LiteralPath $legacyExe -Destination $bakLegacy -Force
      $backedUpNames.Add($ExeName)
    }
  }
  foreach ($item in $payloadItems) {
    $copiedNames.Add($item.Name)
    Copy-Item -LiteralPath $item.FullName -Destination $InstallDir -Recurse -Force
  }
} catch {
  foreach ($name in $copiedNames) {
    $destItem = Join-Path $InstallDir $name
    if (Test-Path -LiteralPath $destItem) {
      Remove-Item -LiteralPath $destItem -Recurse -Force -ErrorAction SilentlyContinue
    }
  }
  foreach ($name in $backedUpNames) {
    $bakItem = Join-Path $backupDir $name
    $destItem = Join-Path $InstallDir $name
    if (Test-Path -LiteralPath $bakItem) {
      Move-Item -LiteralPath $bakItem -Destination $destItem -Force -ErrorAction SilentlyContinue
    }
  }
  if (Test-Path -LiteralPath $backupDir) {
    Remove-Item -LiteralPath $backupDir -Recurse -Force -ErrorAction SilentlyContinue
  }
  throw
} finally {
  Remove-Item -LiteralPath $ZipPath -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $stageDir -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
}
# Delete backup only after try/catch commits so a transient AV lock cannot roll back a valid install.
if (Test-Path -LiteralPath $backupDir) {
  Remove-Item -LiteralPath $backupDir -Recurse -Force -ErrorAction SilentlyContinue
}

$exePath = Join-Path $InstallDir $launchExeName
Start-Process -FilePath $exePath -WorkingDirectory $InstallDir
''';
}

Future<ProcessResult> _defaultProcessRunner(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
  bool includeParentEnvironment = true,
}) {
  return Process.run(
    executable,
    arguments,
    runInShell: false,
    environment: environment,
    includeParentEnvironment: includeParentEnvironment,
  );
}

Future<void> _defaultDetachedProcessStarter(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
  bool includeParentEnvironment = true,
  String? workingDirectory,
}) async {
  await Process.start(
    executable,
    arguments,
    runInShell: false,
    mode: ProcessStartMode.detached,
    environment: environment,
    includeParentEnvironment: includeParentEnvironment,
    workingDirectory: workingDirectory,
  );
}

void _defaultExitApp(int exitCode) {
  exit(exitCode);
}

bool _defaultFileExists(String path) => File(path).existsSync();

class DesktopAppUpdater implements AppUpdaterInterface {
  DesktopAppUpdater({
    required this.installTarget,
    http.Client? httpClient,
    this.repoSlug = githubRepoSlug,
    Directory? tempRoot,
    UpdateProcessRunner? processRunner,
    UpdateDetachedProcessStarter? detachedProcessStarter,
    ExecutableResolver? executableResolver,
    AppExitCallback? exitApp,
    bool Function(String path)? fileExists,
    int? currentPid,
    Map<String, String>? environment,
    this.maxAssetBytes = 250 * 1024 * 1024,
    this.maxChecksumsBytes = 256 * 1024,
    this.requestTimeout = const Duration(seconds: 30),
    this.maxRedirects = 5,
  }) : _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _tempRoot = tempRoot,
       _processRunner = processRunner ?? _defaultProcessRunner,
       _detachedProcessStarter =
           detachedProcessStarter ?? _defaultDetachedProcessStarter,
       _executableResolver = executableResolver ?? defaultResolveExecutable,
       _exitApp = exitApp ?? _defaultExitApp,
       _fileExists = fileExists ?? _defaultFileExists,
       _currentPid = currentPid ?? pid,
       _environment = environment ?? Platform.environment;

  final http.Client _http;
  final bool _ownsClient;
  final String repoSlug;
  final Directory? _tempRoot;
  final UpdateProcessRunner _processRunner;
  final UpdateDetachedProcessStarter _detachedProcessStarter;
  final ExecutableResolver _executableResolver;
  final AppExitCallback _exitApp;
  final bool Function(String path) _fileExists;
  final int _currentPid;
  final Map<String, String> _environment;
  final int maxAssetBytes;
  final int maxChecksumsBytes;
  final Duration requestTimeout;
  final int maxRedirects;

  @override
  final DesktopInstallTarget installTarget;

  @override
  bool get isSupported => installTarget.canSelfUpdate;

  ReleaseAssetInfo? selectAssetForTarget(AppUpdateInfo info) {
    if (!isSupported) return null;
    if (!isAllowedGitHubReleaseUrl(info.checksumsUrl, repoSlug: repoSlug)) {
      return null;
    }

    final ReleaseAssetInfo? asset;
    switch (installTarget.kind) {
      case DesktopInstallKind.linuxAppImage:
        asset = info.findAsset((n) => n.endsWith('.appimage'));
      case DesktopInstallKind.linuxPortableTarball:
        asset =
            info.findAsset(
              (n) => n.contains('linux-x64') && n.endsWith('.tar.gz'),
            ) ??
            info.findAsset((n) => n.endsWith('.tar.gz'));
      case DesktopInstallKind.linuxDebPackage:
        asset = info.findAsset((n) => n.endsWith('_amd64.deb'));
      case DesktopInstallKind.windowsPortable:
        asset =
            info.findAsset(
              (n) => n.contains('windows-x64') && n.endsWith('.zip'),
            ) ??
            info.findAsset((n) => n.endsWith('.zip'));
      case DesktopInstallKind.unsupported:
        asset = null;
    }

    if (asset == null) return null;
    if (!isAllowedGitHubReleaseUrl(asset.downloadUrl, repoSlug: repoSlug)) {
      return null;
    }
    return asset;
  }

  @override
  bool canUpdateFrom(AppUpdateInfo info) {
    return isSupported && info.hasUpdate && selectAssetForTarget(info) != null;
  }

  Future<http.StreamedResponse> _sendAllowedGet(
    Uri initialUrl,
    UpdateCancellationToken cancelToken,
  ) async {
    if (!isAllowedGitHubReleaseUrl(initialUrl.toString(), repoSlug: repoSlug)) {
      throw const DelfanException('Update URL is not an allowed GitHub release URL.');
    }

    var currentUri = initialUrl;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      if (cancelToken.isCancelled) {
        throw const UpdateCancelledException();
      }
      final request = http.Request('GET', currentUri)
        ..followRedirects = false
        ..headers['User-Agent'] = 'Fanoos/$appVersionName';
      final response = await _http.send(request).timeout(requestTimeout);
      final status = response.statusCode;
      if (status >= 300 && status < 400) {
        final location = response.headers['location']?.trim() ?? '';
        await response.stream.listen((_) {}).cancel();
        if (location.isEmpty) {
          throw DelfanException(
            'Update redirect (HTTP $status) was missing a Location header.',
          );
        }
        if (hop >= maxRedirects) {
          throw const DelfanException('Too many redirects while downloading update.');
        }
        final nextUri = currentUri.resolve(location);
        if (!isAllowedGitHubDownloadRedirectUrl(
          nextUri.toString(),
          repoSlug: repoSlug,
        )) {
          throw DelfanException(
            'Refused disallowed update redirect host: ${nextUri.host}',
          );
        }
        currentUri = nextUri;
        continue;
      }
      if (status < 200 || status >= 300) {
        await response.stream.listen((_) {}).cancel();
        throw DelfanException('Update download failed with HTTP $status.');
      }
      return response;
    }
    throw const DelfanException('Too many redirects while downloading update.');
  }

  Future<String> _fetchChecksums(
    Uri checksumsUri,
    UpdateCancellationToken cancelToken,
  ) async {
    final response = await _sendAllowedGet(checksumsUri, cancelToken);
    final declared = response.contentLength;
    if (declared != null && declared > maxChecksumsBytes) {
      await response.stream.listen((_) {}).cancel();
      throw const DelfanException('SHA256SUMS.txt exceeds maximum allowed size.');
    }

    final bytes = await _collectBytesWithLimit(
      response.stream,
      maxBytes: maxChecksumsBytes,
      cancelToken: cancelToken,
      exceededMessage: 'SHA256SUMS.txt exceeds maximum allowed size.',
    );
    return utf8.decode(bytes);
  }

  Future<List<int>> _collectBytesWithLimit(
    Stream<List<int>> stream, {
    required int maxBytes,
    required UpdateCancellationToken cancelToken,
    required String exceededMessage,
  }) async {
    final builder = BytesBuilder(copy: false);
    final completer = Completer<List<int>>();
    late final StreamSubscription<List<int>> sub;

    void cancelHandler() {
      if (!completer.isCompleted) {
        completer.completeError(const UpdateCancelledException());
      }
      unawaited(sub.cancel().catchError((Object _) {}));
    }

    sub = stream.timeout(requestTimeout).listen(
      (chunk) {
        if (completer.isCompleted) return;
        if (cancelToken.isCancelled) {
          cancelHandler();
          return;
        }
        if (builder.length + chunk.length > maxBytes) {
          completer.completeError(DelfanException(exceededMessage));
          unawaited(sub.cancel().catchError((Object _) {}));
          return;
        }
        builder.add(chunk);
      },
      onError: (Object err, StackTrace st) {
        if (!completer.isCompleted) {
          completer.completeError(err, st);
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.complete(builder.takeBytes());
        }
      },
      cancelOnError: true,
    );

    cancelToken.addListener(cancelHandler);
    try {
      return await completer.future;
    } finally {
      cancelToken.removeListener(cancelHandler);
      await sub.cancel();
    }
  }

  Future<String> _downloadAndHashToFile({
    required Uri url,
    required File destination,
    required int? expectedSizeHint,
    required UpdateCancellationToken cancelToken,
    required void Function(UpdateInstallProgress progress) onProgress,
  }) async {
    final response = await _sendAllowedGet(url, cancelToken);
    final declaredLength = response.contentLength;
    if (declaredLength != null && declaredLength > maxAssetBytes) {
      await response.stream.listen((_) {}).cancel();
      throw const DelfanException('Update file exceeds maximum allowed size.');
    }
    final totalBytes = (declaredLength != null && declaredLength > 0)
        ? declaredLength
        : ((expectedSizeHint != null && expectedSizeHint > 0)
            ? expectedSizeHint
            : null);

    Digest? digest;
    final digestSink = ChunkedConversionSink<Digest>.withCallback((chunks) {
      if (chunks.isNotEmpty) {
        digest = chunks.first;
      }
    });
    final hashSink = sha256.startChunkedConversion(digestSink);
    destination.createSync(exclusive: true);
    final raf = destination.openSync(mode: FileMode.write);
    var downloaded = 0;
    var lastReportedBytes = 0;
    var lastReportedAt = DateTime.now();

    onProgress(
      UpdateInstallProgress(
        phase: UpdateInstallPhase.downloading,
        downloadedBytes: 0,
        totalBytes: totalBytes,
      ),
    );

    final completer = Completer<void>();
    late final StreamSubscription<List<int>> sub;

    void cancelHandler() {
      if (!completer.isCompleted) {
        completer.completeError(const UpdateCancelledException());
      }
      unawaited(sub.cancel().catchError((Object _) {}));
    }

    var streamClosed = false;
    sub = response.stream.timeout(requestTimeout).listen(
      (chunk) {
        if (completer.isCompleted || streamClosed) return;
        if (cancelToken.isCancelled) {
          cancelHandler();
          return;
        }
        if (downloaded + chunk.length > maxAssetBytes) {
          completer.completeError(
            const DelfanException('Update file exceeds maximum allowed size.'),
          );
          unawaited(sub.cancel().catchError((Object _) {}));
          return;
        }
        try {
          raf.writeFromSync(chunk);
          hashSink.add(chunk);
        } on Object catch (err, st) {
          completer.completeError(err, st);
          unawaited(sub.cancel().catchError((Object _) {}));
          return;
        }
        downloaded += chunk.length;
        final now = DateTime.now();
        if (downloaded - lastReportedBytes >= 128 * 1024 ||
            now.difference(lastReportedAt).inMilliseconds >= 100 ||
            (totalBytes != null && downloaded >= totalBytes)) {
          lastReportedBytes = downloaded;
          lastReportedAt = now;
          onProgress(
            UpdateInstallProgress(
              phase: UpdateInstallPhase.downloading,
              downloadedBytes: downloaded,
              totalBytes: totalBytes,
            ),
          );
        }
      },
      onError: (Object err, StackTrace st) {
        streamClosed = true;
        if (!completer.isCompleted) {
          completer.completeError(err, st);
        }
      },
      onDone: () {
        streamClosed = true;
        if (!completer.isCompleted) {
          completer.complete();
        }
      },
      cancelOnError: true,
    );

    cancelToken.addListener(cancelHandler);
    try {
      await completer.future;
      if (cancelToken.isCancelled) {
        throw const UpdateCancelledException();
      }
      onProgress(
        UpdateInstallProgress(
          phase: UpdateInstallPhase.verifying,
          downloadedBytes: downloaded,
          totalBytes: totalBytes,
        ),
      );
      raf.flushSync();
      hashSink.close();
      final computed = digest?.toString().toLowerCase() ?? '';
      if (computed.length != 64) {
        throw const DelfanException('Failed to compute SHA-256 checksum.');
      }
      return computed;
    } finally {
      cancelToken.removeListener(cancelHandler);
      await sub.cancel();
      try {
        raf.closeSync();
      } on Object {
        // Ignore close failure after cancellation or I/O error.
      }
    }
  }

  String _randomSuffix() =>
      Random.secure().nextInt(1 << 31).toRadixString(16);

  Directory _createTempDir(String prefix) {
    final base = _tempRoot ?? Directory.systemTemp;
    if (!base.existsSync()) {
      base.createSync(recursive: true);
    }
    return base.createTempSync('$prefix-');
  }

  void _safeDeleteFile(File file) {
    try {
      if (file.existsSync()) {
        file.deleteSync();
      }
    } on Object {
      // Best-effort cleanup.
    }
  }

  void _safeDeleteDir(Directory dir) {
    try {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    } on Object {
      // Best-effort cleanup.
    }
  }

  @override
  Future<void> downloadAndInstall(
    AppUpdateInfo info, {
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {
    final asset = selectAssetForTarget(info);
    if (!info.hasUpdate || asset == null) {
      throw const DelfanException(
        'No verifiable update package is available for this installation.',
      );
    }

    final checksumsText = await _fetchChecksums(
      Uri.parse(info.checksumsUrl),
      cancelToken,
    );
    final sums = parseSha256Sums(checksumsText);
    final expectedHash = sums[asset.name];
    if (expectedHash == null) {
      throw DelfanException(
        'SHA-256 checksum for ${asset.name} was not found in SHA256SUMS.txt.',
      );
    }

    switch (installTarget.kind) {
      case DesktopInstallKind.linuxAppImage:
        await _installLinuxAppImage(
          asset: asset,
          expectedHash: expectedHash,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      case DesktopInstallKind.linuxPortableTarball:
        await _installLinuxPortableTarball(
          asset: asset,
          expectedHash: expectedHash,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      case DesktopInstallKind.linuxDebPackage:
        await _installLinuxDebPackage(
          asset: asset,
          expectedHash: expectedHash,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      case DesktopInstallKind.windowsPortable:
        await _installWindowsPortable(
          asset: asset,
          expectedHash: expectedHash,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      case DesktopInstallKind.unsupported:
        throw const DelfanException(
          'In-app updates are not supported for this installation.',
        );
    }
  }

  Future<void> _installLinuxAppImage({
    required ReleaseAssetInfo asset,
    required String expectedHash,
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {
    final installPath = installTarget.installPath;
    final installDir = p.dirname(installPath);
    final partFile = File(
      p.join(
        installDir,
        '.fanoos-update-$_currentPid-${_randomSuffix()}.AppImage.part',
      ),
    );
    var renamed = false;
    try {
      final actualHash = await _downloadAndHashToFile(
        url: Uri.parse(asset.downloadUrl),
        destination: partFile,
        expectedSizeHint: asset.sizeBytes,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      if (actualHash != expectedHash) {
        throw const DelfanException('Update checksum verification failed.');
      }
      if (cancelToken.isCancelled) {
        throw const UpdateCancelledException();
      }
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.installing),
      );
      final chmodRes = await _processRunner(
        'chmod',
        <String>['0755', partFile.path],
      );
      if (chmodRes.exitCode != 0) {
        throw const DelfanException(
          'Failed to mark downloaded AppImage as executable.',
        );
      }
      partFile.renameSync(installPath);
      renamed = true;

      final cleanEnv = buildCleanRelaunchEnvironment(_environment);
      await _detachedProcessStarter(
        installPath,
        const <String>[],
        environment: cleanEnv,
        includeParentEnvironment: false,
      );
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.completed),
      );
      _exitApp(0);
    } finally {
      if (!renamed) {
        _safeDeleteFile(partFile);
      }
    }
  }

  Future<void> _installLinuxPortableTarball({
    required ReleaseAssetInfo asset,
    required String expectedHash,
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {
    final tempDir = _createTempDir('fanoos-tar-update');
    var handedOff = false;
    try {
      final dirChmod = await _processRunner(
        'chmod',
        <String>['0700', tempDir.path],
      );
      if (dirChmod.exitCode != 0) {
        throw const DelfanException(
          'Failed to secure update staging directory.',
        );
      }
      final archiveFile = File(p.join(tempDir.path, 'update.tar.gz'));
      final actualHash = await _downloadAndHashToFile(
        url: Uri.parse(asset.downloadUrl),
        destination: archiveFile,
        expectedSizeHint: asset.sizeBytes,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      if (actualHash != expectedHash) {
        throw const DelfanException('Update checksum verification failed.');
      }
      if (cancelToken.isCancelled) {
        throw const UpdateCancelledException();
      }
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.installing),
      );

      final cleanEnv = buildCleanRelaunchEnvironment(_environment);
      final listResult = await _processRunner(
        'tar',
        <String>['-tvzf', archiveFile.path],
        environment: <String, String>{...cleanEnv, 'LC_ALL': 'C'},
        includeParentEnvironment: false,
      );
      if (listResult.exitCode != 0) {
        throw const DelfanException('Failed to inspect update archive.');
      }
      final entries = listResult.stdout
          .toString()
          .split('\n')
          .map((e) => e.trimRight())
          .where((e) => e.isNotEmpty)
          .toList();
      if (entries.isEmpty) {
        throw const DelfanException('Update archive is empty.');
      }
      for (final entry in entries) {
        final issue = validateTarVerboseLine(entry);
        if (issue != null) {
          throw DelfanException(issue);
        }
      }

      final stageDir = Directory(p.join(tempDir.path, 'stage'))
        ..createSync(recursive: true);
      final extractResult = await _processRunner(
        'tar',
        <String>[
          '--no-same-owner',
          '--no-same-permissions',
          '-xzf',
          archiveFile.path,
          '-C',
          stageDir.path,
        ],
      );
      if (extractResult.exitCode != 0) {
        throw const DelfanException('Failed to extract update archive.');
      }

      final payloadDir = _findLinuxPayloadDir(stageDir);
      if (payloadDir == null) {
        throw const DelfanException(
          'Extracted update archive is missing fanoos or usr/bin/fanoos.',
        );
      }

      final scriptFile = File(p.join(tempDir.path, 'apply-update.sh'));
      scriptFile.writeAsStringSync(buildLinuxTarballUpdaterScript(), flush: true);
      final chmodRes = await _processRunner(
        'chmod',
        <String>['0700', scriptFile.path],
      );
      if (chmodRes.exitCode != 0) {
        throw const DelfanException('Failed to prepare update helper script.');
      }

      await _detachedProcessStarter(
        '/bin/sh',
        <String>[
          scriptFile.path,
          '$_currentPid',
          installTarget.installPath,
          payloadDir.path,
          tempDir.path,
        ],
        environment: cleanEnv,
        includeParentEnvironment: false,
      );
      handedOff = true;
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.completed),
      );
      _exitApp(0);
    } finally {
      if (!handedOff) {
        _safeDeleteDir(tempDir);
      }
    }
  }

  Directory? _findLinuxPayloadDir(Directory stageDir) {
    final stageResolved = stageDir.resolveSymbolicLinksSync();
    bool isValidPair(Directory dir, String launcherName, String binName) {
      final launcher = File(p.join(dir.path, launcherName));
      final binary = File(p.join(dir.path, 'usr', 'bin', binName));
      if (!launcher.existsSync() || !binary.existsSync()) {
        return false;
      }
      final String launcherResolved;
      final String binaryResolved;
      try {
        launcherResolved = launcher.resolveSymbolicLinksSync();
        binaryResolved = binary.resolveSymbolicLinksSync();
      } on FileSystemException {
        return false;
      }
      final prefix = stageResolved.endsWith(Platform.pathSeparator)
          ? stageResolved
          : '$stageResolved${Platform.pathSeparator}';
      return launcherResolved.startsWith(prefix) &&
          binaryResolved.startsWith(prefix);
    }

    bool isValidCandidate(Directory dir) =>
        isValidPair(dir, 'fanoos', 'fanoos') ||
        isValidPair(dir, 'delfan-linux', 'delfan_linux');

    if (isValidCandidate(stageDir)) {
      return stageDir;
    }
    final matching = <Directory>[];
    for (final entity in stageDir.listSync(followLinks: false)) {
      if (entity is Directory && isValidCandidate(entity)) {
        matching.add(entity);
      }
    }
    return matching.length == 1 ? matching.first : null;
  }

  Future<void> _installLinuxDebPackage({
    required ReleaseAssetInfo asset,
    required String expectedHash,
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {
    final tempDir = _createTempDir('fanoos-deb-update');
    var keepTempDir = false;
    try {
      final dirChmod = await _processRunner(
        'chmod',
        <String>['0755', tempDir.path],
      );
      if (dirChmod.exitCode != 0) {
        throw const DelfanException(
          'Failed to set permissions on package staging directory.',
        );
      }
      final safeName = p.basename(asset.name);
      final debFile = File(p.join(tempDir.path, safeName));
      final actualHash = await _downloadAndHashToFile(
        url: Uri.parse(asset.downloadUrl),
        destination: debFile,
        expectedSizeHint: asset.sizeBytes,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      if (actualHash != expectedHash) {
        throw const DelfanException('Update checksum verification failed.');
      }
      if (cancelToken.isCancelled) {
        throw const UpdateCancelledException();
      }
      final debChmod = await _processRunner(
        'chmod',
        <String>['0644', debFile.path],
      );
      if (debChmod.exitCode != 0) {
        throw const DelfanException(
          'Failed to set permissions on downloaded package.',
        );
      }
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.installing),
      );

      final pkexecPath = _executableResolver('pkexec');
      final aptGetPath = _executableResolver('apt-get');
      if (pkexecPath != null && aptGetPath != null) {
        final result = await _processRunner(
          pkexecPath,
          <String>[aptGetPath, 'install', '-y', '--', debFile.path],
        );
        if (result.exitCode == 126) {
          throw const UpdateCancelledException();
        }
        if (result.exitCode == 127) {
          throw const DelfanException(
            'Authorization agent (polkit) is unavailable or failed (exit 127).',
          );
        }
        if (result.exitCode != 0) {
          final stderrText = result.stderr.toString().trim();
          throw DelfanException(
            stderrText.isEmpty
                ? 'Package installation failed (exit ${result.exitCode}).'
                : 'Package installation failed: $stderrText',
          );
        }
        // Clean up before _exitApp(0), because dart:io exit(0) skips finally blocks.
        _safeDeleteDir(tempDir);
        keepTempDir = true;
        final cleanEnv = buildCleanRelaunchEnvironment(_environment);
        final relaunchPath = _fileExists('/usr/bin/fanoos')
            ? '/usr/bin/fanoos'
            : (installTarget.executableName.isNotEmpty
                ? installTarget.executableName
                : '/usr/bin/fanoos');
        await _detachedProcessStarter(
          relaunchPath,
          const <String>[],
          environment: cleanEnv,
          includeParentEnvironment: false,
        );
        onProgress(
          const UpdateInstallProgress(phase: UpdateInstallPhase.completed),
        );
        _exitApp(0);
        return;
      }

      final xdgOpenPath = _executableResolver('xdg-open');
      if (xdgOpenPath != null) {
        await _detachedProcessStarter(
          xdgOpenPath,
          <String>[debFile.path],
          environment: buildCleanRelaunchEnvironment(_environment),
          includeParentEnvironment: false,
        );
        keepTempDir = true;
        onProgress(
          const UpdateInstallProgress(phase: UpdateInstallPhase.completed),
        );
        return;
      }

      throw const DelfanException(
        'No supported installer found (pkexec/apt-get or xdg-open).',
      );
    } finally {
      if (!keepTempDir) {
        _safeDeleteDir(tempDir);
      }
    }
  }

  String _resolveWindowsPowerShell() {
    final sysRoot = _environment['SystemRoot'] ?? _environment['SYSTEMROOT'];
    if (sysRoot != null && sysRoot.trim().isNotEmpty) {
      final candidate = p.windows.join(
        sysRoot.trim(),
        'System32',
        'WindowsPowerShell',
        'v1.0',
        'powershell.exe',
      );
      if (File(candidate).existsSync()) {
        return candidate;
      }
    }
    return _executableResolver('powershell.exe') ?? 'powershell.exe';
  }

  Future<void> _installWindowsPortable({
    required ReleaseAssetInfo asset,
    required String expectedHash,
    required void Function(UpdateInstallProgress progress) onProgress,
    required UpdateCancellationToken cancelToken,
  }) async {
    final tempDir = _createTempDir('fanoos-win-update');
    var handedOff = false;
    try {
      final zipFile = File(p.join(tempDir.path, 'update.zip'));
      final actualHash = await _downloadAndHashToFile(
        url: Uri.parse(asset.downloadUrl),
        destination: zipFile,
        expectedSizeHint: asset.sizeBytes,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      if (actualHash != expectedHash) {
        throw const DelfanException('Update checksum verification failed.');
      }
      if (cancelToken.isCancelled) {
        throw const UpdateCancelledException();
      }
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.installing),
      );

      final scriptFile = File(p.join(tempDir.path, 'apply-update.ps1'));
      scriptFile.writeAsStringSync(
        buildWindowsPortableUpdaterScript(),
        flush: true,
      );

      final powerShell = _resolveWindowsPowerShell();
      await _detachedProcessStarter(
        powerShell,
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-File',
          scriptFile.path,
          '$_currentPid',
          zipFile.path,
          installTarget.installPath,
          tempDir.path,
          installTarget.executableName,
        ],
        includeParentEnvironment: true,
        workingDirectory: tempDir.path,
      );
      handedOff = true;
      onProgress(
        const UpdateInstallProgress(phase: UpdateInstallPhase.completed),
      );
      _exitApp(0);
    } finally {
      if (!handedOff) {
        _safeDeleteDir(tempDir);
      }
    }
  }

  @override
  void close() {
    if (_ownsClient) {
      _http.close();
    }
  }
}
