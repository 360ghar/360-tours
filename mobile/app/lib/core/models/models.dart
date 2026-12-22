// Shared domain models for 360 Tours. Single file on purpose — this is the
// contract every feature codes against. Plain immutable classes, JSON maps.

import 'dart:io';

import '../env.dart';

/// Sentinel used by `copyWith` so nullable fields can be reset to `null`
/// (distinguishing "not passed" from "explicitly null").
const _sentinel = Object();

enum AssetType { pano360, model3d, lidar }

/// Device orientation recorded with each captured frame (degrees). Feeds the
/// on-device fallback stitchers only. The cloud re-stitch request carries frame
/// URLs and nothing else (`SceneStitchRequest` has no pose field), so the
/// orientation never leaves the device.
class FrameOrientation {
  final double yaw;
  final double pitch;
  final double roll;

  const FrameOrientation({
    required this.yaw,
    required this.pitch,
    this.roll = 0,
  });

  Map<String, dynamic> toJson() => {'yaw': yaw, 'pitch': pitch, 'roll': roll};

  factory FrameOrientation.fromJson(Map<String, dynamic> json) =>
      FrameOrientation(
        yaw: (json['yaw'] as num?)?.toDouble() ?? 0,
        pitch: (json['pitch'] as num?)?.toDouble() ?? 0,
        roll: (json['roll'] as num?)?.toDouble() ?? 0,
      );
}

enum AssetStatus {
  capturing,
  stitching,
  uploading,
  pendingCloudStitch,
  processing3d,
  ready,
  failed,
}

class AppUser {
  final String id;
  final String email;
  final String? displayName;
  final String? photoUrl;

  const AppUser({
    required this.id,
    required this.email,
    this.displayName,
    this.photoUrl,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'photoUrl': photoUrl,
  };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as String,
    email: json['email'] as String? ?? '',
    displayName: json['displayName'] as String?,
    photoUrl: json['photoUrl'] as String?,
  );
}

/// A captured scan: one 360 panorama (Phase 1) that can grow into a
/// multi-room tour (rooms).
class ScanAsset {
  final String id;
  final String ownerId;
  final String name;
  final AssetType type;
  final AssetStatus status;
  final DateTime createdAt;

  /// Gallery originals stay private and never enter the panorama uploader.
  final bool galleryUpload;

  /// Local file path of the stitched equirectangular panorama.
  final String? panoramaPath;

  /// Remote URL once uploaded.
  final String? panoramaUrl;

  /// Local paths of the raw captured frames (kept for cloud re-stitch).
  final List<String> framePaths;

  final String? thumbnailPath;
  final String? shareCode;
  final String? model3dUrl;

  /// Backend Tour id once the asset has been created remotely.
  final String? remoteTourId;

  /// Backend id of the main scene (the panorama of this capture), stored when
  /// the queue creates it. A queue job that sees this id never uploads the
  /// panorama or creates a scene again.
  final String? remoteSceneId;

  /// Per-frame device orientation, parallel to [framePaths].
  final List<FrameOrientation> frameOrientations;

  /// Camera FOV used by the capture plan. Null keeps legacy captures valid.
  final double? captureHFovDeg;
  final double? captureVFovDeg;

  /// Per-frame source metadata used by cloud refinement.
  final List<int>? frameTargetIndices;
  final List<bool>? frameLowQuality;

  /// Refinement is optional after the local panorama is published.
  final bool cloudStitchFailed;
  final bool cloudStitchPending;

  /// Local stitch quality metrics sent with spatial generation requests.
  final double? captureCoveragePercent;
  final double? captureSeamScore;
  final double? captureExposureScore;
  final double? captureSharpnessScore;
  final int? captureFrameCount;
  final int? captureLowQualityCount;
  final int? capturePlanTargetCount;
  final int? captureSkippedCount;

  /// Non-fatal AI spatial navigation state.
  final bool spatialAiPending;
  final bool spatialAiFailed;
  final double? spatialQualityScore;
  final bool published;

  /// Backend listing the tour is linked to on create (`property_id`), picked
  /// after capture. Null leaves the tour unlinked.
  final int? propertyId;

  /// Absolute session folder of a guided capture (`session.json`, frames,
  /// previews). Null for legacy captures. Such assets never get the legacy
  /// cloud stitch.
  final String? captureLogDir;

  const ScanAsset({
    required this.id,
    required this.ownerId,
    required this.name,
    this.type = AssetType.pano360,
    this.status = AssetStatus.capturing,
    required this.createdAt,
    this.galleryUpload = false,
    this.panoramaPath,
    this.panoramaUrl,
    this.framePaths = const [],
    this.thumbnailPath,
    this.shareCode,
    this.model3dUrl,
    this.remoteTourId,
    this.remoteSceneId,
    this.frameOrientations = const [],
    this.propertyId,
    this.captureHFovDeg,
    this.captureVFovDeg,
    this.frameTargetIndices,
    this.frameLowQuality,
    this.cloudStitchFailed = false,
    this.cloudStitchPending = false,
    this.captureCoveragePercent,
    this.captureSeamScore,
    this.captureExposureScore,
    this.captureSharpnessScore,
    this.captureFrameCount,
    this.captureLowQualityCount,
    this.capturePlanTargetCount,
    this.captureSkippedCount,
    this.spatialAiPending = false,
    this.spatialAiFailed = false,
    this.spatialQualityScore,
    this.published = false,
    this.captureLogDir,
  });

  /// The local panorama remains viewable while optional refinement or spatial
  /// navigation is pending or failed.
  bool get canViewTour =>
      published &&
      remoteTourId != null &&
      (panoramaUrl != null ||
          (panoramaPath != null && File(panoramaPath!).existsSync()));

  ScanAsset copyWith({
    String? name,
    AssetType? type,
    AssetStatus? status,
    Object? panoramaPath = _sentinel,
    Object? panoramaUrl = _sentinel,
    List<String>? framePaths,
    Object? thumbnailPath = _sentinel,
    Object? shareCode = _sentinel,
    Object? model3dUrl = _sentinel,
    Object? remoteTourId = _sentinel,
    Object? remoteSceneId = _sentinel,
    List<FrameOrientation>? frameOrientations,
    Object? captureHFovDeg = _sentinel,
    Object? captureVFovDeg = _sentinel,
    Object? frameTargetIndices = _sentinel,
    Object? frameLowQuality = _sentinel,
    bool? cloudStitchFailed,
    bool? cloudStitchPending,
    Object? captureCoveragePercent = _sentinel,
    Object? captureSeamScore = _sentinel,
    Object? captureExposureScore = _sentinel,
    Object? captureSharpnessScore = _sentinel,
    Object? captureFrameCount = _sentinel,
    Object? captureLowQualityCount = _sentinel,
    Object? capturePlanTargetCount = _sentinel,
    Object? captureSkippedCount = _sentinel,
    bool? spatialAiPending,
    bool? spatialAiFailed,
    Object? spatialQualityScore = _sentinel,
    bool? published,
    Object? captureLogDir = _sentinel,
  }) => ScanAsset(
    id: id,
    ownerId: ownerId,
    name: name ?? this.name,
    type: type ?? this.type,
    status: status ?? this.status,
    createdAt: createdAt,
    galleryUpload: galleryUpload,
    panoramaPath: identical(panoramaPath, _sentinel)
        ? this.panoramaPath
        : panoramaPath as String?,
    panoramaUrl: identical(panoramaUrl, _sentinel)
        ? this.panoramaUrl
        : panoramaUrl as String?,
    framePaths: framePaths ?? this.framePaths,
    thumbnailPath: identical(thumbnailPath, _sentinel)
        ? this.thumbnailPath
        : thumbnailPath as String?,
    shareCode: identical(shareCode, _sentinel)
        ? this.shareCode
        : shareCode as String?,
    model3dUrl: identical(model3dUrl, _sentinel)
        ? this.model3dUrl
        : model3dUrl as String?,
    remoteTourId: identical(remoteTourId, _sentinel)
        ? this.remoteTourId
        : remoteTourId as String?,
    remoteSceneId: identical(remoteSceneId, _sentinel)
        ? this.remoteSceneId
        : remoteSceneId as String?,
    frameOrientations: frameOrientations ?? this.frameOrientations,
    propertyId: propertyId,
    captureHFovDeg: identical(captureHFovDeg, _sentinel)
        ? this.captureHFovDeg
        : (captureHFovDeg as num?)?.toDouble(),
    captureVFovDeg: identical(captureVFovDeg, _sentinel)
        ? this.captureVFovDeg
        : (captureVFovDeg as num?)?.toDouble(),
    frameTargetIndices: identical(frameTargetIndices, _sentinel)
        ? this.frameTargetIndices
        : (frameTargetIndices as List?)?.cast<int>(),
    frameLowQuality: identical(frameLowQuality, _sentinel)
        ? this.frameLowQuality
        : (frameLowQuality as List?)?.cast<bool>(),
    cloudStitchFailed: cloudStitchFailed ?? this.cloudStitchFailed,
    cloudStitchPending: cloudStitchPending ?? this.cloudStitchPending,
    captureCoveragePercent: identical(captureCoveragePercent, _sentinel)
        ? this.captureCoveragePercent
        : (captureCoveragePercent as num?)?.toDouble(),
    captureSeamScore: identical(captureSeamScore, _sentinel)
        ? this.captureSeamScore
        : (captureSeamScore as num?)?.toDouble(),
    captureExposureScore: identical(captureExposureScore, _sentinel)
        ? this.captureExposureScore
        : (captureExposureScore as num?)?.toDouble(),
    captureSharpnessScore: identical(captureSharpnessScore, _sentinel)
        ? this.captureSharpnessScore
        : (captureSharpnessScore as num?)?.toDouble(),
    captureFrameCount: identical(captureFrameCount, _sentinel)
        ? this.captureFrameCount
        : captureFrameCount as int?,
    captureLowQualityCount: identical(captureLowQualityCount, _sentinel)
        ? this.captureLowQualityCount
        : captureLowQualityCount as int?,
    capturePlanTargetCount: identical(capturePlanTargetCount, _sentinel)
        ? this.capturePlanTargetCount
        : capturePlanTargetCount as int?,
    captureSkippedCount: identical(captureSkippedCount, _sentinel)
        ? this.captureSkippedCount
        : captureSkippedCount as int?,
    spatialAiPending: spatialAiPending ?? this.spatialAiPending,
    spatialAiFailed: spatialAiFailed ?? this.spatialAiFailed,
    spatialQualityScore: identical(spatialQualityScore, _sentinel)
        ? this.spatialQualityScore
        : (spatialQualityScore as num?)?.toDouble(),
    published: published ?? this.published,
    captureLogDir: identical(captureLogDir, _sentinel)
        ? this.captureLogDir
        : captureLogDir as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'name': name,
    'type': type.name,
    'status': status.name,
    'createdAt': createdAt.toIso8601String(),
    if (galleryUpload) 'galleryUpload': true,
    'panoramaPath': panoramaPath,
    'panoramaUrl': panoramaUrl,
    'framePaths': framePaths,
    'thumbnailPath': thumbnailPath,
    'shareCode': shareCode,
    'model3dUrl': model3dUrl,
    'remoteTourId': remoteTourId,
    'remoteSceneId': remoteSceneId,
    'frameOrientations': frameOrientations.map((o) => o.toJson()).toList(),
    'propertyId': propertyId,
    'captureHFovDeg': captureHFovDeg,
    'captureVFovDeg': captureVFovDeg,
    'frameTargetIndices': frameTargetIndices,
    'frameLowQuality': frameLowQuality,
    'cloudStitchFailed': cloudStitchFailed,
    'cloudStitchPending': cloudStitchPending,
    'captureCoveragePercent': captureCoveragePercent,
    'captureSeamScore': captureSeamScore,
    'captureExposureScore': captureExposureScore,
    'captureSharpnessScore': captureSharpnessScore,
    'captureFrameCount': captureFrameCount,
    'captureLowQualityCount': captureLowQualityCount,
    'capturePlanTargetCount': capturePlanTargetCount,
    'captureSkippedCount': captureSkippedCount,
    'spatialAiPending': spatialAiPending,
    'spatialAiFailed': spatialAiFailed,
    'spatialQualityScore': spatialQualityScore,
    'published': published,
    'captureLogDir': captureLogDir,
  };

  /// Strict: a record that cannot be read as an asset throws
  /// [FormatException], and the repository quarantines it. An unknown status
  /// or type fails closed (never `ready`), and a missing `createdAt` is an
  /// error (never "now", which would reorder the list on every read).
  factory ScanAsset.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('asset: id is missing');
    }
    final ownerId = json['ownerId'];
    if (ownerId is! String || ownerId.isEmpty) {
      throw const FormatException('asset: ownerId is missing');
    }
    final status = AssetStatus.values.asNameMap()[json['status']];
    if (status == null) {
      throw FormatException('asset: unknown status ${json['status']}');
    }
    // Records written before asset types were persisted are panoramas. Keep
    // those captures readable so a migration is not required at startup.
    final type = json['type'] == null
        ? AssetType.pano360
        : AssetType.values.asNameMap()[json['type']];
    if (type == null) {
      throw FormatException('asset: unknown type ${json['type']}');
    }
    final createdAt = DateTime.tryParse(json['createdAt'] as String? ?? '');
    if (createdAt == null) {
      throw const FormatException('asset: createdAt is missing');
    }
    return ScanAsset(
      id: id,
      ownerId: ownerId,
      name: json['name'] as String? ?? 'Untitled',
      type: type,
      status: status,
      createdAt: createdAt,
      galleryUpload: json['galleryUpload'] == true,
      panoramaPath: json['panoramaPath'] as String?,
      panoramaUrl: json['panoramaUrl'] as String?,
      // A bad element rejects the record (the repository quarantines it): a
      // silently shortened list would re-stitch with frames missing or with
      // orientations out of step.
      framePaths: [
        for (final f in (json['framePaths'] as List? ?? const []))
          f is String
              ? f
              : throw const FormatException(
                  'asset: framePaths holds a non-string',
                ),
      ],
      thumbnailPath: json['thumbnailPath'] as String?,
      shareCode: json['shareCode'] as String?,
      model3dUrl: json['model3dUrl'] as String?,
      remoteTourId: json['remoteTourId'] as String?,
      remoteSceneId: json['remoteSceneId'] as String?,
      frameOrientations: [
        for (final o in (json['frameOrientations'] as List? ?? const []))
          o is Map
              ? FrameOrientation.fromJson(Map<String, dynamic>.from(o))
              : throw const FormatException(
                  'asset: frameOrientations holds a non-object',
                ),
      ],
      propertyId: (json['propertyId'] as num?)?.toInt(),
      captureHFovDeg: (json['captureHFovDeg'] as num?)?.toDouble(),
      captureVFovDeg: (json['captureVFovDeg'] as num?)?.toDouble(),
      frameTargetIndices: [
        for (final value in (json['frameTargetIndices'] as List? ?? const []))
          value is int
              ? value
              : throw const FormatException(
                  'asset: frameTargetIndices holds a non-int',
                ),
      ],
      frameLowQuality: [
        for (final value in (json['frameLowQuality'] as List? ?? const []))
          value is bool
              ? value
              : throw const FormatException(
                  'asset: frameLowQuality holds a non-bool',
                ),
      ],
      cloudStitchFailed: json['cloudStitchFailed'] as bool? ?? false,
      cloudStitchPending: json['cloudStitchPending'] as bool? ?? false,
      captureCoveragePercent: (json['captureCoveragePercent'] as num?)
          ?.toDouble(),
      captureSeamScore: (json['captureSeamScore'] as num?)?.toDouble(),
      captureExposureScore: (json['captureExposureScore'] as num?)?.toDouble(),
      captureSharpnessScore: (json['captureSharpnessScore'] as num?)
          ?.toDouble(),
      captureFrameCount: (json['captureFrameCount'] as num?)?.toInt(),
      captureLowQualityCount: (json['captureLowQualityCount'] as num?)?.toInt(),
      capturePlanTargetCount: (json['capturePlanTargetCount'] as num?)?.toInt(),
      captureSkippedCount: (json['captureSkippedCount'] as num?)?.toInt(),
      spatialAiPending: json['spatialAiPending'] as bool? ?? false,
      spatialAiFailed: json['spatialAiFailed'] as bool? ?? false,
      spatialQualityScore: (json['spatialQualityScore'] as num?)?.toDouble(),
      published: json['published'] as bool? ?? false,
      captureLogDir: json['captureLogDir'] as String?,
    );
  }
}

/// One room inside a multi-room tour. Each room has its own panorama and
/// hotspots that jump to other rooms.
class Room {
  final String id;
  final String assetId;
  final String name;
  final String? panoramaPath;
  final String? panoramaUrl;

  /// Backend Scene id once the room has been created remotely.
  final String? remoteSceneId;

  /// Upload pipeline state: `null` = not started, `'uploading'` while the
  /// stitch/upload pipeline runs, `'ready'` once the scene exists remotely,
  /// `'failed'` after a terminal stitch/upload failure (see [lastError]).
  /// The room list renders this instead of guessing from [remoteSceneId].
  final String? status;

  /// Human-readable reason when [status] is `'failed'`.
  final String? lastError;

  const Room({
    required this.id,
    required this.assetId,
    required this.name,
    this.panoramaPath,
    this.panoramaUrl,
    this.remoteSceneId,
    this.status,
    this.lastError,
  });

  Room copyWith({
    String? name,
    Object? panoramaPath = _sentinel,
    Object? panoramaUrl = _sentinel,
    Object? remoteSceneId = _sentinel,
    Object? status = _sentinel,
    Object? lastError = _sentinel,
  }) => Room(
    id: id,
    assetId: assetId,
    name: name ?? this.name,
    panoramaPath: identical(panoramaPath, _sentinel)
        ? this.panoramaPath
        : panoramaPath as String?,
    panoramaUrl: identical(panoramaUrl, _sentinel)
        ? this.panoramaUrl
        : panoramaUrl as String?,
    remoteSceneId: identical(remoteSceneId, _sentinel)
        ? this.remoteSceneId
        : remoteSceneId as String?,
    status: identical(status, _sentinel) ? this.status : status as String?,
    lastError: identical(lastError, _sentinel)
        ? this.lastError
        : lastError as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'assetId': assetId,
    'name': name,
    'panoramaPath': panoramaPath,
    'panoramaUrl': panoramaUrl,
    'remoteSceneId': remoteSceneId,
    'status': status,
    'lastError': lastError,
  };

  /// Strict like [ScanAsset.fromJson]: a record with no id or asset id throws
  /// [FormatException] and is quarantined by the repository. A stored
  /// `hotspots` key from an older build is ignored.
  factory Room.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final assetId = json['assetId'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('room: id is missing');
    }
    if (assetId is! String || assetId.isEmpty) {
      throw const FormatException('room: assetId is missing');
    }
    return Room(
      id: id,
      assetId: assetId,
      name: json['name'] as String? ?? 'Room',
      panoramaPath: json['panoramaPath'] as String?,
      panoramaUrl: json['panoramaUrl'] as String?,
      remoteSceneId: json['remoteSceneId'] as String?,
      status: json['status'] as String?,
      lastError: json['lastError'] as String?,
    );
  }
}

class ShareLink {
  final String code;
  final String assetId;
  final DateTime createdAt;

  const ShareLink({
    required this.code,
    required this.assetId,
    required this.createdAt,
  });

  /// Public viewer URL, e.g. https://api.360ghar.com/v/abc12 (OG page that
  /// redirects to the web viewer). Built from the tour's `short_code`; the
  /// backend sends no `share_url`.
  String get url => '${Env.apiRoot}/v/$code';

  Map<String, dynamic> toJson() => {
    'code': code,
    'assetId': assetId,
    'createdAt': createdAt.toIso8601String(),
  };

  factory ShareLink.fromJson(Map<String, dynamic> json) => ShareLink(
    code: json['code'] as String,
    assetId: json['assetId'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
  );
}

/// What the analytics screen shows for one tour.
class ViewAnalytics {
  final String tourId;
  final int views;
  final int totalSeconds;

  /// Clicks on hotspots inside the tour, summed over all hotspots. The backend
  /// has no "showing request" event: this is a click count and is labelled so.
  final int hotspotClicks;

  const ViewAnalytics({
    required this.tourId,
    this.views = 0,
    this.totalSeconds = 0,
    this.hotspotClicks = 0,
  });
}
