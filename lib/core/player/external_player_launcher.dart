import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../api/delfan_exceptions.dart';
import '../api/models/media_details.dart';
import '../api/protocol.dart';
import '../storage/file_permissions.dart';
import 'external_player_interface.dart';

typedef ProcessStarter = Future<void> Function(
  String executable,
  List<String> arguments,
);

typedef ExecutableResolver = String? Function(String executableName);

String? defaultResolveExecutable(String executableName) {
  final clean = executableName.trim();
  if (clean.isEmpty) {
    return null;
  }
  if (clean.contains(p.separator) || p.isAbsolute(clean)) {
    final f = File(clean);
    if (!f.existsSync()) {
      return null;
    }
    if (Platform.isLinux || Platform.isMacOS) {
      final mode = f.statSync().mode;
      if ((mode & 0x49) == 0) {
        return null;
      }
    }
    return f.path;
  }

  final pathEnv = Platform.environment['PATH'] ?? '';
  for (final dir in pathEnv.split(Platform.isWindows ? ';' : ':')) {
    if (dir.trim().isEmpty) continue;
    final candidate = File(p.join(dir, clean));
    if (candidate.existsSync()) {
      if (Platform.isLinux || Platform.isMacOS) {
        final mode = candidate.statSync().mode;
        if ((mode & 0x49) == 0) continue;
      }
      return candidate.path;
    }
  }
  return null;
}

Map<String, String> buildExternalPlayerEnvironment(
  Map<String, String> parentEnv,
) {
  final env = Map<String, String>.from(parentEnv);
  env.remove('LIBMPV_LIBRARY_PATH');
  env.remove('DELFAN_ORIG_LD_LIBRARY_PATH');
  final delfanAppDir = (env.remove('DELFAN_APPDIR') ?? '').trim();

  if (parentEnv.containsKey('DELFAN_ORIG_LD_LIBRARY_PATH')) {
    final orig = parentEnv['DELFAN_ORIG_LD_LIBRARY_PATH'] ?? '';
    if (orig == '__UNSET__' || orig.isEmpty) {
      env.remove('LD_LIBRARY_PATH');
    } else {
      env['LD_LIBRARY_PATH'] = orig;
    }
    return env;
  }

  final appDir = (parentEnv['APPDIR'] ?? delfanAppDir).trim();
  if (appDir.isNotEmpty && env.containsKey('LD_LIBRARY_PATH')) {
    final filtered = env['LD_LIBRARY_PATH']!
        .split(':')
        .where((entry) => entry.isNotEmpty && !entry.startsWith(appDir))
        .toList();
    if (filtered.isEmpty) {
      env.remove('LD_LIBRARY_PATH');
    } else {
      env['LD_LIBRARY_PATH'] = filtered.join(':');
    }
  }
  return env;
}

Future<void> defaultStartDetachedProcess(
  String executable,
  List<String> arguments,
) async {
  await Process.start(
    executable,
    arguments,
    runInShell: false,
    mode: ProcessStartMode.detached,
    includeParentEnvironment: false,
    environment: buildExternalPlayerEnvironment(Platform.environment),
  );
}

class ExternalPlayerLauncher implements ExternalPlayerInterface {
  ExternalPlayerLauncher({
    http.Client? httpClient,
    ProcessStarter? processStarter,
    ExecutableResolver? executableResolver,
    Directory? subtitleTempRoot,
    this.subtitleTimeout = const Duration(seconds: 10),
    this.maxSubtitleBytes = 5 * 1024 * 1024,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _processStarter = processStarter ?? defaultStartDetachedProcess,
       _executableResolver = executableResolver ?? defaultResolveExecutable,
       _subtitleTempRoot = subtitleTempRoot;

  static const Set<String> _allowedSubExts = <String>{
    '.srt',
    '.vtt',
    '.ass',
    '.ssa',
  };

  final http.Client _http;
  final bool _ownsHttpClient;
  final ProcessStarter _processStarter;
  final ExecutableResolver _executableResolver;
  final Directory? _subtitleTempRoot;
  final Duration subtitleTimeout;
  final int maxSubtitleBytes;

  bool _dirSecured = false;

  @override
  String? resolveExecutable(String executableName) {
    return _executableResolver(executableName);
  }

  @override
  void close() {
    if (_ownsHttpClient) {
      _http.close();
    }
  }

  String _sanitizeMediaTitle(String raw) {
    return raw
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _safeSubtitleExtension(Uri uri) {
    final ext = p.extension(uri.path).toLowerCase();
    return _allowedSubExts.contains(ext) ? ext : '.srt';
  }

  Directory _ensurePrivateSubtitleDir() {
    final base = _subtitleTempRoot ??
        Directory(p.join(Directory.systemTemp.path, 'delfan-linux-subs'));
    if (!base.existsSync()) {
      base.createSync(recursive: true);
    }
    if (!_dirSecured) {
      applySecurePermissions(base.path, '700');
      _dirSecured = true;
    }
    return base;
  }

  void _cleanupStaleSubtitles(Directory dir) {
    try {
      final cutoff = DateTime.now().subtract(const Duration(hours: 6));
      for (final entity in dir.listSync()) {
        if (entity is File &&
            _allowedSubExts.contains(p.extension(entity.path).toLowerCase())) {
          final stat = entity.statSync();
          if (stat.modified.isBefore(cutoff)) {
            entity.deleteSync();
          }
        }
      }
    } on Object {
      // Best-effort cleanup.
    }
  }

  Future<String> _downloadSubtitleToTempFile(String subtitleUrl) async {
    final cleanUrl = subtitleUrl.trim();
    if (!isValidHttpUrl(cleanUrl)) {
      throw const DelfanApiException(
        'Subtitle URL must be a valid HTTP or HTTPS URL.',
      );
    }

    final uri = Uri.parse(cleanUrl);
    final http.StreamedResponse response;
    try {
      final request = http.Request('GET', uri);
      response = await _http.send(request).timeout(subtitleTimeout);
    } on Object catch (exc) {
      throw DelfanNetworkException('Failed to download subtitle: $exc');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.stream.listen((_) {}).cancel();
      throw DelfanNetworkException(
        'Subtitle download failed with HTTP ${response.statusCode}.',
      );
    }

    final declaredLength = response.contentLength;
    if (declaredLength != null && declaredLength > maxSubtitleBytes) {
      await response.stream.listen((_) {}).cancel();
      throw DelfanApiException(
        'Subtitle file exceeds maximum size limit ($maxSubtitleBytes bytes).',
      );
    }

    final bytes = <int>[];
    final iterator = StreamIterator<List<int>>(
      response.stream.timeout(subtitleTimeout),
    );
    try {
      while (await iterator.moveNext()) {
        bytes.addAll(iterator.current);
        if (bytes.length > maxSubtitleBytes) {
          throw DelfanApiException(
            'Subtitle file exceeds maximum size limit ($maxSubtitleBytes bytes).',
          );
        }
      }
    } finally {
      await iterator.cancel();
    }

    final dir = _ensurePrivateSubtitleDir();
    _cleanupStaleSubtitles(dir);
    final rnd = Random.secure().nextInt(1 << 31).toRadixString(16);
    final ext = _safeSubtitleExtension(uri);
    final file = File(p.join(dir.path, 'sub_$rnd$ext'));
    file.createSync(exclusive: true);
    applySecurePermissions(file.path, '600');
    file.writeAsBytesSync(bytes, flush: true);
    return file.path;
  }

  @override
  Future<ExternalLaunchResult> launch({
    required ExternalPlayerTarget target,
    required MediaLink link,
    required CdnRewriteParts cdn,
    String? subtitleUrl,
    String? mediaTitle,
    String? customExecutablePath,
    bool isLoggedIn = false,
    bool isVip = false,
  }) async {
    final preferredMode =
        target == ExternalPlayerTarget.vlc ? 'vcp' : 'mpp';
    final resolvedUrl = resolvePlayUrl(
      link,
      cdn,
      mode: preferredMode,
      isLoggedIn: isLoggedIn,
      isVip: isVip,
    ).trim();

    if (!isValidHttpUrl(resolvedUrl)) {
      throw const DelfanApiException(
        'Resolved playback URL is not a valid HTTP/HTTPS stream URL.',
      );
    }

    final String binaryName;
    switch (target) {
      case ExternalPlayerTarget.vlc:
        binaryName = 'vlc';
      case ExternalPlayerTarget.mpv:
        binaryName = 'mpv';
      case ExternalPlayerTarget.custom:
        binaryName = (customExecutablePath ?? '').trim();
        if (binaryName.isEmpty) {
          throw const DelfanException(
            'Custom external player path is not configured.',
          );
        }
    }

    final resolvedBin = _executableResolver(binaryName);
    if (resolvedBin == null) {
      throw DelfanException(
        "External player '$binaryName' was not found or is not executable.",
      );
    }

    final args = <String>[];
    String? subtitleTempPath;
    final cleanSub = (subtitleUrl ?? '').trim();
    final cleanTitle = _sanitizeMediaTitle(mediaTitle ?? '');

    if (target == ExternalPlayerTarget.vlc) {
      if (cleanTitle.isNotEmpty) {
        args.add('--meta-title=$cleanTitle');
      }
      if (cleanSub.isNotEmpty) {
        subtitleTempPath = await _downloadSubtitleToTempFile(cleanSub);
        args.add('--sub-file=$subtitleTempPath');
      }
      args.addAll(<String>['--', resolvedUrl]);
    } else if (target == ExternalPlayerTarget.mpv) {
      if (cleanTitle.isNotEmpty) {
        args.add('--force-media-title=$cleanTitle');
      }
      if (cleanSub.isNotEmpty) {
        if (!isValidHttpUrl(cleanSub)) {
          throw const DelfanApiException(
            'Subtitle URL must be a valid HTTP or HTTPS URL.',
          );
        }
        args.add('--sub-file=$cleanSub');
      }
      args.addAll(<String>['--', resolvedUrl]);
    } else {
      args.addAll(<String>['--', resolvedUrl]);
    }

    await _processStarter(resolvedBin, args);
    return ExternalLaunchResult(
      executable: resolvedBin,
      args: args,
      resolvedStreamUrl: resolvedUrl,
      subtitleTempPath: subtitleTempPath,
    );
  }
}
