import 'api_dtos.dart';
import 'wire_enums.dart';
import 'wire_object.dart';

class CaptureLocationBody {
  const CaptureLocationBody({
    required this.latitude,
    required this.longitude,
    this.altitude,
    this.accuracy,
    this.heading,
    this.headingAccuracy,
  });
  final double latitude, longitude;
  final double? altitude, accuracy, heading, headingAccuracy;

  WireObject toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'altitude_m': ?altitude,
    'accuracy_m': ?accuracy,
    'heading_deg': ?heading,
    'heading_accuracy_deg': ?headingAccuracy,
  };
}

typedef CaptureDevice = ({
  String platform,
  String model,
  String? osVersion,
  String? appVersion,
});

class CaptureSessionCreateBody {
  const CaptureSessionCreateBody({
    required this.title,
    required this.mode,
    required this.lens,
    required this.source,
    required this.device,
    this.location,
    this.tourId,
    this.propertyId,
  });

  final String title, mode, lens;
  final CaptureTrackingBackend source;
  final CaptureDevice device;
  final CaptureLocationBody? location;
  final String? tourId;
  final int? propertyId;

  WireObject toJson() => {
    'title': clampName(title),
    'tour_id': ?tourId,
    'property_id': ?propertyId,
    'capture_meta': {
      'capture_mode': mode,
      'lens': lens,
      'pose_source': source.wire,
    },
    'device_info': {
      'platform': device.platform,
      'model': device.model,
      'os_version': ?device.osVersion,
      'app_version': ?device.appVersion,
    },
    'location': ?location?.toJson(),
  };
}

class CaptureFrameMetadataBody {
  const CaptureFrameMetadataBody({
    required this.timestamp,
    required this.orientation,
    this.position,
    required this.trackingQuality,
    required this.trackingBackend,
    required this.intrinsics,
    required this.width,
    required this.height,
    this.exposure,
    this.whiteBalance,
    this.target,
    this.heading,
  });
  final double timestamp;
  final ({double w, double x, double y, double z}) orientation;
  final ({double x, double y, double z})? position;
  final String trackingQuality;
  final CaptureTrackingBackend trackingBackend;
  final ({double fx, double fy, double cx, double cy}) intrinsics;
  final int width, height;
  final ({double duration, double iso, bool locked})? exposure;
  final ({List<double> gains, bool locked})? whiteBalance;
  final ({int index, double yaw, double pitch})? target;
  final double? heading;

  WireObject toJson() => {
    'timestamp_s': timestamp,
    'pose': {
      'orientation_quat': {
        'w': orientation.w,
        'x': orientation.x,
        'y': orientation.y,
        'z': orientation.z,
      },
      if (position case final p?) 'position_m': {'x': p.x, 'y': p.y, 'z': p.z},
      'tracking_quality': trackingQuality,
      'tracking_backend': trackingBackend.wire,
    },
    'camera': {
      'intrinsics': {
        'fx': intrinsics.fx,
        'fy': intrinsics.fy,
        'cx': intrinsics.cx,
        'cy': intrinsics.cy,
      },
      'resolution': [width, height],
    },
    if (exposure case final e?)
      'exposure': {'duration_s': e.duration, 'iso': e.iso, 'locked': e.locked},
    if (whiteBalance case final wb?)
      'white_balance': {'gains_rgb': wb.gains, 'locked': wb.locked},
    if (target case final t?)
      'target': {'index': t.index, 'yaw_deg': t.yaw, 'pitch_deg': t.pitch},
    'compass_heading_deg': ?heading,
  };
}

class CaptureFrameBody {
  const CaptureFrameBody({
    required this.roomId,
    required this.roomLabel,
    required this.frameIndex,
    required this.r2Key,
    required this.metadata,
    this.waypointId = 'w0',
    this.waypointIndex = 0,
  });
  final String roomId, roomLabel, waypointId, r2Key;
  final int frameIndex, waypointIndex;
  final CaptureFrameMetadataBody metadata;

  WireObject toJson() => {
    'room_id': roomId,
    'room_label': clampName(roomLabel),
    'waypoint_id': waypointId,
    'waypoint_index': waypointIndex,
    'frame_index': frameIndex,
    'r2_key': r2Key,
    'metadata': metadata.toJson(),
  };
}

class CaptureReplace {
  const CaptureReplace(this.roomId, this.waypointId, this.sceneId);
  final String roomId, waypointId, sceneId;

  WireObject toJson() => {
    'room_id': roomId,
    'waypoint_id': waypointId,
    'scene_id': sceneId,
  };
}

class CaptureFrameDto {
  const CaptureFrameDto({
    required this.id,
    required this.sessionId,
    required this.roomId,
    required this.waypointId,
    required this.frameIndex,
    required this.r2Key,
  });
  final String id, sessionId, roomId, waypointId;
  final int frameIndex;
  final String? r2Key;

  factory CaptureFrameDto.fromJson(WireObject j) => CaptureFrameDto(
    id: j.identifier('id'),
    sessionId: j.identifier('session_id'),
    roomId: j.identifier('room_id'),
    waypointId: j.identifier('waypoint_id'),
    frameIndex: j.field('frame_index'),
    r2Key: j.optional('r2_key'),
  );
}

class CaptureProcessingItemDto {
  const CaptureProcessingItemDto({
    required this.roomId,
    required this.waypointId,
    required this.sceneId,
    required this.jobId,
    required this.frameCount,
    required this.replaced,
    required this.status,
    this.nextJobId,
  });
  final String roomId, waypointId, sceneId, jobId;
  final int frameCount;
  final bool replaced;
  final AIJobStatus? status;
  final String? nextJobId;

  factory CaptureProcessingItemDto.fromJson(WireObject j) =>
      CaptureProcessingItemDto(
        roomId: j.identifier('room_id'),
        waypointId: j.identifier('waypoint_id'),
        sceneId: j.identifier('scene_id'),
        jobId: j.identifier('job_id'),
        frameCount: j.field('frame_count'),
        replaced: j.field('replaced'),
        status: AIJobStatus.fromJson(j.identifier('status')),
        nextJobId: j.optional('next_job_id'),
      );
}

class CaptureProcessingDto {
  const CaptureProcessingDto(this.items);
  final List<CaptureProcessingItemDto> items;
  factory CaptureProcessingDto.fromJson(WireObject j) => CaptureProcessingDto(
    j.objects('items', CaptureProcessingItemDto.fromJson),
  );
}

/// Both session shapes use the same status and identity. Only the detail
/// endpoint returns registered frames, which the queue reconciles on replay.
class CaptureSessionDto {
  const CaptureSessionDto({
    required this.id,
    required this.tourId,
    required this.status,
    required this.createdTour,
    this.processing,
    this.frames = const [],
  });
  final String id;
  final String? tourId;
  final CaptureSessionStatus? status;
  final bool createdTour;
  final CaptureProcessingDto? processing;
  final List<CaptureFrameDto> frames;

  factory CaptureSessionDto.fromJson(WireObject j, {bool detail = false}) =>
      CaptureSessionDto(
        id: j.identifier('id'),
        tourId: j.optional('tour_id'),
        status: CaptureSessionStatus.fromJson(j.identifier('status')),
        createdTour: j.field('created_tour'),
        processing: j.nested('processing', CaptureProcessingDto.fromJson),
        frames: detail || j.containsKey('frames')
            ? j.objects('frames', CaptureFrameDto.fromJson)
            : const [],
      );
}
