import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/pose_conversion.dart';
import 'package:tours360/features/capture/domain/pose_math.dart';
import 'package:tours360/features/capture/domain/stitching/overlap_residual.dart';
import 'package:tours360/features/capture/domain/stitching/preview_stitcher.dart';

import 'support/pose_replay.dart';
import 'support/synthetic_capture.dart';

/// Preview stitch timing and residual calibration at the real preview
/// sizes (ExecPlan `ws1-m1-1-capture-ux.md`, S1 "Timing" and the Metal
/// rule). Runs only with `--dart-define=PERF=true`:
///
///     flutter test --dart-define=PERF=true test/preview_stitch_perf_test.dart
///
/// Timings come from the test VM (JIT), not from a phone (AOT). Frames are
/// rendered from the synthetic scene with the real K at
/// [previewLongSideFor] sizes, written as JPEG (quality 85, like the
/// plugin), then stitched at 4096×2048 in an isolate.
const _runPerf = bool.fromEnvironment('PERF');

// ignore: avoid_print
void _log(String s) => print('PERF: $s');

String _f(double v) => v.toStringAsFixed(2);

double _maxResidual(ResidualReport r, {Set<int> only = const {}}) => [
  for (final f in r.frames)
    if (only.isEmpty || only.contains(f.targetIndex)) f.meanAbsDiff,
].fold(0.0, math.max);

/// The calibration cases of `overlap_residual_test` at preview size and
/// [residualWidth].
void _calibrate(
  String mode,
  GuidedPlan plan,
  List<SyntheticFrame> truth, {
  int residualWidth = 512,
}) {
  mode = '$mode rw=$residualWidth';
  ResidualReport check(List<SyntheticFrame> frames) => checkOverlaps(
    frames: [for (final f in frames) f.toResidualFrame()],
    targets: plan.targets,
    residualWidth: residualWidth,
    threshold: double.infinity,
  );
  SyntheticFrame relog(SyntheticFrame f, Quat Function(Quat) err) =>
      SyntheticFrame(
        target: f.target,
        truePose: f.truePose,
        loggedPose: err(f.truePose),
        k: f.k,
        rgb: f.rgb,
      );

  _log('$mode calibration: true max ${_f(_maxResidual(check(truth)))}');
  var jitterMax = 0.0;
  for (var seed = 1; seed <= 8; seed++) {
    final rng = math.Random(seed);
    final m = _maxResidual(
      check([
        for (final f in truth)
          relog(f, (q) => randomAxisError(q, 1 + rng.nextDouble(), rng)),
      ]),
    );
    jitterMax = math.max(jitterMax, m);
    _log('$mode calibration: jitter 1–2° seed $seed max ${_f(m)}');
  }
  _log('$mode calibration: jitter max over seeds 1–8 ${_f(jitterMax)}');
  final pole = plan.targets.lastWhere((t) => t.pitchDeg > 30).index;
  for (final (index, offsets) in [
    (0, [4.0, 5.0, 6.0]),
    (3, [4.0, 5.0, 6.0]),
    (pole, [4.0]),
    (plan.nadir.index, [4.0]),
  ]) {
    for (final deg in offsets) {
      final rng = math.Random(99 + index);
      final r = check([
        for (final f in truth)
          f.target.index == index ? relog(f, (q) => aimError(q, deg, rng)) : f,
      ]);
      _log(
        '$mode calibration: frame $index off ${deg.round()}° → '
        '${_f(_maxResidual(r, only: {index}))}',
      );
    }
  }
}

void main() {
  test(
    'preview stitch at 4096×2048: Precise and Quick timing, calibration',
    () async {
      if (!_runPerf) {
        markTestSkipped('run with --dart-define=PERF=true');
        return;
      }
      final tmp = await Directory.systemTemp.createTemp('preview_perf');
      try {
        final scene = SyntheticScene.procedural(width: 2048, seed: 7);
        final totals = <String, int>{};
        for (final (mode, kFull) in [
          ('Precise', kMainLensK),
          ('Quick', kUltraWideK),
        ]) {
          final side = previewLongSideFor(kFull);
          final k = kFull.scaledTo(
            side,
            (side * kFull.height / kFull.width).round(),
          );
          final plan = planFor(kFull);
          final truth = syntheticCapture(scene, plan, k);
          final dir = Directory('${tmp.path}/$mode/preview')
            ..createSync(recursive: true);
          final inputs = <PreviewFrameInput>[];
          for (final f in truth) {
            final path = '${dir.path}/${f.target.index}.jpg';
            final image = img.Image.fromBytes(
              width: k.width,
              height: k.height,
              bytes: f.rgb.buffer,
              numChannels: 3,
            );
            File(path).writeAsBytesSync(img.encodeJpg(image, quality: 85));
            inputs.add(
              PreviewFrameInput(
                targetIndex: f.target.index,
                imagePath: path,
                // The K of the full frame: the stitch scales it.
                k: kFull,
                orientation: f.truePose,
              ),
            );
          }
          final r = await runPreviewStitch(
            inputs,
            plan.targets,
            '${tmp.path}/$mode/stitch',
          );
          totals[mode] = r.elapsedMs;
          _log(
            '$mode: frames ${inputs.length}, preview ${k.width}×${k.height}, '
            'decoded ${r.decodedPixels} px, decode ${r.timings.decodeMs} ms, '
            'blend ${r.timings.blendMs} ms, encode ${r.timings.encodeMs} ms, '
            'residual ${r.timings.residualMs} ms, total ${r.elapsedMs} ms, '
            'coverage ${_f(r.report.coverageFraction * 100)} %, '
            'weak ${r.report.weakReasons}',
          );
          expect(r.report.coverageFraction, greaterThan(0.99));
          _calibrate(mode, plan, truth);
          // The box filter is coarser at 512 than at 1024 for these sizes.
          _calibrate(mode, plan, truth, residualWidth: 1024);
        }

        // One full-resolution frame decode, to support the preview
        // decision (Dart never decodes a 12 MP frame).
        final small = scene.render(
          kMainLensK.scaledTo(1008, 756),
          portraitHoldQuat(0, 0),
        );
        final big = img.copyResize(
          img.Image.fromBytes(
            width: 1008,
            height: 756,
            bytes: small.buffer,
            numChannels: 3,
          ),
          width: 4032,
          height: 3024,
        );
        // Sensor-like noise (±12 levels), so the JPEG has the entropy of a
        // photo, not of a smooth upscale.
        final px = big.getBytes();
        var seed = 12345;
        for (var i = 0; i < px.length; i++) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          px[i] = (px[i] + (seed >> 16) % 25 - 12).clamp(0, 255);
        }
        final bytes = img.encodeJpg(
          img.Image.fromBytes(
            width: 4032,
            height: 3024,
            bytes: px.buffer,
            numChannels: 3,
          ),
          quality: 90,
        );
        final watch = Stopwatch()..start();
        final decoded = img.decodeJpg(bytes);
        watch.stop();
        expect(decoded?.width, 4032);
        _log(
          'one 4032×3024 JPEG decode (${(bytes.length / 1e6).toStringAsFixed(1)} MB): '
          '${watch.elapsedMilliseconds} ms',
        );

        final slower = totals.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
        );
        _log(
          'slower mode: ${slower.key} ${slower.value} ms; Metal rule '
          '(> 30000 ms): ${slower.value > 30000 ? 'TRIPPED' : 'not tripped'}',
        );
      } finally {
        await tmp.delete(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
