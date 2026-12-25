import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/capture_mode.dart';
import 'package:tours360/features/capture/domain/guided_session.dart';

import 'support/pose_replay.dart';
import 'support/seeded.dart';

GuidedSessionRecord _record() => GuidedSessionRecord(
  sessionId: 's-1',
  sessionDir: '/docs/captures/1765880000000',
  mode: CaptureMode.quick,
  createdAt: DateTime.utc(2026, 12, 17, 9, 30, 15),
  plan: planFor(kUltraWideK),
  frameByTarget: {0: 0, 1: 2, 5: 7},
  lowQualityTargets: {5, 1},
  skippedTargets: {3},
  nextFrameIndex: 8,
  yawOriginRawDeg: 17.25,
  pivotAnchor: [0.01, 1.4, -0.02],
  intoAssetId: 'asset-9',
  propertyId: 42,
  ownerId: 'owner-1',
);

/// Through JSON text, as the store keeps it.
Map<String, dynamic> _json(GuidedSessionRecord r) =>
    jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>;

void main() {
  test('round trip through JSON text keeps every field', () {
    final r = GuidedSessionRecord.fromJson(_json(_record()))!;
    expect(r.version, 1);
    expect(r.sessionId, 's-1');
    expect(r.sessionDir, '/docs/captures/1765880000000');
    expect(r.mode, CaptureMode.quick);
    expect(r.createdAt, DateTime.utc(2026, 12, 17, 9, 30, 15));
    expect(r.plan.length, planFor(kUltraWideK).length);
    expect(r.plan.profile.hFovDeg, planFor(kUltraWideK).profile.hFovDeg);
    expect(r.frameByTarget, {0: 0, 1: 2, 5: 7});
    expect(r.lowQualityTargets, {1, 5});
    expect(r.skippedTargets, {3});
    expect(r.nextFrameIndex, 8);
    expect(r.yawOriginRawDeg, 17.25);
    expect(r.pivotAnchor, [0.01, 1.4, -0.02]);
    expect(r.intoAssetId, 'asset-9');
    expect(r.propertyId, 42);
    expect(r.ownerId, 'owner-1');
    expect(r.copyWith(nextFrameIndex: 9).ownerId, 'owner-1');
  });

  test('a fresh record round-trips with empty progress and nulls', () {
    final fresh = GuidedSessionRecord(
      sessionId: 's-2',
      sessionDir: '/d',
      mode: CaptureMode.precise,
      createdAt: DateTime.utc(2026),
      plan: planFor(kMainLensK),
    );
    final json = _json(fresh);
    expect(json.containsKey('id'), isFalse);
    final r = GuidedSessionRecord.fromJson(json)!;
    expect(r.mode, CaptureMode.precise);
    expect(r.frameByTarget, isEmpty);
    expect(r.yawOriginRawDeg, isNull);
    expect(r.pivotAnchor, isNull);
    expect(r.propertyId, isNull);
    expect(r.ownerId, isNull);
  });

  group('fromJson returns null, never a default mode', () {
    final good = _json(_record());

    test('missing mode', () {
      expect(GuidedSessionRecord.fromJson({...good}..remove('mode')), isNull);
    });

    test('unknown mode', () {
      expect(GuidedSessionRecord.fromJson({...good, 'mode': 'turbo'}), isNull);
      expect(
        GuidedSessionRecord.fromJson({...good, 'mode': 'arkit_main'}),
        isNull,
      );
    });

    test('version 2 or no version', () {
      expect(GuidedSessionRecord.fromJson({...good, 'version': 2}), isNull);
      expect(
        GuidedSessionRecord.fromJson({...good}..remove('version')),
        isNull,
      );
    });

    test('missing sessionDir or plan', () {
      expect(
        GuidedSessionRecord.fromJson({...good}..remove('sessionDir')),
        isNull,
      );
      expect(GuidedSessionRecord.fromJson({...good, 'sessionDir': ''}), isNull);
      // Review F53: a relative folder is not trusted.
      for (final dir in ['captures/1', './captures/1', '../x']) {
        expect(
          GuidedSessionRecord.fromJson({...good, 'sessionDir': dir}),
          isNull,
          reason: dir,
        );
      }
      expect(GuidedSessionRecord.fromJson({...good}..remove('plan')), isNull);
    });

    test('a broken plan or a field of the wrong type', () {
      expect(
        GuidedSessionRecord.fromJson({
          ...good,
          'plan': {'profile': <String, Object>{}, 'targets': <Object>[]},
        }),
        isNull,
      );
      expect(
        GuidedSessionRecord.fromJson({
          ...good,
          'frameByTarget': {'x': 1},
        }),
        isNull,
      );
      expect(
        GuidedSessionRecord.fromJson({...good, 'nextFrameIndex': '8'}),
        isNull,
      );
      expect(
        GuidedSessionRecord.fromJson({
          ...good,
          'pivotAnchor': [1, 2],
        }),
        isNull,
      );
      expect(
        GuidedSessionRecord.fromJson({...good, 'createdAt': 'yesterday'}),
        isNull,
      );
      expect(GuidedSessionRecord.fromJson({...good, 'ownerId': 7}), isNull);
    });
  });

  test('copyWith updates progress and keeps the identity fields', () {
    final r = _record().copyWith(
      frameByTarget: {0: 0},
      nextFrameIndex: 1,
      pivotAnchor: [1, 2, 3],
    );
    expect(r.mode, CaptureMode.quick);
    expect(r.sessionDir, '/docs/captures/1765880000000');
    expect(r.frameByTarget, {0: 0});
    expect(r.nextFrameIndex, 1);
    expect(r.pivotAnchor, [1, 2, 3]);
    expect(r.propertyId, 42);
  });

  test('any progress survives the store, and damaged JSON never throws', () {
    forSeeds(600, (random) {
      final base = _record();
      Set<int> some() => {
        for (var i = 0; i < base.plan.length; i++)
          if (random.nextInt(3) == 0) i,
      };
      final record = base.copyWith(
        frameByTarget: {for (final t in some()) t: random.nextInt(100)},
        lowQualityTargets: some(),
        skippedTargets: some(),
        nextFrameIndex: random.nextInt(100),
        yawOriginRawDeg: random.between(-180, 180),
        pivotAnchor: [for (var i = 0; i < 3; i++) random.between(-2, 2)],
      );
      final json = _json(record);
      final restored = GuidedSessionRecord.fromJson(json)!;
      expect(restored.frameByTarget, record.frameByTarget);
      expect(restored.lowQualityTargets, record.lowQualityTargets);
      expect(restored.skippedTargets, record.skippedTargets);
      expect(restored.nextFrameIndex, record.nextFrameIndex);
      expect(restored.yawOriginRawDeg, record.yawOriginRawDeg);
      expect(restored.pivotAnchor, record.pivotAnchor);

      Object node = json;
      while (true) {
        final keys = node is Map ? node.keys.toList() : null;
        final key = keys != null
            ? random.pick(keys)
            : random.nextInt((node as List).length);
        final child = node is Map ? node[key] : (node as List)[key as int];
        final leaf =
            (child is! Map || child.isEmpty) &&
            (child is! List || child.isEmpty);
        if (leaf || random.nextInt(3) == 0) {
          final junk = random.pick<Object?>([
            null, -1, 0, 1.5, 1e308, '', 'x', true, <Object?>[], <String, Object?>{},
            <Object?>[null], <String, Object?>{'0': 'x'},
          ]);
          node is Map ? node[key] = junk : (node as List)[key as int] = junk;
          break;
        }
        node = child as Object;
      }
      GuidedSessionRecord.fromJson(json);
    });
  });
}
