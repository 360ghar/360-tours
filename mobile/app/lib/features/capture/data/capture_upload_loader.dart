import 'dart:convert';
import 'dart:io';

import '../../../core/models/capture_session_dtos.dart';
import '../../../core/models/wire_enums.dart';
import '../../../core/models/wire_object.dart';
import '../../../core/storage/capture_paths.dart';
import '../../../core/upload/capture_upload_plan.dart';
import '../domain/capture_log.dart';
import '../domain/map_anchor.dart';
import '../domain/pose_math.dart';

/// Load from the private session every time the queue needs a frame. Never
/// trust a path, camera default or account from a serialized job.
CaptureUploadLoader captureUploadLoader(Directory root) =>
    (
      String sessionDir, {
      required String title,
      required bool newTour,
      required String ownerId,
      required String sessionId,
      required String? parentId,
      int? expectedTargetCount,
    }) async {
      try {
        if (isIntakePath(sessionDir) ||
            !isDirectChildOf(sessionDir, root) ||
            !isSafeCapturePath(sessionDir, root)) {
          throw const CaptureUploadUnreadable();
        }
        File safeFile(String name) {
          final file = File('$sessionDir/$name');
          if (!isSafeCapturePath(file.path, root)) {
            throw const CaptureUploadUnreadable();
          }
          return file;
        }

        WireObject read(File file) {
          if (file.lengthSync() > 2 * 1024 * 1024) {
            throw const CaptureUploadUnreadable();
          }
          return jsonDecode(file.readAsStringSync()) as WireObject;
        }

        final owner = read(safeFile('cloud_owner.json'));
        if (owner['schema'] != 'tours360.capture-owner/1' ||
            ownerId.isEmpty ||
            owner['owner_id'] != ownerId ||
            owner['session_id'] != sessionId ||
            owner['parent_id'] != parentId ||
            (parentId != null && newTour)) {
          throw const CaptureUploadUnreadable();
        }
        final log = CaptureLog.fromJson(read(safeFile('session.json')));
        final meta = read(safeFile('cloud_meta.json'));
        final yaw = meta.field<num>('yaw_origin_raw_deg').toDouble();
        final (appMode, lens, source) = switch ((
          log.mode,
          log.device.platform,
        )) {
          (CaptureLogMode.arkitMain, 'ios') => (
            'precise',
            'wide',
            CaptureTrackingBackend.arkit,
          ),
          (CaptureLogMode.motionUltrawide, 'ios') => (
            'quick',
            'ultra_wide',
            CaptureTrackingBackend.coremotion,
          ),
          (CaptureLogMode.motionUltrawide, 'android') => (
            'quick',
            'ultra_wide',
            CaptureTrackingBackend.gameRotationVector,
          ),
          _ => throw const CaptureUploadUnreadable(),
        };
        // Before target_count was stored beside the log, standalone assets
        // recorded their own plan size. Never infer it from the frame count.
        final count = meta.containsKey('target_count')
            ? meta.field<int>('target_count')
            : parentId == null
            ? expectedTargetCount
            : null;
        if (count == null ||
            (expectedTargetCount != null && count != expectedTargetCount) ||
            count != log.frames.length ||
            meta['schema'] != 'tours360.capture-cloud/1' ||
            !yaw.isFinite ||
            log.sessionId != sessionId ||
            meta['app_mode'] != appMode ||
            meta['log_mode'] != log.mode.wire ||
            meta['lens'] != lens ||
            meta['pose_source'] != source.wire ||
            log.frames.isEmpty) {
          throw const CaptureUploadUnreadable();
        }
        final fix = safeFile('map_anchor.json');
        final anchor = fix.existsSync() ? MapAnchor.fromJson(read(fix)) : null;
        final ids = <int>{}, targets = <int>{};
        final frames = <CaptureFrameUpload>[];
        for (final f in log.frames) {
          final target = f.target;
          if (f.index < 0 ||
              !ids.add(f.index) ||
              f.file != CaptureLogFrame.fileForIndex(f.index) ||
              f.pose.trackingBackend.wire != source.wire ||
              target == null ||
              target.index < 0 ||
              target.index >= count ||
              !targets.add(target.index)) {
            throw const CaptureUploadUnreadable();
          }
          final file = safeFile(f.file);
          if (!file.existsSync() || file.lengthSync() == 0) {
            throw const CaptureUploadUnreadable();
          }
          frames.add(
            CaptureFrameUpload(
              file: file,
              roomId: sessionId,
              roomLabel: title,
              frameIndex: f.index,
              metadata: _metadata(
                f,
                yaw,
                source,
                target.index == 0 ? anchor?.headingDeg : null,
              ),
            ),
          );
        }
        return CaptureUploadPlan(
          targetCount: count,
          title: title,
          mode: log.mode.wire,
          lens: lens,
          source: source,
          device: (
            platform: log.device.platform,
            model: log.device.model,
            osVersion: log.device.osVersion,
            appVersion: log.device.appVersion,
          ),
          shareByLink: owner.field<bool>('share_by_link') && parentId == null,
          location:
              newTour && anchor?.latitude != null && anchor?.longitude != null
              ? CaptureLocationBody(
                  latitude: anchor!.latitude!,
                  longitude: anchor.longitude!,
                  altitude: anchor.altitudeM,
                  accuracy: anchor.accuracyM,
                  heading: anchor.headingDeg,
                  headingAccuracy: anchor.headingAccuracyDeg,
                )
              : null,
          frames: frames,
        );
      } on Object {
        // Keep raw paths, contents and coordinates out of queue diagnostics.
        throw const CaptureUploadUnreadable();
      }
    };

CaptureFrameMetadataBody _metadata(
  CaptureLogFrame frame,
  double yaw,
  CaptureTrackingBackend source,
  double? heading,
) {
  final q = rotateYaw(frame.pose.orientation, -yaw);
  final p = frame.pose.position;
  final position = p == null ? null : rotateYawVec([p.x, p.y, p.z], -yaw);
  final k = frame.intrinsics;
  final e = frame.exposure, w = frame.whiteBalance, t = frame.target;
  return CaptureFrameMetadataBody(
    timestamp: frame.timestampS,
    orientation: (w: q.w, x: q.x, y: q.y, z: q.z),
    position: position == null
        ? null
        : (x: position[0], y: position[1], z: position[2]),
    trackingQuality: frame.pose.trackingQuality.wire,
    trackingBackend: source,
    intrinsics: (fx: k.fx, fy: k.fy, cx: k.cx, cy: k.cy),
    width: frame.width,
    height: frame.height,
    exposure: e == null
        ? null
        : (duration: e.durationS, iso: e.iso, locked: e.locked),
    whiteBalance: w == null ? null : (gains: w.gainsRgb, locked: w.locked),
    target: t == null
        ? null
        : (index: t.index, yaw: t.yawDeg, pitch: t.pitchDeg),
    heading: heading,
  );
}
