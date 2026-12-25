import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/storage/capture_paths.dart';
import 'package:tours360/features/capture/data/capture_references.dart';

import 'support/seeded.dart';

/// The guards of capture folder deletes (ExecPlan `ws1-m1-1-capture-ux.md`,
/// Decision Log "folder deletes use an explicit root" and "kill window").
void main() {
  final root = Directory('/docs/captures');

  test(
    'a linked documents root cannot create a captures directory elsewhere',
    () {
      final docs = Directory.systemTemp.createTempSync('safe_capture');
      addTearDown(() => docs.deleteSync(recursive: true));
      final target = Directory('${docs.path}/target')..createSync();
      final link = Link('${docs.path}/alias')..createSync(target.path);
      expect(
        () => createCaptureDirectory(Directory('${link.path}/captures')),
        throwsA(isA<FileSystemException>()),
      );
      expect(target.listSync(), isEmpty);
    },
  );

  group('isDirectChildOf', () {
    test('accepts a direct child, also with a trailing slash', () {
      expect(isDirectChildOf('/docs/captures/1700', root), isTrue);
      expect(isDirectChildOf('/docs/captures/1700/', root), isTrue);
      expect(
        isDirectChildOf('/docs/captures/1700', Directory('/docs/captures/')),
        isTrue,
      );
    });

    test('refuses the root, a deeper folder and a folder elsewhere', () {
      expect(isDirectChildOf('/docs/captures', root), isFalse);
      expect(isDirectChildOf('/docs/captures/', root), isFalse);
      expect(isDirectChildOf('/docs/captures/1700/stitch', root), isFalse);
      expect(isDirectChildOf('/docs/other/1700', root), isFalse);
      expect(isDirectChildOf('/docs', root), isFalse);
      expect(isDirectChildOf('/docs/captures2/1700', root), isFalse);
    });

    test('refuses every . and .. segment', () {
      expect(isDirectChildOf('/docs/captures/..', root), isFalse);
      expect(isDirectChildOf('/docs/captures/.', root), isFalse);
      expect(isDirectChildOf('/docs/captures/../captures/1700', root), isFalse);
      expect(isDirectChildOf('/docs/captures/1700/..', root), isFalse);
      expect(
        isDirectChildOf(
          '/docs/captures/1700',
          Directory('/docs/x/../captures'),
        ),
        isFalse,
      );
    });
  });

  group('isUnder', () {
    final root = Directory('/docs/captures');

    test('a path at any depth under the root is under it', () {
      expect(isUnder('/docs/captures/1700/frame_0.jpg', root), isTrue);
      expect(isUnder('/docs/captures/1700', root), isTrue);
      expect(isUnder('/docs/captures/1700/', root), isTrue);
    });

    test('the root, a sibling and an outside path are not', () {
      expect(isUnder('/docs/captures', root), isFalse);
      expect(isUnder('/docs/captures/', root), isFalse);
      expect(isUnder('/docs/captures2/1700/frame_0.jpg', root), isFalse);
      expect(isUnder('/docs/important.txt', root), isFalse);
    });

    test('a dot segment is never under the root', () {
      expect(isUnder('/docs/captures/../outside/file', root), isFalse);
      expect(isUnder('/docs/captures/1700/../../x.jpg', root), isFalse);
      expect(isUnder('/docs/captures/./1700/frame_0.jpg', root), isFalse);
    });
  });

  group('isFolderOwned', () {
    test('a path equal to the folder or under it owns it', () {
      expect(isFolderOwned('/c/1', {'/c/1'}), isTrue);
      expect(isFolderOwned('/c/1/', {'/c/1'}), isTrue);
      expect(isFolderOwned('/c/1', {'/c/1/stitch/panorama.jpg'}), isTrue);
    });

    test('a sibling with the same prefix does not own it', () {
      expect(
        isFolderOwned('/c/1', {'/c/10/frames/0000.jpg', '/c/10'}),
        isFalse,
      );
      expect(isFolderOwned('/c/1', const <String>{}), isFalse);
    });
  });

  test('any path is inside the root only by its real segments', () {
    forSeeds(3000, (random) {
      final segments = [
        for (var i = random.nextInt(6); i >= 0; i--)
          random.pick([
            'docs', 'captures', 'captures2', '1700', '.', '..', '...', '',
          ]),
      ];
      final path = '/${segments.join('/')}';
      while (segments.isNotEmpty && segments.last.isEmpty) {
        segments.removeLast();
      }
      final dots = segments.any((s) => s == '.' || s == '..');
      final inside =
          !dots &&
          segments.length > 2 &&
          segments[0] == 'docs' &&
          segments[1] == 'captures';
      expect(isUnder(path, root), inside, reason: path);
      expect(
        isDirectChildOf(path, root),
        inside && segments.length == 3,
        reason: path,
      );
    });
  });
}
