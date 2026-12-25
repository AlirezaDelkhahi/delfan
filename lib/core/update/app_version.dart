const String appVersionName = String.fromEnvironment(
  'DELFAN_APP_VERSION',
  defaultValue: '1.0.10',
);

const String githubRepoSlug = 'AlirezaDelkhahi/delfan';

/// Compares two semantic version strings (e.g. "v1.0.5" vs "1.0.4+2").
/// Returns > 0 if [a] > [b], < 0 if [a] < [b], and 0 if equal.
int compareSemVer(String a, String b) {
  final pa = _parseSemVer(a);
  final pb = _parseSemVer(b);

  final maxLen =
      pa.core.length > pb.core.length ? pa.core.length : pb.core.length;
  for (var i = 0; i < maxLen; i++) {
    final va = i < pa.core.length ? pa.core[i] : 0;
    final vb = i < pb.core.length ? pb.core[i] : 0;
    if (va != vb) {
      return va.compareTo(vb);
    }
  }

  // Same core version: stable release > pre-release.
  if (pa.preRelease.isEmpty && pb.preRelease.isEmpty) return 0;
  if (pa.preRelease.isEmpty) return 1;
  if (pb.preRelease.isEmpty) return -1;

  final maxPre = pa.preRelease.length > pb.preRelease.length
      ? pa.preRelease.length
      : pb.preRelease.length;
  for (var i = 0; i < maxPre; i++) {
    if (i >= pa.preRelease.length) return -1;
    if (i >= pb.preRelease.length) return 1;
    final sa = pa.preRelease[i];
    final sb = pb.preRelease[i];
    final na = int.tryParse(sa);
    final nb = int.tryParse(sb);
    if (na != null && nb != null) {
      if (na != nb) return na.compareTo(nb);
    } else if (na != null) {
      return -1;
    } else if (nb != null) {
      return 1;
    } else {
      final cmp = sa.compareTo(sb);
      if (cmp != 0) return cmp;
    }
  }
  return 0;
}

({List<int> core, List<String> preRelease}) _parseSemVer(String raw) {
  var cleaned = raw.trim();
  if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
    cleaned = cleaned.substring(1);
  }
  final plusIdx = cleaned.indexOf('+');
  if (plusIdx >= 0) {
    cleaned = cleaned.substring(0, plusIdx);
  }
  final dashIdx = cleaned.indexOf('-');
  final corePart = dashIdx >= 0 ? cleaned.substring(0, dashIdx) : cleaned;
  final prePart = dashIdx >= 0 ? cleaned.substring(dashIdx + 1) : '';

  final core = corePart
      .split('.')
      .map((s) => int.tryParse(s.trim()) ?? 0)
      .toList();
  final pre = prePart.isEmpty
      ? const <String>[]
      : prePart.split('.').where((s) => s.isNotEmpty).toList();
  return (core: core, preRelease: pre);
}
