import 'dart:io';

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
