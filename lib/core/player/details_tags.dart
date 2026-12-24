import '../api/models/filter_options.dart';

final RegExp _zeroWidthChars = RegExp(r'[\u200c\u200d\u200e\u200f\ufeff]');
final RegExp _whitespaceRun = RegExp(r'\s+');
final RegExp _tagSeparators = RegExp(r'[,،/|•]');

String normalizePersianForMatch(String input) {
  return input
      .replaceAll(_zeroWidthChars, '')
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('ة', 'ه')
      .replaceAll(_whitespaceRun, ' ')
      .trim()
      .toLowerCase();
}

List<String> splitTagValues(String raw) {
  final seen = <String>{};
  final result = <String>[];
  for (final piece in raw.split(_tagSeparators)) {
    final trimmed = piece.trim();
    if (trimmed.isEmpty) {
      continue;
    }
    final key = normalizePersianForMatch(trimmed);
    if (key.isEmpty || !seen.add(key)) {
      continue;
    }
    result.add(trimmed);
  }
  return result;
}

String? matchGenreId(String label, List<GenreOption> options) {
  final target = normalizePersianForMatch(label);
  if (target.isEmpty) {
    return null;
  }
  for (final option in options) {
    final id = option.id.trim();
    if (id.isEmpty) {
      continue;
    }
    if (normalizePersianForMatch(option.name) == target) {
      return id;
    }
  }
  return null;
}

String? matchCountryId(String label, List<CountryOption> options) {
  final target = normalizePersianForMatch(label);
  if (target.isEmpty) {
    return null;
  }
  for (final option in options) {
    final id = option.id.trim();
    if (id.isEmpty) {
      continue;
    }
    if (normalizePersianForMatch(option.name) == target) {
      return id;
    }
  }
  return null;
}

String buildImdbSearchUrl({required String title, String year = ''}) {
  final query = '${title.trim()} ${year.trim()}'.trim();
  return Uri.https(
    'www.imdb.com',
    '/find/',
    <String, String>{'q': query},
  ).toString();
}
