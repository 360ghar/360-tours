import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/features/capture/domain/camera_intrinsics.dart';
import 'package:tours360/features/capture/domain/capture_log.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/stitching/preview_stitcher.dart';

/// Preview stitch of a backend synthetic capture (real room imagery).
///
/// Runs only with both defines (a local measurement, not a gate):
///
///     flutter test --dart-define=PERF=true \
///       --dart-define=CAPTURE_FIXTURE_DIR=<folder with session.json> \
///       test/preview_stitch_seed_eval_test.dart
///
/// The folder comes from `360ghar-backend/scripts/make_synthetic_capture.py`
/// (ExecPlan `ws1-m1-1-capture-ux.md`, Concrete Steps). Each frame file is
/// used as the preview, with the K of the log. Targets come from the log's
/// `target` fields. Optional `--dart-define=STITCH_OUT=<folder>` keeps the
/// panorama; otherwise it goes to a temporary folder that is deleted.
const _runPerf = bool.fromEnvironment('PERF');
const _fixtureDir = String.fromEnvironment('CAPTURE_FIXTURE_DIR');
const _stitchOut = String.fromEnvironment('STITCH_OUT');

void main() {
  test('seed evaluation: coverage, residuals and weak targets', () async {
    if (!_runPerf || _fixtureDir.isEmpty) {
      markTestSkipped(
        'run with --dart-define=PERF=true '
        '--dart-define=CAPTURE_FIXTURE_DIR=<dir>',
      );
      return;
    }
    final log = decodeCaptureLog(
      File('$_fixtureDir/session.json').readAsStringSync(),
    );
    final targets = <GuidedTarget>[];
    final frames = <PreviewFrameInput>[];
    for (final f in log.frames) {
      final t = f.target;
      if (t == null) continue;
      targets.add(
        GuidedTarget(
          index: t.index,
          yawDeg: t.yawDeg,
          pitchDeg: t.pitchDeg,
          isNadir: t.pitchDeg <= kNadirPitchDeg + 0.5,
        ),
      );
      frames.add(
        PreviewFrameInput(
          targetIndex: t.index,
          imagePath: '$_fixtureDir/${f.file}',
          k: CameraIntrinsics.ofLogFrame(f),
          orientation: f.pose.orientation,
        ),
      );
    }
    final tmp = await Directory.systemTemp.createTemp('seed_eval');
    final out = _stitchOut.isEmpty ? tmp.path : _stitchOut;
    try {
      final r = await runPreviewStitch(frames, targets, out);
      final residuals = [for (final f in r.report.frames) f.meanAbsDiff];
      final maxR = residuals.reduce((a, b) => a > b ? a : b);
      final meanR = residuals.reduce((a, b) => a + b) / residuals.length;
      // ignore: avoid_print
      print(
        'SEED_EVAL: dir=$_fixtureDir frames=${frames.length} '
        'coverage=${(r.report.coverageFraction * 100).toStringAsFixed(2)}% '
        'residual max=${maxR.toStringAsFixed(2)} '
        'mean=${meanR.toStringAsFixed(2)} '
        'weak=${r.report.weakReasons} '
        'time=${r.elapsedMs}ms (decode ${r.timings.decodeMs}, '
        'blend ${r.timings.blendMs}, encode ${r.timings.encodeMs}, '
        'residual ${r.timings.residualMs})',
      );
      for (final f in r.report.frames) {
        // ignore: avoid_print
        print(
          'SEED_EVAL: frame target=${f.targetIndex} '
          'residual=${f.meanAbsDiff.toStringAsFixed(2)} '
          'pairs=${f.pairCount} overlapPx=${f.overlapPx} weak=${f.weak}',
        );
      }
      expect(File(r.panoramaPath).existsSync(), isTrue);
    } finally {
      await tmp.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
