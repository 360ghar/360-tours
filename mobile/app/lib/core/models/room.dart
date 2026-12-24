part of 'models.dart';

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
    final status = json['status'];
    if (status != null &&
        !const {'uploading', 'ready', 'failed'}.contains(status)) {
      throw const FormatException('room: unknown status');
    }
    return Room(
      id: id,
      assetId: assetId,
      name: json['name'] as String? ?? 'Room',
      panoramaPath: json['panoramaPath'] as String?,
      panoramaUrl: json['panoramaUrl'] as String?,
      remoteSceneId: json['remoteSceneId'] as String?,
      status: status as String?,
      lastError: json['lastError'] as String?,
    );
  }
}
