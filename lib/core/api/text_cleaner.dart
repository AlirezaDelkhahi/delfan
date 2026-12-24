final RegExp _redundantBlockBreakRegex = RegExp(
  r'<\s*(?:/\s*(?:p|div|li)|br)(?:\s[^>]*)?/?>[ \t]*(?=<\s*(?:p|div|li)(?:\s[^>]*)?>)',
  caseSensitive: false,
);
final RegExp _blockBreakRegex = RegExp(
  r'<\s*br(?:\s[^>]*)?/?>|<\s*/?\s*(?:p|div|li)(?:\s[^>]*)?>',
  caseSensitive: false,
);
final RegExp _htmlTagRegex = RegExp(
  r'<!--[\s\S]*?-->|</?[a-zA-Z][a-zA-Z0-9:-]*(?:\s[^>]*)?/?>',
);
final RegExp _numericDecimalEntityRegex = RegExp(r'&#(\d+);');
final RegExp _numericHexEntityRegex = RegExp(
  r'&#x([0-9a-fA-F]+);',
  caseSensitive: false,
);
final RegExp _excessNewlinesRegex = RegExp(r'\n{3,}');

String _decodeCodePoint(int? codePoint, String original) {
  if (codePoint == null ||
      codePoint <= 0 ||
      codePoint > 0x10FFFF ||
      (codePoint >= 0xD800 && codePoint <= 0xDFFF)) {
    return original;
  }
  return String.fromCharCode(codePoint);
}

/// Converts HTML line breaks/tags returned by Delfan's API into clean plain text
/// with decoded entities and normalized newlines.
///
/// Decodes `&amp;` last so double-encoded entities (e.g. `&amp;lt;br&amp;gt;`)
/// are never re-expanded into HTML tags.
String cleanHtmlText(String raw) {
  if (raw.isEmpty) {
    return '';
  }

  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  text = text.replaceAll(_redundantBlockBreakRegex, '');
  text = text.replaceAll(_blockBreakRegex, '\n');
  text = text.replaceAll(_htmlTagRegex, '');

  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&zwnj;', '\u200c')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  text = text.replaceAllMapped(
    _numericDecimalEntityRegex,
    (m) => _decodeCodePoint(int.tryParse(m.group(1)!), m.group(0)!),
  );
  text = text.replaceAllMapped(
    _numericHexEntityRegex,
    (m) => _decodeCodePoint(int.tryParse(m.group(1)!, radix: 16), m.group(0)!),
  );

  text = text.replaceAll('&amp;', '&');

  final lines = text.split('\n').map((line) => line.trim()).toList();
  text = lines.join('\n').replaceAll(_excessNewlinesRegex, '\n\n').trim();
  return text;
}
