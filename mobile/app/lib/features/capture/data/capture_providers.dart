import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/env.dart';
import '../../../core/providers.dart';
import '../domain/frame_quality.dart';
import '../domain/stitching/preview_stitcher.dart';
import 'capture_session_store.dart';

/// Injection points of the guided capture (ExecPlan
/// `ws1-m1-1-capture-ux.md`, C1). Tests override each one.

/// The guided capture kill switch. `CaptureEntryScreen` reads it here and
/// nowhere else; false always opens the legacy `CaptureScreen` (ExecPlan
/// `ws1-m1-1-capture-ux.md`, Decision Log "test seams").
final guidedCaptureEnabledProvider = Provider<bool>((ref) => Env.guidedCapture);

/// Seconds between the first pose of a plugin session and the first
/// auto-shot while the session has no frame. Auto-exposure settles before
/// the lock, the 1.5 s pivot window fills before the anchor, and the user
/// can tap the mode chip's "Change" (Decision Log, U1 "first shot").
const double kFirstShotSettleS = 1.5;

/// [kFirstShotSettleS]; controller tests set 0.
final guidedFirstShotSettleProvider = Provider<double>(
  (ref) => kFirstShotSettleS,
);

/// Root of the capture session folders: `<docs>/captures`. Each guided
/// session writes only into its own `<root>/<epochMs>/` folder.
final capturesRootProvider = Provider<Directory>(
  (ref) => Directory('${ref.watch(documentsDirProvider).path}/captures'),
);

/// The session store over the app's [LocalStore] (legacy `active` and
/// guided `active_guided` records).
final captureSessionStoreProvider = Provider<CaptureSessionStore>(
  (ref) => CaptureSessionStore(ref.watch(localStoreProvider)),
);

/// Sharpness and brightness of one preview JPEG.
typedef FrameQualityEvaluator = Future<FrameQuality> Function(String path);

/// [FrameQualityGate.evaluate] of [previewPath] in a background isolate.
/// Top-level, so the isolate message holds only the path.
Future<FrameQuality> evaluatePreviewQuality(String previewPath) =>
    Isolate.run(() => const FrameQualityGate().evaluate(previewPath));

/// The quality gate input of each shot. It reads the preview, never the
/// full-resolution frame.
final frameQualityEvaluatorProvider = Provider<FrameQualityEvaluator>(
  (ref) => evaluatePreviewQuality,
);

/// The on-device preview stitch ([runPreviewStitch], in an isolate).
final previewStitchRunnerProvider = Provider<PreviewStitchRunner>(
  (ref) => runPreviewStitch,
);
