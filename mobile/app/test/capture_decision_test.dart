import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/models.dart';
import 'package:tours360/features/capture/domain/capture_targets.dart';
import 'package:tours360/features/capture/domain/frame_quality.dart';
import 'package:tours360/features/capture/presentation/capture_controller.dart';

import 'support/seeded.dart';

void main() {
  // Every file the camera wrote is in the capture, was replaced (the controller
  // deletes it) or was refused. None is lost and none is counted twice.
  test('any order of shots, retakes and rejections keeps one file a target', () {
    final total = kFallbackCapturePlan.total;
    forSeeds(150, (random) {
      var state = const CaptureState(phase: CapturePhase.aiming);
      var rejects = 0;
      final byTarget = <int, String>{};
      final low = <int>{};
      for (var shot = 0; shot < 90; shot++) {
        if (random.nextInt(6) == 0) {
          state = state.copyWith(targetIndex: random.nextInt(total));
        }
        final target = state.targetIndex;
        final before = byTarget[target];
        final path = '$shot.jpg';
        final duplicate = random.nextInt(8) == 0;
        final result = const FrameQualityGate().assess(
          FrameQuality(
            sharpness: random.pick([0, 500, 500]),
            brightness: random.pick([0, 0.5, 0.5, 0.5, 1]),
          ),
          consecutiveRejects: rejects,
        );
        final decision = decideCapture(
          state: state,
          path: path,
          orientation: const FrameOrientation(yaw: 0, pitch: 0),
          qualityResult: result,
          duplicate: duplicate,
          consecutiveRejects: rejects,
        );
        state = decision.state;
        rejects = decision.consecutiveRejects;
        expect(rejects, lessThan(FrameQualityGate.kMaxAutoRejects));
        if (duplicate || !result.accepted) {
          expect(state.targetIndex, target);
          expect(decision.replacedPath, isNull);
        } else {
          byTarget[target] = path;
          result.quality.lowQuality ? low.add(target) : low.remove(target);
          expect(decision.replacedPath, before);
        }
        expect(
          Map.fromIterables(state.capturedTargets, state.framePaths),
          byTarget,
        );
        expect(state.framePaths.length, byTarget.length);
        expect(state.frameOrientations.length, byTarget.length);
        expect(state.lowQualityTargets, low);
        expect(state.targetIndex, inInclusiveRange(0, total - 1));
        if (state.phase == CapturePhase.review) {
          expect(byTarget.length, total);
          return;
        }
      }
    });
  });
}
