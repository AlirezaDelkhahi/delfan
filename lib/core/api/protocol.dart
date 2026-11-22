import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'delfan_exceptions.dart';
import 'models/media_details.dart';

const String defaultBaseUrl = 'http://googfilmazappfordownfilmmedis.xyz';
const String githubFallbackUrl =
    'https://raw.githubusercontent.com/fj2016/delfa/main/list';
const String apiKey = 'pwep5d4sdoe0ewsosa7d563d';
const String appVersionSalt = 'c215sfxd545fgs';
const String appVersion = '2';
const String versionSp = 'ورژن 2';
const String appName = 'Delfan';

final Random _secureRandom = Random.secure();

bool isValidHttpUrl(String url) {
  if (url.isEmpty || url != url.trim()) {
    return false;
  }
  if (url.contains('\n') || url.contains('\r') || url.contains(' ')) {
    return false;
  }
  final parsed = Uri.tryParse(url);
  if (parsed == null) {
    return false;
  }
  return (parsed.scheme == 'http' || parsed.scheme == 'https') &&
      parsed.host.isNotEmpty;
}

String md5Hex(String text) {
  return md5.convert(utf8.encode(text)).toString().toLowerCase();
}

String computeAnHash(Object q1, Object q2) {
  final n1 = int.parse(q1.toString().trim());
  final n2 = int.parse(q2.toString().trim());
  return md5Hex('${n2 + n1 + 101}');
}

String buildEndpointUrl(
  String baseUrl,
  String endpoint,
  String action, {
  String apiKey = apiKey,
  int? pageNo,
}) {
  final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
  final base =
      '$cleanBase/app-plus/$endpoint.php?key=$apiKey&action=$action';
  if (pageNo != null) {
    return '$base&pageno=$pageNo';
  }
  return base;
}

String _defaultTimestamp() {
  final now = DateTime.now().toUtc();
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  final wd = weekdays[now.weekday - 1];
  final mo = months[now.month - 1];
  return '$wd $mo ${two(now.day)} ${two(now.hour)}:${two(now.minute)}:${two(now.second)} UTC ${now.year}';
}

String buildBody(
  String rawAuth, {
  int? randInt,
  String? timestamp,
}) {
  final r = randInt ?? _secureRandom.nextInt(500);
  final ts = timestamp ?? _defaultTimestamp();
  final prefix = md5Hex('${r}cotation');
  final suffix = md5Hex('${ts}cotation');
  return '$prefix${rawAuth}fdaa94a151e2c5d474a290e8${rawAuth}y87mdjsodon$appVersionSalt$suffix';
}

List<dynamic> parseJsonList(dynamic value) {
  if (value == null) {
    return <dynamic>[];
  }
  if (value is List) {
    return List<dynamic>.from(value);
  }
  if (value is String) {
    final stripped = value.trim();
    if (stripped.isEmpty) {
      return <dynamic>[];
    }
    try {
      final decoded = jsonDecode(stripped);
      if (decoded is List) {
        return List<dynamic>.from(decoded);
      }
      throw const DelfanApiException(
        'Invalid nested JSON array in response: decoded value is not a List',
      );
    } on FormatException catch (exc) {
      throw DelfanApiException('Invalid nested JSON array in response: $exc');
    }
  }
  throw const DelfanApiException(
    'Invalid nested JSON array in response: unsupported type',
  );
}

String rewriteCdnUrl(String url, CdnRewriteParts parts) {
  if (url.isEmpty || url.length <= 10 || parts.htt.isEmpty) {
    return url;
  }
  final segments = url.split('/');
  while (segments.isNotEmpty && segments.last.isEmpty) {
    segments.removeLast();
  }
  if (segments.length <= 3) {
    return url;
  }
  final pathSuffix = segments.sublist(3).join('/');
  return '${parts.htt}${parts.videoSizer}${parts.searchPlay}${parts.ply}${parts.haveHd}$pathSuffix';
}

String getPlayFlag(MediaLink linkItem, String mode) {
  if (mode == 'mpp') {
    return linkItem.btnPlayOnline;
  }
  if (mode == 'vcp') {
    return linkItem.btnPlayVlc;
  }
  throw ArgumentError.value(
    mode,
    'mode',
    "Unsupported playback mode (expected 'mpp' or 'vcp')",
  );
}

String effectivePlayMode(MediaLink linkItem, String preferredMode) {
  if (preferredMode == 'mpp') {
    return 'mpp';
  }
  if (preferredMode == 'vcp') {
    if (linkItem.btnPlayVlc.trim().isEmpty) {
      return 'mpp';
    }
    return 'vcp';
  }
  throw ArgumentError.value(
    preferredMode,
    'preferredMode',
    "Unsupported playback mode (expected 'mpp' or 'vcp')",
  );
}

String resolvePlayUrl(
  MediaLink linkItem,
  CdnRewriteParts cdn, {
  String mode = 'mpp',
  bool forceRewrite = false,
  bool? isLoggedIn,
  bool? isVip,
}) {
  final effectiveMode = effectivePlayMode(linkItem, mode);
  final flag = getPlayFlag(linkItem, effectiveMode);
  final cleanLink = linkItem.link.trim();
  if (cleanLink.isEmpty) {
    throw const DelfanApiException('Playable link URL is empty.');
  }
  if (!forceRewrite && flag.startsWith('F')) {
    throw DisabledLinkException(flag: flag, mode: effectiveMode);
  }
  if (!forceRewrite && (flag == 'TTT' || flag == 'TTF')) {
    if (isLoggedIn != null && !isLoggedIn) {
      throw const VipRequiredException(
        'This link requires an account. Please log in first.',
      );
    }
    if (isVip != null && !isVip) {
      throw const VipRequiredException(
        'This link requires an active subscription.',
      );
    }
  }
  if (forceRewrite || flag == 'TFT' || flag == 'TTT') {
    return rewriteCdnUrl(
      '${linkItem.link}${linkItem.end}&s=$effectiveMode',
      cdn,
    );
  }
  return linkItem.link;
}

const Set<String> _archiveSubtitleExtensions = <String>{
  '.zip',
  '.rar',
  '.7z',
  '.tar',
  '.gz',
};

/// Returns true when [url] is a valid HTTP/HTTPS subtitle URL and not a
/// compressed archive pack (e.g. `.zip` or `.rar`) that players cannot open
/// directly as a subtitle stream.
bool isPlayableSubtitleUrl(String url) {
  final clean = url.trim();
  if (!isValidHttpUrl(clean)) {
    return false;
  }
  final parsed = Uri.tryParse(clean);
  if (parsed == null) {
    return false;
  }
  final lowerPath = parsed.path.toLowerCase();
  for (final ext in _archiveSubtitleExtensions) {
    if (lowerPath.endsWith(ext)) {
      return false;
    }
  }
  return true;
}

List<SubtitleItem> collectSubtitles(VideoDetails details, MediaLink? link) {
  final seen = <String>{};
  final result = <SubtitleItem>[];
  for (final sub in details.subtitles) {
    final url = sub.link.trim();
    if (isPlayableSubtitleUrl(url) && seen.add(url)) {
      result.add(
        SubtitleItem(
          title: sub.title.trim().isEmpty ? url : sub.title,
          link: url,
        ),
      );
    }
  }
  final linkSub = link?.subtitle.trim() ?? '';
  if (isPlayableSubtitleUrl(linkSub) && seen.add(linkSub)) {
    result.add(SubtitleItem(title: 'Link subtitle', link: linkSub));
  }
  return result;
}
