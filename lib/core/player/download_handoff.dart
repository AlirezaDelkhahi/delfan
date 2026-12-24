import 'dart:io' show Platform;

import 'stream_url_resolver.dart';

final RegExp _unsafeUrlChars = RegExp(r'[\x00-\x20\x7f"\\]');
final RegExp _encodedTraversal = RegExp(r'%(?:2e|2f|5c)', caseSensitive: false);
final RegExp _unsafeFilenameChars = RegExp(r'''[<>:"/\\|?*\x00-\x1f;$`']''');
final RegExp _whitespaceRun = RegExp(r'\s+');
final RegExp _edgeUnderscoreOrDot = RegExp(r'^[_.]+|[_.]+$');
final RegExp _trailingUnderscoreOrDot = RegExp(r'[_.]+$');

const Set<String> _allowedVideoExtensions = <String>{
  'mkv',
  'mp4',
  'm4v',
  'webm',
  'ts',
};

const int _maxFilenameBaseLength = 80;
const String _defaultFilenameBase = 'delfan_video';

class ResolvedDownloadInfo {
  const ResolvedDownloadInfo({
    required this.directUrl,
    required this.fallbackUrl,
    required this.filename,
    required this.curlCommand,
    required this.aria2Command,
  });

  final String directUrl;
  final String fallbackUrl;
  final String filename;
  final String curlCommand;
  final String aria2Command;
}

bool isSafeExternalHttpUrl(String rawUrl) {
  if (rawUrl.isEmpty || _unsafeUrlChars.hasMatch(rawUrl)) {
    return false;
  }
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) {
    return false;
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    return false;
  }
  if (uri.userInfo.isNotEmpty || uri.host.isEmpty) {
    return false;
  }
  return true;
}

bool isAllowedImdbUrl(String rawUrl) {
  if (rawUrl.isEmpty ||
      _unsafeUrlChars.hasMatch(rawUrl) ||
      _encodedTraversal.hasMatch(rawUrl)) {
    return false;
  }
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) {
    return false;
  }
  if (uri.scheme != 'https' || uri.host.toLowerCase() != 'www.imdb.com') {
    return false;
  }
  if (uri.userInfo.isNotEmpty || (uri.hasPort && uri.port != 443)) {
    return false;
  }
  if (uri.path != '/find' && uri.path != '/find/') {
    return false;
  }
  return true;
}

String _extractVideoExtension(String? streamUrl) {
  if (streamUrl == null || streamUrl.isEmpty) {
    return 'mp4';
  }
  final path = Uri.tryParse(streamUrl)?.path ?? '';
  final dotIdx = path.lastIndexOf('.');
  if (dotIdx <= path.lastIndexOf('/') || dotIdx >= path.length - 1) {
    return 'mp4';
  }
  final candidate = path.substring(dotIdx + 1).toLowerCase();
  return _allowedVideoExtensions.contains(candidate) ? candidate : 'mp4';
}

String sanitizeDownloadFilename(String rawTitle, {String? streamUrl}) {
  final ext = _extractVideoExtension(streamUrl);
  var base = rawTitle
      .replaceAll(_unsafeFilenameChars, '')
      .replaceAll(_whitespaceRun, '_')
      .replaceAll(_edgeUnderscoreOrDot, '');
  if (base.length > _maxFilenameBaseLength) {
    base = base
        .substring(0, _maxFilenameBaseLength)
        .replaceAll(_trailingUnderscoreOrDot, '');
  }
  if (base.isEmpty) {
    base = _defaultFilenameBase;
  }
  return '$base.$ext';
}

String shellSingleQuote(String value) {
  return "'${value.replaceAll("'", r"'\''")}'";
}

String powerShellSingleQuote(String value) {
  return "'${value.replaceAll("'", "''")}'";
}

String buildCurlDownloadCommand(
  String url, {
  required String filename,
  String userAgent = streamPlayerUserAgent,
  bool? isWindows,
}) {
  final win = isWindows ?? Platform.isWindows;
  final quote = win ? powerShellSingleQuote : shellSingleQuote;
  final exe = win ? 'curl.exe' : 'curl';
  return '$exe -L -A ${quote(userAgent)} '
      '-o ${quote(filename)} '
      '${quote(url)}';
}

String buildAria2cDownloadCommand(
  String url, {
  required String filename,
  String userAgent = streamPlayerUserAgent,
  bool? isWindows,
}) {
  final win = isWindows ?? Platform.isWindows;
  final quote = win ? powerShellSingleQuote : shellSingleQuote;
  final uaArg = win
      ? quote('--user-agent=$userAgent')
      : '--user-agent=${quote(userAgent)}';
  return 'aria2c -x 8 -s 8 $uaArg '
      '-o ${quote(filename)} '
      '${quote(url)}';
}
