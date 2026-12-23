import 'dart:io';

import '../models/capture_session_dtos.dart';
import '../models/wire_enums.dart';

typedef CaptureUploadLoader = Future<CaptureUploadPlan> Function(
  String sessionDir, {
  required String title,
  required bool newTour,
  required String ownerId,
  required String sessionId,
  required String? parentId,
  int? expectedTargetCount,
});

class CaptureUploadUnreadable implements Exception {
  const CaptureUploadUnreadable();
}

class CaptureUploadPlan {
  CaptureUploadPlan({
    required this.title,
    required this.mode,
    required this.lens,
    required this.source,
    required this.device,
    required List<CaptureFrameUpload> frames,
    required int targetCount,
    required this.shareByLink,
    this.location,
  }) : frames = List.unmodifiable(frames) {
    if (frames.isEmpty || frames.length != targetCount) {
      throw const CaptureUploadUnreadable();
    }
  }

  final String title, mode, lens;
  final CaptureTrackingBackend source;
  final CaptureDevice device;
  final CaptureLocationBody? location;
  final bool shareByLink;
  final List<CaptureFrameUpload> frames;
  CaptureSessionCreateBody create({
    required String? tourId,
    required int? propertyId,
  }) => CaptureSessionCreateBody(
    title: title,
    mode: mode,
    lens: lens,
    source: source,
    device: device,
    location: tourId == null ? location : null,
    tourId: tourId,
    propertyId: tourId == null ? propertyId : null,
  );
}

class CaptureFrameUpload {
  const CaptureFrameUpload({
    required this.file,
    required this.roomId,
    required this.roomLabel,
    required this.frameIndex,
    required this.metadata,
  });
  final File file;
  final String roomId, roomLabel;
  final int frameIndex;
  final CaptureFrameMetadataBody metadata;
  String get waypointId => 'w0';
  CaptureFrameBody register(String key) => CaptureFrameBody(
    roomId: roomId,
    roomLabel: roomLabel,
    frameIndex: frameIndex,
    waypointId: waypointId,
    r2Key: key,
    metadata: metadata,
  );
}
