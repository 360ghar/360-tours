import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/stitching/preview_stitcher.dart';

import 'support/pose_replay.dart';
import 'support/synthetic_capture.dart';

/// The preview stitch end to end on a small canvas (512×256, so CI stays
/// fast): JPEG previews on disk → isolate → panorama, thumbnail, report.
void main() {
  late Directory tmp;
  late SyntheticScene scene;
  late GuidedPlan plan;
  late CameraIntrinsics k;
  late List<SyntheticFrame> truth;
  late List<String> paths;

  const small = PreviewStitchOptions(width: 512, height: 256);

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('preview_stitch_test');
    scene = SyntheticScene.procedural(width: 512, seed: 3);
    plan = planFor(kMainLensK);
    k = kMainLensK.scaledTo(160, 120);
    truth = syntheticCapture(scene, plan, k);
    paths = [];
    final dir = Directory('${tmp.path}/preview')..createSync();
    for (final f in truth) {
      final path = '${dir.path}/${f.target.index}.jpg';
      final image = img.Image.fromBytes(
        width: k.width,
        height: k.height,
        bytes: f.rgb.buffer,
        numChannels: 3,
      );
      File(path).writeAsBytesSync(img.encodeJpg(image, quality: 92));
      paths.add(path);
    }
  });

  tearDownAll(() => tmp.delete(recursive: true));

  List<PreviewFrameInput> inputs({
    double yawOffsetDeg = 0,
    CameraIntrinsics? kOverride,
  }) => [
    for (var i = 0; i < truth.length; i++)
      PreviewFrameInput(
        targetIndex: truth[i].target.index,
        imagePath: paths[i],
        k: kOverride ?? k,
        orientation: rotateYaw(truth[i].truePose, yawOffsetDeg),
      ),
  ];

  /// Mean |Δ| per channel between the panorama and the scene, on the
  /// panorama grid.
  double diffToScene(String panoramaPath) {
    final pano = img.decodeJpg(File(panoramaPath).readAsBytesSync())!;
    var sum = 0.0;
    for (var y = 0; y < pano.height; y++) {
      for (var x = 0; x < pano.width; x++) {
        final p = pano.getPixel(x, y);
        final o = (y * scene.width + x) * 3;
        sum +=
            (p.r - scene.rgb[o]).abs() +
            (p.g - scene.rgb[o + 1]).abs() +
            (p.b - scene.rgb[o + 2]).abs();
      }
    }
    return sum / (pano.width * pano.height * 3);
  }

  test(
    'writes panorama.jpg and thumb.jpg and reports no weak target',
    () async {
      final out = '${tmp.path}/out_true';
      final r = await runPreviewStitch(inputs(), plan.targets, out, small);
      expect(r.panoramaPath, '$out/panorama.jpg');
      expect(r.thumbnailPath, '$out/thumb.jpg');
      final pano = img.decodeJpg(File(r.panoramaPath).readAsBytesSync())!;
      expect((pano.width, pano.height), (512, 256));
      final thumb = img.decodeJpg(File(r.thumbnailPath).readAsBytesSync())!;
      expect(thumb.width, 512); // never wider than the panorama
      expect(r.report.weakTargets, isEmpty);
      expect(r.report.coverageFraction, greaterThan(0.999));
      expect(r.report.frames, hasLength(truth.length));
      expect(r.decodedPixels, truth.length * 160 * 120);
      expect(r.exposureScore, inInclusiveRange(0, 100));
      expect(r.sharpnessScore, inInclusiveRange(0, 100));
      expect(r.elapsedMs, greaterThanOrEqualTo(r.timings.blendMs));
      // The panorama is the scene (same longitude and latitude layout). The
      // rest is JPEG, two resamples and the per-frame gains (measured 15.0;
      // a 17° turn gives 46.4).
      expect(diffToScene(r.panoramaPath), lessThan(20));
    },
  );

  test('the yaw origin puts target 0 at longitude 0', () async {
    // Raw yaw = app yaw + 17°, as after a real session start.
    final r = await runPreviewStitch(
      inputs(yawOffsetDeg: 17),
      plan.targets,
      '${tmp.path}/out_yaw',
      const PreviewStitchOptions(width: 512, height: 256, yawOriginDeg: 17),
    );
    expect(r.report.weakTargets, isEmpty);
    // Without the yaw origin the panorama is turned by 17°.
    final turned = await runPreviewStitch(
      inputs(yawOffsetDeg: 17),
      plan.targets,
      '${tmp.path}/out_turned',
      small,
    );
    expect(diffToScene(r.panoramaPath), lessThan(20));
    expect(diffToScene(turned.panoramaPath), greaterThan(35));
  });

  test('the K of the full frame is scaled to the preview size', () async {
    final r = await runPreviewStitch(
      inputs(kOverride: kMainLensK),
      plan.targets,
      '${tmp.path}/out_fullk',
      small,
    );
    expect(r.report.weakTargets, isEmpty);
    expect(diffToScene(r.panoramaPath), lessThan(20));
  });

  test('no frames or an unreadable preview throws StateError', () async {
    await expectLater(
      runPreviewStitch(const [], plan.targets, '${tmp.path}/x', small),
      throwsA(isA<StateError>()),
    );
    final bad = File('${tmp.path}/bad.jpg')..writeAsStringSync('not a jpeg');
    await expectLater(
      runPreviewStitch(
        [
          PreviewFrameInput(
            targetIndex: 0,
            imagePath: bad.path,
            k: k,
            orientation: truth.first.truePose,
          ),
        ],
        plan.targets,
        '${tmp.path}/y',
        small,
      ),
      throwsA(isA<StateError>()),
    );
  });
}
