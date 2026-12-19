import 'dart:async';

import 'package:http/http.dart' as http;

import '../api/protocol.dart';

typedef StreamUrlResolver = Future<String> Function(String rawUrl);

// Delfan's `play.php` rejects browser User-Agent strings (`Mozilla/` / `Chrome/`)
// with an HTTP 200 HTML paywall page instead of a 302 redirect, so both the
// redirect resolver and libmpv must send a native media-player User-Agent.
const String streamPlayerUserAgent = 'ExoPlayerLib/2.19.1';

const Set<int> _redirectStatusCodes = <int>{301, 302, 303, 307, 308};

Future<void> _closeResponseStream(http.StreamedResponse response) async {
  try {
    await response.stream.listen((_) {}).cancel();
  } on Object {
    // Best-effort socket cleanup.
  }
}

String _extractLocationHeader(Map<String, String> headers) {
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == 'location') {
      return entry.value.trim();
    }
  }
  return '';
}

/// Follows HTTP redirect hops (typically `play-link/play.php` -> CDN) so the
/// built-in player (`libmpv`) can open the direct `.mkv`/`.mp4` target URL
/// directly without re-running multi-domain 302 chains on every byte-range seek.
/// (External players like VLC handle redirects natively with their own HTTP stack.)
///
/// Fails open: if any network or parsing error occurs, returns the furthest
/// valid HTTP/HTTPS URL reached (or [rawUrl] if hop 0 failed).
Future<String> resolveFinalStreamUrl(
  String rawUrl, {
  http.Client? httpClient,
  int maxRedirects = 6,
  Duration timeout = const Duration(seconds: 10),
  Duration? totalTimeout,
  String userAgent = streamPlayerUserAgent,
}) async {
  final clean = rawUrl.trim();
  if (!isValidHttpUrl(clean) || maxRedirects <= 0) {
    return rawUrl;
  }

  final client = httpClient ?? http.Client();
  final ownsClient = httpClient == null;
  var currentUri = Uri.parse(clean);
  final overallBudget = totalTimeout ?? Duration(milliseconds: timeout.inMilliseconds * 2);
  final deadline = DateTime.now().add(overallBudget);

  try {
    for (var hop = 0; hop < maxRedirects; hop++) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        break;
      }
      final probeTimeout = remaining < timeout ? remaining : timeout;

      Future<({int status, String location})> probe(
        String method, {
        Map<String, String> headers = const <String, String>{},
      }) async {
        final req = http.Request(method, currentUri)..followRedirects = false;
        if (userAgent.trim().isNotEmpty) {
          req.headers['User-Agent'] = userAgent;
        }
        req.headers.addAll(headers);
        final response = await client.send(req).timeout(probeTimeout);
        try {
          return (
            status: response.statusCode,
            location: _extractLocationHeader(response.headers),
          );
        } finally {
          await _closeResponseStream(response);
        }
      }

      var result = await probe('HEAD');
      if (result.status == 400 ||
          result.status == 403 ||
          result.status == 405 ||
          result.status == 501) {
        result = await probe(
          'GET',
          headers: const <String, String>{'Range': 'bytes=0-0'},
        );
      }

      if (!_redirectStatusCodes.contains(result.status) ||
          result.location.isEmpty) {
        break;
      }

      final Uri nextUri;
      try {
        nextUri = currentUri.resolve(result.location);
      } on FormatException {
        break;
      }

      final scheme = nextUri.scheme.toLowerCase();
      if ((scheme != 'http' && scheme != 'https') || nextUri.host.isEmpty) {
        break;
      }

      currentUri = nextUri;
    }
  } on Object {
    // Fail-open and let the player try opening the furthest resolved URI.
  } finally {
    if (ownsClient) {
      client.close();
    }
  }

  return currentUri.toString();
}
