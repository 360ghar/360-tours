import 'capture_mode.dart';
import 'guided_plan.dart';

/// Progress record of one guided capture, kept in `CaptureSessionStore`
/// under id `active_guided` and written after each accepted frame. The
/// frames, previews and `session.json` live in [sessionDir].
///
/// [fromJson] returns null for a record it cannot trust: a missing or
/// unknown [mode], a version other than [currentVersion], no [sessionDir]
/// or [plan], or any field of the wrong type. It never falls back to a
/// default mode (ExecPlan `ws1-m1-1-capture-ux.md`, Decision Log "record").
class GuidedSessionRecord {
  const GuidedSessionRecord({
    required this.sessionId,
    required this.sessionDir,
    required this.mode,
    required this.createdAt,
    required this.plan,
    this.frameByTarget = const {},
    this.lowQualityTargets = const {},
    this.skippedTargets = const {},
    this.nextFrameIndex = 0,
    this.yawOriginRawDeg,
    this.pivotAnchor,
    this.intoAssetId,
    this.propertyId,
    this.ownerId,
  });

  static const int currentVersion = 1;

  int get version => currentVersion;
  final String sessionId;

  /// Absolute path of the session folder (`<docs>/captures/<epochMs>`).
  final String sessionDir;
  final CaptureMode mode;
  final DateTime createdAt;
  final GuidedPlan plan;

  /// Target index → frame index (the file sequence number of
  /// `frames/%04d.jpg`). Indices can have gaps after a re-shoot.
  final Map<int, int> frameByTarget;

  /// Targets whose frame was accepted through the quality hysteresis.
  final Set<int> lowQualityTargets;
  final Set<int> skippedTargets;

  /// The file sequence number of the next shot.
  final int nextFrameIndex;

  /// Raw yaw of the session's yaw origin (first pose with |pitch| < 60°),
  /// degrees; null before the first such pose.
  final double? yawOriginRawDeg;

  /// Pivot anchor P0 in metres (Precise); null before it is set.
  final List<double>? pivotAnchor;

  /// Set when the capture is a new room of this local asset.
  final String? intoAssetId;

  /// Backend property to link a new tour to.
  final int? propertyId;

  /// The account that started the capture. The record is device-wide; the
  /// account purge deletes it only for this owner. Null in a record of an
  /// older build.
  final String? ownerId;

  GuidedSessionRecord copyWith({
    Map<int, int>? frameByTarget,
    Set<int>? lowQualityTargets,
    Set<int>? skippedTargets,
    int? nextFrameIndex,
    double? yawOriginRawDeg,
    List<double>? pivotAnchor,
  }) => GuidedSessionRecord(
    sessionId: sessionId,
    sessionDir: sessionDir,
    mode: mode,
    createdAt: createdAt,
    plan: plan,
    frameByTarget: frameByTarget ?? this.frameByTarget,
    lowQualityTargets: lowQualityTargets ?? this.lowQualityTargets,
    skippedTargets: skippedTargets ?? this.skippedTargets,
    nextFrameIndex: nextFrameIndex ?? this.nextFrameIndex,
    yawOriginRawDeg: yawOriginRawDeg ?? this.yawOriginRawDeg,
    pivotAnchor: pivotAnchor ?? this.pivotAnchor,
    intoAssetId: intoAssetId,
    propertyId: propertyId,
    ownerId: ownerId,
  );

  /// JSON-safe map: map keys are strings, sets are sorted lists. It has no
  /// `id` key (the store adds its own).
  Map<String, Object?> toJson() => {
    'version': version,
    'sessionId': sessionId,
    'sessionDir': sessionDir,
    'mode': mode.wire,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'plan': plan.toJson(),
    'frameByTarget': {
      for (final e in frameByTarget.entries) '${e.key}': e.value,
    },
    'lowQualityTargets': lowQualityTargets.toList()..sort(),
    'skippedTargets': skippedTargets.toList()..sort(),
    'nextFrameIndex': nextFrameIndex,
    'yawOriginRawDeg': yawOriginRawDeg,
    'pivotAnchor': pivotAnchor,
    'intoAssetId': intoAssetId,
    'propertyId': propertyId,
    'ownerId': ownerId,
  };

  /// The record in [j], or null when it cannot be trusted (see the class
  /// comment). Never returns a record with a guessed mode.
  static GuidedSessionRecord? fromJson(Map<String, dynamic> j) {
    if (j['version'] != currentVersion) return null;
    final mode = CaptureMode.fromWire(_asString(j['mode']));
    if (mode == null) return null;
    final sessionId = _asString(j['sessionId']);
    final sessionDir = _asString(j['sessionDir']);
    // A relative folder would resolve against the working directory.
    if (sessionId == null ||
        sessionDir == null ||
        !sessionDir.startsWith('/')) {
      return null;
    }
    final createdAtText = _asString(j['createdAt']);
    final createdAt = createdAtText == null
        ? null
        : DateTime.tryParse(createdAtText);
    if (createdAt == null) return null;

    final planJson = j['plan'];
    if (planJson is! Map) return null;
    final GuidedPlan plan;
    try {
      plan = GuidedPlan.fromJson(Map<String, dynamic>.from(planJson));
    } on FormatException {
      return null;
    }

    final frameByTargetJson = j['frameByTarget'];
    if (frameByTargetJson is! Map) return null;
    final frameByTarget = <int, int>{};
    for (final e in frameByTargetJson.entries) {
      final target = int.tryParse('${e.key}');
      final frame = e.value;
      if (target == null || frame is! int) return null;
      frameByTarget[target] = frame;
    }
    final lowQuality = _intSet(j['lowQualityTargets']);
    final skipped = _intSet(j['skippedTargets']);
    final next = j['nextFrameIndex'];
    if (lowQuality == null || skipped == null || next is! int) return null;

    final yawOrigin = j['yawOriginRawDeg'];
    if (yawOrigin != null && yawOrigin is! num) return null;
    final anchorJson = j['pivotAnchor'];
    List<double>? anchor;
    if (anchorJson != null) {
      if (anchorJson is! List ||
          anchorJson.length != 3 ||
          anchorJson.any((v) => v is! num)) {
        return null;
      }
      anchor = [for (final v in anchorJson) (v as num).toDouble()];
    }
    final intoAssetId = j['intoAssetId'];
    final propertyId = j['propertyId'];
    final ownerId = j['ownerId'];
    if (intoAssetId != null && intoAssetId is! String) return null;
    if (propertyId != null && propertyId is! int) return null;
    if (ownerId != null && ownerId is! String) return null;

    return GuidedSessionRecord(
      sessionId: sessionId,
      sessionDir: sessionDir,
      mode: mode,
      createdAt: createdAt,
      plan: plan,
      frameByTarget: frameByTarget,
      lowQualityTargets: lowQuality,
      skippedTargets: skipped,
      nextFrameIndex: next,
      yawOriginRawDeg: (yawOrigin as num?)?.toDouble(),
      pivotAnchor: anchor,
      intoAssetId: intoAssetId as String?,
      propertyId: propertyId as int?,
      ownerId: ownerId as String?,
    );
  }
}

String? _asString(Object? v) => v is String ? v : null;

Set<int>? _intSet(Object? v) {
  if (v is! List) return null;
  if (v.any((e) => e is! int)) return null;
  return {for (final e in v) e as int};
}
