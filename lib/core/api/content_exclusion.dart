import 'models/filter_options.dart';
import 'models/media_details.dart';

/// Delfan country IDs excluded from browse feeds when content exclusion is on:
/// `10` = South Korea, `9` = Japan, `6` = China, `13` = India.
const Set<String> defaultExcludedCountryIds = <String>{'10', '9', '6', '13'};

/// Delfan genre IDs excluded from browse feeds when content exclusion is on:
/// `883` = Anime, `38` = Indian.
const Set<String> defaultExcludedGenreIds = <String>{'883', '38'};

const Set<String> _excludedCountryTokens = <String>{
  'کره جنوبی',
  'کره شمالی',
  'کره',
  'ژاپن',
  'چین',
  'هند',
  'هندوستان',
  'south korea',
  'north korea',
  'korea',
  'japan',
  'china',
  'india',
};

const Set<String> _excludedGenreTokens = <String>{
  'انیمه',
  'هندی',
  'anime',
  'indian',
  'bollywood',
};

const Set<String> _excludedGenreSubstrings = <String>{
  'انیمه',
  'هندی',
  'anime',
  'indian',
  'bollywood',
};

final RegExp _tokenSplitPattern = RegExp(r'[-–—•،,;|/؛]+');
final RegExp _whitespacePattern = RegExp(r'\s+');
final RegExp _leadingBulletPattern = RegExp(r'^[•*\-–—]+\s*');
final RegExp _metadataLinePattern = RegExp(
  r'^\s*(کشور سازنده|کشورها|کشور|محصول|ژانرها|ژانر|countries|country|genres|genre)\s*[:：]\s*(.+)$',
  caseSensitive: false,
);
final RegExp _countryLabelPattern = RegExp(
  r'^\s*(کشور سازنده|کشورها|کشور|محصول|countries|country)\s*$',
  caseSensitive: false,
);

String _normalizeText(String input) {
  return input
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('\u200c', ' ')
      .replaceAll('\u200d', '')
      .replaceAll('\u200e', '')
      .replaceAll('\u200f', '')
      .replaceAll('\ufeff', '')
      .replaceAll(_whitespacePattern, ' ')
      .trim()
      .toLowerCase();
}

String _normalizeLineForMetadataMatch(String rawLine) {
  final cleaned = rawLine
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('\u200c', ' ')
      .replaceAll('\u200d', '')
      .replaceAll('\u200e', '')
      .replaceAll('\u200f', '')
      .replaceAll('\ufeff', '')
      .replaceAll(_whitespacePattern, ' ')
      .trim();
  return cleaned.replaceFirst(_leadingBulletPattern, '').trim();
}

bool _matchesTokenList(String rawValue, Set<String> exactTokens) {
  if (rawValue.trim().isEmpty) return false;
  final parts = rawValue.split(_tokenSplitPattern);
  for (final part in parts) {
    final normalized = _normalizeText(part);
    if (normalized.isEmpty) continue;
    if (exactTokens.contains(normalized)) {
      return true;
    }
  }
  return false;
}

bool isExcludedGenreOption(
  GenreOption genre, {
  Set<String> excludedGenreIds = defaultExcludedGenreIds,
}) {
  if (excludedGenreIds.contains(genre.id.trim())) {
    return true;
  }
  final normalized = _normalizeText(genre.name);
  if (normalized.isEmpty) return false;
  for (final needle in _excludedGenreSubstrings) {
    if (normalized.contains(needle)) {
      return true;
    }
  }
  return false;
}

bool isExcludedDetails(VideoDetails details) {
  if (_matchesTokenList(details.country, _excludedCountryTokens)) {
    return true;
  }
  if (_matchesTokenList(details.genre, _excludedGenreTokens)) {
    return true;
  }

  // Inspect ONLY structured metadata lines inside description (e.g.
  // "محصول : کره جنوبی", "کشور: ژاپن", "ژانر: انیمه") so prose notices like
  // "با هاردساب کره ای" before "محصول : آمریکا" are never falsely excluded.
  final lines = details.description.split(RegExp(r'\r?\n'));
  for (final rawLine in lines) {
    final cleanedLine = _normalizeLineForMetadataMatch(rawLine);
    if (cleanedLine.isEmpty) continue;
    final match = _metadataLinePattern.firstMatch(cleanedLine);
    if (match == null) continue;
    final label = match.group(1) ?? '';
    final value = match.group(2) ?? '';
    if (_countryLabelPattern.hasMatch(label)) {
      if (_matchesTokenList(value, _excludedCountryTokens)) {
        return true;
      }
    } else {
      if (_matchesTokenList(value, _excludedGenreTokens)) {
        return true;
      }
    }
  }
  return false;
}
