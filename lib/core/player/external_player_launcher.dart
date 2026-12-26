import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../api/delfan_exceptions.dart';
import '../api/models/media_details.dart';
import '../api/protocol.dart';
import '../storage/file_permissions.dart';
import 'external_player_interface.dart';
import 'stream_url_resolver.dart';

typedef ProcessStarter = Future<void> Function(
  String executable,
  List<String> arguments,
);

typedef ExecutableResolver = String? Function(String executableName);

typedef AndroidVlcLauncher = Future<void> Function({
  required String streamUrl,
  String? title,
  String? subtitlePath,
  String? subtitleUrl,
});

const MethodChannel _externalPlayerChannel = MethodChannel(
  'com.delfan/external_player',
);

Future<void> defaultLaunchAndroidVlc({
  required String streamUrl,
  String? title,
  String? subtitlePath,
  String? subtitleUrl,
}) async {
  try {
    await _externalPlayerChannel.invokeMethod<bool>(
      'openInVlc',
      <String, dynamic>{
        'url': streamUrl,
        'title': title,
        'subtitlePath': subtitlePath,
        'subtitleUrl': subtitleUrl,
      },
    );
  } on PlatformException catch (exc) {
    if (exc.code == 'VLC_NOT_INSTALLED') {
      throw const DelfanException(
        'VLC for Android is not installed. Please install VLC from Google Play.',
      );
    }
    throw DelfanException(exc.message ?? 'Failed to open stream in VLC.');
  }
}

const Set<String> _windowsExecutableExtensions = <String>{
  '.exe',
  '.com',
};

String? _lookupEnvCaseInsensitive(Map<String, String> env, String key) {
  final target = key.toLowerCase();
  for (final entry in env.entries) {
    if (entry.key.toLowerCase() == target) {
      return entry.value;
    }
  }
  return null;
}

String? _stripSurroundingQuotes(String value) {
  var result = value.trim();
  if (result.length >= 2 && result.startsWith('"') && result.endsWith('"')) {
    result = result.substring(1, result.length - 1).trim();
  }
  return result.isEmpty ? null : result;
}

String? resolveExecutableForPlatform(
  String executableName, {
  required bool isWindows,
  required Map<String, String> environment,
}) {
  final clean = isWindows ? _stripSurroundingQuotes(executableName) : executableName.trim();
  if (clean == null || clean.isEmpty) {
    return null;
  }

  final checkPosixMode = !isWindows && (Platform.isLinux || Platform.isMacOS);
  bool isRunnableFile(File f) {
    if (!f.existsSync()) {
      return false;
    }
    if (checkPosixMode) {
      final mode = f.statSync().mode;
      if ((mode & 0x49) == 0) {
        return false;
      }
    }
    return true;
  }

  if (clean.contains('/') || clean.contains(r'\') || p.isAbsolute(clean)) {
    final f = File(clean);
    return isRunnableFile(f) ? f.path : null;
  }

  final candidates = <String>[
    if (isWindows &&
        !_windowsExecutableExtensions.contains(p.extension(clean).toLowerCase()))
      ...<String>['$clean.exe', '$clean.com', clean]
    else
      clean,
  ];

  final pathEnv =
      (isWindows ? _lookupEnvCaseInsensitive(environment, 'PATH') : environment['PATH']) ??
      '';
  final delimiter = isWindows ? ';' : ':';
  for (final rawDir in pathEnv.split(delimiter)) {
    final dir = _stripSurroundingQuotes(rawDir);
    if (dir == null) continue;
    for (final name in candidates) {
      final candidate = File(p.join(dir, name));
      if (isRunnableFile(candidate)) {
        return candidate.path;
      }
    }
  }

  if (isWindows) {
    final lowerName = clean.toLowerCase();
    final progFiles =
        _lookupEnvCaseInsensitive(environment, 'ProgramFiles') ??
        r'C:\Program Files';
    final progFilesX86 =
        _lookupEnvCaseInsensitive(environment, 'ProgramFiles(x86)') ??
        r'C:\Program Files (x86)';
    final localAppData = _lookupEnvCaseInsensitive(environment, 'LOCALAPPDATA');
    final userProfile = _lookupEnvCaseInsensitive(environment, 'USERPROFILE');

    final fallbacks = <String>[
      if (lowerName == 'vlc' || lowerName == 'vlc.exe') ...<String>[
        p.joinAll(<String>[progFiles, 'VideoLAN', 'VLC', 'vlc.exe']),
        p.joinAll(<String>[progFilesX86, 'VideoLAN', 'VLC', 'vlc.exe']),
      ] else if (lowerName == 'mpv' || lowerName == 'mpv.exe') ...<String>[
        if (localAppData != null && localAppData.trim().isNotEmpty)
          p.joinAll(<String>[localAppData, 'Programs', 'mpv', 'mpv.exe']),
        p.joinAll(<String>[progFiles, 'mpv', 'mpv.exe']),
        if (userProfile != null && userProfile.trim().isNotEmpty)
          p.joinAll(<String>[userProfile, 'scoop', 'shims', 'mpv.exe']),
      ],
    ];

    for (final path in fallbacks) {
      final candidate = File(path);
      if (candidate.existsSync()) {
        return candidate.path;
      }
    }
  }

  return null;
}

String? defaultResolveExecutable(String executableName) {
  return resolveExecutableForPlatform(
    executableName,
    isWindows: Platform.isWindows,
    environment: Platform.environment,
  );
}

Map<String, String> buildExternalPlayerEnvironment(
  Map<String, String> parentEnv,
) {
  final env = Map<String, String>.from(parentEnv);
  env.remove('LIBMPV_LIBRARY_PATH');
  env.remove('DELFAN_ORIG_LD_LIBRARY_PATH');
  final delfanAppDir = (env.remove('DELFAN_APPDIR') ?? '').trim();
  final fanoosAppDir = (env.remove('FANOOS_APPDIR') ?? '').trim();

  if (parentEnv.containsKey('DELFAN_ORIG_LD_LIBRARY_PATH')) {
    final orig = parentEnv['DELFAN_ORIG_LD_LIBRARY_PATH'] ?? '';
    if (orig == '__UNSET__' || orig.isEmpty) {
      env.remove('LD_LIBRARY_PATH');
    } else {
      env['LD_LIBRARY_PATH'] = orig;
    }
    return env;
  }

  final appDir = (parentEnv['APPDIR'] ??
          (fanoosAppDir.isNotEmpty ? fanoosAppDir : delfanAppDir))
      .trim();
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
  if (Platform.isWindows) {
    await Process.start(
      executable,
      arguments,
      runInShell: false,
      mode: ProcessStartMode.detached,
      includeParentEnvironment: true,
    );
    return;
  }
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
    AndroidVlcLauncher? androidVlcLauncher,
    bool? isAndroidOverride,
    StreamUrlResolver? streamUrlResolver,
    Directory? subtitleTempRoot,
    this.subtitleTimeout = const Duration(seconds: 10),
    this.maxSubtitleBytes = 5 * 1024 * 1024,
  }) : _http = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _processStarter = processStarter ?? defaultStartDetachedProcess,
       _executableResolver = executableResolver ?? defaultResolveExecutable,
       _androidVlcLauncher = androidVlcLauncher ?? defaultLaunchAndroidVlc,
       _isAndroid = isAndroidOverride ?? Platform.isAndroid,
       _streamUrlResolver = streamUrlResolver,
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
  final AndroidVlcLauncher _androidVlcLauncher;
  final bool _isAndroid;
  final StreamUrlResolver? _streamUrlResolver;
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

    var finalStreamUrl = resolvedUrl;
    if (_streamUrlResolver != null) {
      final candidate = (await _streamUrlResolver(resolvedUrl)).trim();
      if (isValidHttpUrl(candidate)) {
        finalStreamUrl = candidate;
      }
    }

    final cleanSub = (subtitleUrl ?? '').trim();
    final cleanTitle = _sanitizeMediaTitle(mediaTitle ?? '');

    if (_isAndroid) {
      if (target != ExternalPlayerTarget.vlc) {
        throw const DelfanException(
          'Only VLC external playback is supported on Android.',
        );
      }
      String? subtitleTempPath;
      if (cleanSub.isNotEmpty) {
        subtitleTempPath = await _downloadSubtitleToTempFile(cleanSub);
      }
      await _androidVlcLauncher(
        streamUrl: finalStreamUrl,
        title: cleanTitle.isEmpty ? null : cleanTitle,
        subtitlePath: subtitleTempPath,
        subtitleUrl: cleanSub.isEmpty ? null : cleanSub,
      );
      return ExternalLaunchResult(
        executable: 'org.videolan.vlc',
        args: <String>[finalStreamUrl],
        resolvedStreamUrl: finalStreamUrl,
        subtitleTempPath: subtitleTempPath,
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

    if (target == ExternalPlayerTarget.vlc) {
      if (cleanTitle.isNotEmpty) {
        args.add('--meta-title=$cleanTitle');
      }
      if (cleanSub.isNotEmpty) {
        subtitleTempPath = await _downloadSubtitleToTempFile(cleanSub);
        args.add('--sub-file=$subtitleTempPath');
      }
      args.addAll(<String>['--', finalStreamUrl]);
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
      args.addAll(<String>['--', finalStreamUrl]);
    } else {
      args.addAll(<String>['--', finalStreamUrl]);
    }

    await _processStarter(resolvedBin, args);
    return ExternalLaunchResult(
      executable: resolvedBin,
      args: args,
      resolvedStreamUrl: finalStreamUrl,
      subtitleTempPath: subtitleTempPath,
    );
  }
}
