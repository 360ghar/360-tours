import 'dart:io';

/// A gallery draft or protected gallery folder is never a camera session.
/// Only its owner manifest can authorize uploading or removing originals.
final _intakeFolder = RegExp(r'(^|/)intake(?:-[a-fA-F0-9-]{36})?(/|$)');
bool isIntakePath(String path) =>
    _intakeFolder.hasMatch(path.replaceAll('\\', '/'));

/// The guard of every recursive folder delete under the captures root
/// (`<docs>/captures`; ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log
/// "folder deletes use an explicit root").
///
/// True only when [path], made absolute, is a direct child of [root]: its
/// parent is [root] and its name is not empty. A path with a `.` or `..`
/// segment is always false, because `<root>/..` would otherwise reach the
/// documents folder. [root] itself is false. The check does not resolve
/// symbolic links.
bool isDirectChildOf(String path, Directory root) {
  final p = _absolute(path);
  final r = _absolute(root.path);
  if (_hasDotSegment(p) || _hasDotSegment(r)) return false;
  final slash = p.lastIndexOf('/');
  if (slash <= 0 || slash == p.length - 1) return false;
  return p.substring(0, slash) == r;
}

/// True only when [path], made absolute, lies under [root] at any depth.
/// A path with a `.` or `..` segment is always false, because
/// `<root>/../outside/file` would otherwise pass a prefix check. [root]
/// itself is false. The check does not resolve symbolic links.
bool isUnder(String path, Directory root) {
  final p = _absolute(path);
  final r = _absolute(root.path);
  if (_hasDotSegment(p) || _hasDotSegment(r)) return false;
  return p.startsWith('$r/');
}

/// [path] made absolute, with `/` separators and no trailing `/`.
String _absolute(String path) {
  var p = File(path).absolute.path.replaceAll('\\', '/');
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

bool _hasDotSegment(String path) =>
    path.split('/').any((s) => s == '.' || s == '..');

/// A capture path can come from an older or damaged record. Never follow
/// links from the private captures root into another folder on the device.
bool isSafeCapturePath(String path, Directory root) {
  if (!isUnder(path, root) || path.contains('\\') || path.contains('//')) {
    return false;
  }
  try {
    final base = _absolute(root.path);
    var part = _absolute(path);
    while (part != base) {
      if (FileSystemEntity.typeSync(part, followLinks: false) ==
          FileSystemEntityType.link) {
        return false;
      }
      final parent = File(part).parent.path;
      if (parent == part) return false;
      part = parent;
    }
    return FileSystemEntity.typeSync(base, followLinks: false) !=
        FileSystemEntityType.link;
  } on FileSystemException {
    return false;
  }
}

/// Never reuse a directory left by another session, even in the same ms.
Directory createCaptureDirectory(Directory root) {
  // The app documents directory must already exist. Never create a
  // missing parent through a symlink before validating the capture root.
  if (!isSafeCapturePath(root.path, root.parent) || !root.parent.existsSync()) {
    throw const FileSystemException('Invalid capture root');
  }
  root.createSync();
  var timestamp = DateTime.now().millisecondsSinceEpoch;
  while (true) {
    final dir = Directory('${root.path}/$timestamp');
    if (FileSystemEntity.typeSync(dir.path, followLinks: false) ==
        FileSystemEntityType.notFound) {
      if (!isSafeCapturePath(dir.path, root)) {
        throw const FileSystemException('Invalid capture directory');
      }
      return dir..createSync();
    }
    timestamp++;
  }
}
