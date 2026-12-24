import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/core/upload/capture_upload_plan.dart';
import 'package:tours360/features/assets/data/local_asset_repository.dart';
import 'package:tours360/features/capture/data/capture_upload_loader.dart';

import 'fakes.dart';
import 'support/cloud_folder.dart';

void main() {
  late CloudFolder f;
  setUp(() {
    final root = Directory.systemTemp.createTempSync('private-captures');
    addTearDown(() => root.deleteSync(recursive: true));
    f = CloudFolder(root)..prepare();
  });

  Future<CaptureUploadPlan> load({
    bool newTour = true,
    String? path,
    String owner = 'owner',
    String? id,
    String? parent,
    int? expectedTargetCount,
  }) => captureUploadLoader(f.root)(
    path ?? f.dir.path,
    title: 'Bedroom',
    newTour: newTour,
    sessionId: id ?? f.id,
    ownerId: owner,
    parentId: parent,
    expectedTargetCount: expectedTargetCount,
  );

  test('app yaw rotates both the pose and the position, preserving sensor K and timing', () async {
    final plan = await load();
    expect(plan.frames, hasLength(2));
    final create = plan.create(tourId: null, propertyId: 8).toJson();
    expect(create['property_id'], 8);
    expect(create['capture_meta'], {
      'capture_mode': 'arkit_main',
      'lens': 'wide',
      'pose_source': 'arkit',
    });
    expect(create['location']['heading_deg'], 42);
    final start = plan.frames.first;
    final meta = start.metadata.toJson();
    expect(meta, isNot(contains('capture_mode')));
    expect(meta['pose']['orientation_quat']['w'], closeTo(0.70710678, 1e-6));
    expect(meta['pose']['orientation_quat']['y'], closeTo(0.70710678, 1e-6));
    expect(meta['pose']['position_m']['x'], closeTo(0, 1e-6));
    expect(meta['pose']['position_m']['z'], closeTo(-1, 1e-6));
    expect(meta['camera']['resolution'], [4032, 3024]);
    expect(meta['camera']['intrinsics']['cx'], 2016.25);
    expect(meta['timestamp_s'], 0.0);
    expect(meta['white_balance']['gains_rgb'], [1.85, 1.0, 1.62]);
    expect(meta['exposure']['iso'], 320);
    expect(meta['compass_heading_deg'], 42);
    expect(
      plan.frames.last.metadata.toJson(),
      isNot(contains('compass_heading_deg')),
    );
    expect(plan.frames.last.metadata.position, isNull);
    expect((await load(newTour: false)).location, isNull);
    f.prepare(parent: 'parent');
    final room = await load(newTour: false, parent: 'parent');
    expect(room.location, isNull);
    expect(room.frames.first.metadata.heading, 42);
    expect(room.shareByLink, isFalse);
  });

  test('older logs require a matching independent plan size', () async {
    f.meta.remove('target_count');
    f.write('cloud_meta', f.meta);
    await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
    await expectLater(
      load(expectedTargetCount: 3),
      throwsA(isA<CaptureUploadUnreadable>()),
    );
    expect((await load(expectedTargetCount: 2)).frames, hasLength(2));
    f.prepare(parent: 'parent');
    await expectLater(
      load(newTour: false, parent: 'parent', expectedTargetCount: 2),
      throwsA(isA<CaptureUploadUnreadable>()),
    );
  });

  test('the exact target set is required before uploading', () async {
    for (final invalid in [null, 2, -1, 0]) {
      f.log['frames'][1]['target'] = invalid == null
          ? null
          : {'index': invalid, 'yaw_deg': 90, 'pitch_deg': 0};
      f.write('session', f.log);
      await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
    }
  });

  test('unavailable map fix is optional', () async {
    f.file('map_anchor.json').deleteSync();
    final plan = await load();
    expect(plan.location, isNull);
    expect(plan.frames.first.metadata.heading, isNull);
  });

  test('missing, foreign or changed consent cannot send any data', () async {
    for (final op in [
      () => load(owner: 'stranger'),
      () => load(id: 'other'),
      () => load(parent: 'parent'),
    ]) {
      await expectLater(op(), throwsA(isA<CaptureUploadUnreadable>()));
    }
    f.file('cloud_owner.json').deleteSync();
    await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
  });

  for (final key in ['session', 'cloud_meta', 'map_anchor']) {
    test('invalid $key fails closed', () async {
      f.write(key, {'schema': 'unknown'});
      await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
    });
  }

  test(
    'an inconsistent mode, missing frame, traversal or link cannot leak bytes',
    () async {
      f.write('cloud_meta', {...f.meta, 'lens': 'ultra_wide'});
      await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
      f.write('cloud_meta', f.meta);
      f.log['frames'][0]['file'] = '../frames/0000.jpg';
      f.write('session', f.log);
      await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
      f.log['frames'][0]['file'] = 'frames/0000.jpg';
      f.write('session', f.log);
      final file = f.file('frames/0000.jpg')..deleteSync();
      await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
      Link(file.path).createSync(f.file('frames/0001.jpg').path);
      await expectLater(load(), throwsA(isA<CaptureUploadUnreadable>()));
    },
  );

  test(
    'R8 both locked merges propagate read errors and preserve their rows',
    () async {
      final store = InMemoryStore();
      final repo = LocalAssetRepository(store);
      final asset = ScanAsset(
        id: 'a',
        ownerId: 'owner',
        name: 'Original',
        createdAt: DateTime.utc(2026),
      );
      const room = Room(id: 'r', assetId: 'a', name: 'Kitchen');
      await repo.saveAsset(asset);
      await repo.saveRoom(room);
      for (final c in ['assets', 'rooms']) {
        store.readErrors[c] = const FileSystemException('unreadable');
      }
      await expectLater(
        repo.saveAssetMerged(asset, (a) => a.copyWith(name: 'Lost')),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        repo.saveRoomMerged(room, (r) => r.copyWith(name: 'Lost')),
        throwsA(isA<FileSystemException>()),
      );
      store.readErrors.clear();
      expect((await repo.getAsset('a'))!.name, 'Original');
      expect((await repo.getRooms('a')).single.name, 'Kitchen');
    },
  );
}
