import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

bool shouldRestrictDirectoryMode(Directory directory) {
  final resolved = p.normalize(directory.absolute.path);
  final home = p.normalize(Platform.environment['HOME'] ?? '/nonexistent');
  final protectedPaths = <String>{
    '/',
    '/tmp',
    home,
    p.normalize(p.join(home, '.config')),
  };
  return !protectedPaths.contains(resolved);
}

void applySecurePermissions(String path, String octalMode) {
  if (!Platform.isLinux && !Platform.isMacOS) {
    return;
  }
  try {
    Process.runSync('chmod', <String>[octalMode, path]);
  } on Object {
    // Best-effort on filesystems that disallow chmod.
  }
}

void writeAtomicPrivateFile(
  File target,
  String content, {
  required bool Function() isDirSecured,
  required void Function() markDirSecured,
  required String tmpPrefix,
}) {
  final parent = target.parent;
  parent.createSync(recursive: true);
  if (!isDirSecured()) {
    if (shouldRestrictDirectoryMode(parent)) {
      applySecurePermissions(parent.path, '700');
    }
    markDirSecured();
  }

  final rnd = Random.secure().nextInt(1 << 31).toRadixString(16);
  final tmpFile = File(p.join(parent.path, '$tmpPrefix$rnd.tmp'));
  try {
    tmpFile.createSync(exclusive: true);
    applySecurePermissions(tmpFile.path, '600');
    tmpFile.writeAsStringSync(content, flush: true);
    tmpFile.renameSync(target.path);
  } on Object {
    if (tmpFile.existsSync()) {
      try {
        tmpFile.deleteSync();
      } on Object {
        // Ignore cleanup errors.
      }
    }
    rethrow;
  }
}
