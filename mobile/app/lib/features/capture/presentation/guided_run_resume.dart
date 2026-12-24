part of 'guided_run.dart';

/// Recovery of a guided run (ExecPlan `ws1-m1-1-capture-ux.md`, C2): the
/// rebuild from disk after a kill, the restart of the plugin on a run, and
/// the re-anchor that aligns a new plugin session to the stored frames.
/// Split from `guided_run.dart` to keep both under the size limit.

/// Opens the stored session of [offer] again after a kill: starts the
/// plugin in the stored mode and folder, restores the frames, the
/// coverage, the skipped targets and the open targets, and waits for the
/// re-anchor. On failure it stops the plugin and rethrows; the folder and
/// the record stay.
Future<GuidedRun> reopenGuidedRun({
  required PanoCapture capture,
  required CaptureSessionStore store,
  required GuidedResumeOffer offer,
  required void Function(PoseMsg) onPose,
  required VoidCallback onLost,
  required CapabilityMsg capability,
}) async {
  final r = offer.record;
  if (offer.log.device.platform != capability.device.platform) {
    throw const PanoCaptureException(PanoCaptureException.unsupported);
  }
  final poses = watchCameraPoses(capture, onPose, onLost);
  try {
    final k = await openGuidedCamera(
      capture,
      r.mode,
      r.sessionDir,
      capability.device.platform,
      expectedRotation: capability.sensorOrientationDeg,
    );
    if (offer.log.frames.any(
      (frame) => frame.width != k.width || frame.height != k.height,
    )) {
      throw const PanoCaptureException(PanoCaptureException.unsupported);
    }
    final aim =
        GuidedAim(
            hasPosition: r.mode.hasPosition,
            sensorOrientationDeg: k.sensorOrientationDeg,
          )
          ..yawOriginRawDeg = r.yawOriginRawDeg
          ..pivot.anchor = r.pivotAnchor;
    final run = GuidedRun._(
      capture: capture,
      store: store,
      aim: aim,
      frames: GuidedFrames(
        sessionDir: r.sessionDir,
        sessionId: r.sessionId,
        createdAt: r.createdAt,
        mode: r.mode,
        device: offer.log.device,
      ),
      k: k,
      record: r.copyWith(nextFrameIndex: offer.nextFrameIndex),
    ).._poses = poses;
    for (final f in restoreGuidedFrames(offer)) {
      run.frames.accept(f);
      run.coverage.paintFrame(f.appPose, f.k);
    }
    bool open(int t) => run.frames.forTarget(t) == null;
    run.skipped.addAll(r.skippedTargets.where(open));
    run.queue.addAll([
      for (final t in r.plan.targets)
        if (open(t.index) && !run.skipped.contains(t.index)) t.index,
    ]);
    run._reanchor = GuidedReanchor(
      sensorOrientationDeg: k.sensorOrientationDeg,
    );
    return run;
  } on Object {
    await poses.cancel();
    await GuidedRun._stopQuietly(capture);
    rethrow;
  }
}

extension GuidedRunResume on GuidedRun {
  /// The target whose stored frame the re-anchor shows (the lowest captured
  /// target); null when no re-anchor waits.
  int? get reanchorTarget => _reanchor == null || frames.frames.isEmpty
      ? null
      : frames.frames.map((f) => f.targetIndex).reduce(math.min);

  /// The phone is still enough for "Continue" (re-anchor only).
  bool get reanchorStill => _reanchor?.still ?? false;

  /// The run as a resume offer (after a failed restart).
  GuidedResumeOffer offer() =>
      GuidedResumeOffer(record: _record, log: frames.toLog());

  /// Starts the plugin again in the same mode and folder (after a suspend,
  /// or for a re-shoot after a pause). A run with frames then waits for the
  /// re-anchor ([confirmReanchor]); a run without frames takes a new yaw
  /// origin. The next shot locks exposure again. On failure it stops the
  /// plugin and rethrows; nothing is deleted.
  Future<void> restart(
    void Function(PoseMsg) onPose,
    VoidCallback onLost,
  ) async {
    await stop();
    _poses = watchCameraPoses(capture, onPose, onLost);
    try {
      final started = await openGuidedCamera(
        capture,
        _record.mode,
        sessionDir,
        frames.device.platform,
        expectedRotation: k.sensorOrientationDeg,
      );
      if (started.width != k.width || started.height != k.height) {
        throw const PanoCaptureException(PanoCaptureException.unsupported);
      }
    } on Object {
      await _poses?.cancel();
      _poses = null;
      await GuidedRun._stopQuietly(capture);
      rethrow;
    }
    _live = true;
    _lockTried = false;
    if (frames.frames.isEmpty) {
      aim.newSession();
    } else {
      _reanchor = GuidedReanchor(sensorOrientationDeg: k.sensorOrientationDeg);
    }
  }

  /// A pose of the new plugin session before "Continue".
  void addReanchorPose(PoseMsg pose) => _reanchor?.add(pose);

  /// "Continue": aligns the new plugin session to the stored frame of
  /// [reanchorTarget] (Decision Log "resume"). `a1` is the pivot anchor
  /// (first world), else the stored position of that frame. Frame times go on
  /// after the last stored one. Returns false, and changes nothing, while
  /// the phone moves or before enough poses.
  bool confirmReanchor() {
    final re = _reanchor;
    final target = reanchorTarget;
    if (re == null || target == null) return false;
    final stored = frames.forTarget(target)!.log.pose;
    final p = stored.position;
    final alignment = re.solve(
      stored: stored.orientation,
      hasPosition: aim.hasPosition,
      anchorStored: aim.pivot.anchor ?? (p == null ? null : [p.x, p.y, p.z]),
    );
    if (alignment == null) return false;
    final lastT = frames.frames
        .map((f) => f.log.timestampS)
        .fold(0.0, math.max);
    aim.newSession(alignment: alignment, clockOriginS: re.latestT! - lastT);
    _reanchor = null;
    return true;
  }
}
