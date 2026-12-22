import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/intake/data/intake_files.dart';
import 'package:tours360/features/intake/data/intake_picker.dart';
import 'package:tours360/features/intake/domain/intake_rules.dart';
import 'package:tours360/features/intake/domain/pano_probe.dart';

import 'support/pano_samples.dart';

class _Oversized extends ListBase<int> {
  @override
  int get length => kMaxPanoramaBytes + 1;
  @override
  set length(int value) => throw UnsupportedError('No allocation');
  @override
  int operator [](int i) => throw UnsupportedError('No read');
  @override
  void operator []=(int i, int value) => throw UnsupportedError('No write');
}

PickedFile pick(String name, List<int> data, {int? size}) => PickedFile(
  name: name,
  sizeBytes: size,
  openRead: () =>
      Stream.fromIterable([data.take(20).toList(), data.skip(20).toList()]),
);

void main() {
  late Directory docs;
  late IntakeFiles files;
  setUp(() {
    docs = Directory.systemTemp.createTempSync('tours_intake');
    files = IntakeFiles(docs, ownerId: 'user-1');
  });
  tearDown(() {
    files.close();
    docs.deleteSync(recursive: true);
  });

  test(
    'stream, preserve original XMP bytes, remove one and close only this draft',
    () async {
      final bytes = [
        ...jpeg(
          3000,
          2000,
          packet: xmp(cropW: 3000, cropH: 2000),
          orientation: 6,
        ),
        ...Uint8List(kPanoProbeBytes + 123),
      ];
      final first = await files.add(pick('../../photo.JPEG', bytes));
      expect(first.verdict, IntakeVerdict.partial);
      expect(first.file!.path, '${docs.path}/intake/${files.assetId}/001.jpg');
      expect(first.file!.readAsBytesSync(), bytes);
      expect(first.probe.fileName, 'photo.JPEG');
      expect(first.probe.sizeBytes, bytes.length);
      final second = await files.add(pick('x.png', png(4000, 2000)));
      expect(second.file!.path, endsWith('002.png'));
      files.remove(first);
      expect(first.file!.existsSync(), isFalse);
      expect(second.file!.existsSync(), isTrue);
      final third = await files.add(pick('x.heif', [1, 2, 3]));
      expect(third.verdict, IntakeVerdict.unknown);
      expect(third.file!.path, endsWith('003.heif'));
      expect(third.file!.readAsBytesSync(), [1, 2, 3]);
      files.close();
      expect(second.file!.parent.existsSync(), isFalse);
    },
  );

  test(
    'rejects oversized and Insta files before opening; no rejected copies',
    () async {
      var opens = 0;
      for (final name in ['x.insp', 'x.INSV', 'huge.webp']) {
        final item = await files.add(
          PickedFile(
            name: name,
            sizeBytes: kMaxPanoramaBytes + 1,
            openRead: () {
              opens++;
              return const Stream.empty();
            },
          ),
        );
        expect(
          item.verdict,
          name == 'huge.webp'
              ? IntakeVerdict.rejectTooLarge
              : IntakeVerdict.rejectInsta360,
        );
        expect(item.file, isNull);
      }
      expect(opens, 0);
      final item = await files.add(pick('portrait.jpg', jpeg(500, 1000)));
      expect(item.verdict, IntakeVerdict.rejectNotPanorama);
      expect(item.file, isNull);
      expect(docs.listSync(recursive: true).whereType<File>(), isEmpty);
    },
  );

  test(
    'stop a rejected stream at the prefix instead of copying the rest',
    () async {
      var second = false;
      Stream<List<int>> source() async* {
        yield [...jpeg(500, 1000), ...Uint8List(kPanoProbeBytes)];
        second = true;
        yield [1, 2];
      }

      final item = await files.add(
        PickedFile(name: 'portrait.jpg', openRead: source),
      );
      expect(item.verdict, IntakeVerdict.rejectNotPanorama);
      expect(second, isFalse);
      expect(docs.listSync(recursive: true).whereType<File>(), isEmpty);
    },
  );

  test(
    'a short provider stream or I/O failure never promotes a partial file',
    () async {
      final header = jpeg(200, 100);
      await expectLater(
        files.add(pick('p.jpg', header, size: 9999)),
        throwsA(isA<FileSystemException>()),
      );
      Stream<List<int>> broken() async* {
        yield [...header, ...Uint8List(kPanoProbeBytes)];
        throw const FileSystemException('provider failed');
      }

      await expectLater(
        files.add(PickedFile(name: 'broken.jpg', openRead: broken)),
        throwsA(isA<FileSystemException>()),
      );
      expect(
        docs
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => !f.path.endsWith('.draft.json')),
        isEmpty,
      );
    },
  );

  test('an unknown-size stream is still bounded at 200 MiB', () async {
    final large = await files.add(
      PickedFile(
        name: 'unknown.jpg',
        openRead: () => Stream.value(_Oversized()),
      ),
    );
    expect(large.verdict, IntakeVerdict.rejectTooLarge);
    expect(large.file, isNull);
    var opened = 0;
    final bytes = Uint8List(1024 * 1024);
    Stream<List<int>> source() async* {
      for (var i = 0; i < 202; i++) {
        opened++;
        yield bytes;
      }
    }

    // A false small size is caught without waiting to consume a large file.
    await expectLater(
      files.add(PickedFile(name: 'x.jpg', sizeBytes: 1024, openRead: source)),
      throwsA(isA<FileSystemException>()),
    );
    expect(opened, 1);
  });

  test(
    'cancel while streaming removes the draft and prevents a late promotion',
    () async {
      final resume = Completer<void>();
      final copied = Completer<void>();
      Stream<List<int>> source() async* {
        yield [...jpeg(200, 100), ...Uint8List(kPanoProbeBytes)];
        copied.complete();
        await resume.future;
        yield [1];
      }

      final pending = files.add(PickedFile(name: 'x.jpg', openRead: source));
      await copied.future;
      files.close();
      resume.complete();
      await expectLater(pending, throwsStateError);
      expect(docs.listSync(recursive: true).whereType<File>(), isEmpty);
    },
  );

  test('another account cannot remove or sweep a live draft', () async {
    final other = IntakeFiles(docs, ownerId: 'user-2');
    addTearDown(other.close);
    final item = await files.add(pick('one.jpg', jpeg(400, 200)));
    await other.add(pick('two.jpg', jpeg(400, 200)));
    expect(() => other.remove(item), throwsStateError);
    expect(item.file!.existsSync(), isTrue);
    other.close();
    expect(item.file!.existsSync(), isTrue);
    final marker = File('${item.file!.parent.path}/.draft.json');
    expect(jsonDecode(marker.readAsStringSync())['owner_id'], 'user-1');
    expect(marker.readAsStringSync(), isNot(contains('one.jpg')));
  });

  test(
    'a symbolic link cannot redirect copies or cleanup outside intake',
    () async {
      final outside = Directory('${docs.path}/outside')..createSync();
      final keep = File('${outside.path}/keep.jpg')..writeAsStringSync('keep');
      Link('${docs.path}/intake').createSync(outside.path);
      await expectLater(
        files.add(pick('x.jpg', jpeg(200, 100))),
        throwsA(isA<FileSystemException>()),
      );
      files.close();
      expect(keep.readAsStringSync(), 'keep');
      expect(outside.listSync(), hasLength(1));
    },
  );
}
