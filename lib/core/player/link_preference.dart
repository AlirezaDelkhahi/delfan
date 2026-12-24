import '../api/models/media_details.dart';

String _normalizeDigits(String input) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final buf = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    final faIdx = persian.indexOf(ch);
    if (faIdx >= 0) {
      buf.write(faIdx);
      continue;
    }
    final arIdx = arabic.indexOf(ch);
    if (arIdx >= 0) {
      buf.write(arIdx);
      continue;
    }
    buf.write(ch);
  }
  return buf.toString();
}

final RegExp _dubRegex = RegExp(r'\bdub(?:bed)?\b', caseSensitive: false);
final RegExp _subRegex = RegExp(
  r'\b(?:soft|hard)?sub(?:bed)?\b',
  caseSensitive: false,
);

bool _matchesQuality(String normalizedLowerName, String quality) {
  switch (quality) {
    case '1080':
      return RegExp(r'(?<!\d)1080p?(?!\d)').hasMatch(normalizedLowerName);
    case '720':
      return RegExp(r'(?<!\d)720p?(?!\d)').hasMatch(normalizedLowerName);
    case '480':
      return RegExp(r'(?<!\d)480p?(?!\d)').hasMatch(normalizedLowerName);
    default:
      return false;
  }
}

bool _isDubbedLabel(String normalizedLowerName) {
  return normalizedLowerName.contains('دوبله') ||
      _dubRegex.hasMatch(normalizedLowerName);
}

bool _isSubbedLabel(String normalizedLowerName) {
  return normalizedLowerName.contains('زیرنویس') ||
      _subRegex.hasMatch(normalizedLowerName);
}

MediaLink? pickPreferredLink(
  List<MediaLink> links, {
  required String preferredQuality,
  required String preferredTrack,
}) {
  if (links.isEmpty) {
    return null;
  }
  final playable = links.where((l) => !l.isOnlineDisabled).toList();
  final candidates = playable.isNotEmpty ? playable : links;

  final quality = preferredQuality.trim().toLowerCase();
  final track = preferredTrack.trim().toLowerCase();
  if ((quality.isEmpty || quality == 'auto') &&
      (track.isEmpty || track == 'auto')) {
    return candidates.first;
  }

  var best = candidates.first;
  var bestScore = -1000;
  for (final link in candidates) {
    final name = _normalizeDigits(link.name).toLowerCase();
    var score = 0;

    if (quality != 'auto' && _matchesQuality(name, quality)) {
      score += 10;
    }

    final isDub = _isDubbedLabel(name);
    final isSub = _isSubbedLabel(name);
    if (track == 'dub') {
      if (isDub) {
        score += 6;
      } else if (isSub) {
        score -= 2;
      }
    } else if (track == 'sub') {
      if (isSub) {
        score += 6;
      } else if (isDub) {
        score -= 2;
      }
    }

    if (score > bestScore) {
      bestScore = score;
      best = link;
    }
  }
  return best;
}
