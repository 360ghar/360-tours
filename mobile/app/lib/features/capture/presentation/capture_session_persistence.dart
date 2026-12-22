import '../data/capture_session_store.dart';
import '../domain/capture_session.dart';
import 'capture_state.dart';

/// Persists the current capture state and returns the updated session.
/// Returns null when there is no active session or store.
Future<CaptureSession?> persistCaptureSession({
  required CaptureSession? session,
  required CaptureSessionStore? store,
  required CaptureState state,
}) async {
  if (session == null || store == null) return null;
  final frames = [
    for (var i = 0; i < state.capturedTargets.length; i++)
      CapturedFrameRecord(
        targetIndex: state.capturedTargets[i],
        path: state.framePaths[i],
        orientation: state.frameOrientations[i],
        lowQuality: state.lowQualityTargets.contains(state.capturedTargets[i]),
      ),
  ];
  final next = CaptureSession(
    id: session.id,
    createdAt: session.createdAt,
    assetId: session.assetId,
    profile: session.profile,
    targetIndex: state.phase == CapturePhase.review
        ? state.total - 1
        : state.targetIndex,
    frames: frames,
    skippedTargets: state.skippedTargets.toList()..sort(),
    ownerId: session.ownerId,
  );
  await store.save(next);
  return next;
}
