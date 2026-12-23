import 'dart:math' as math;

import 'wire_object.dart';

enum WorldSource {
  mp4('video/mp4', 4 << 30),
  mov('video/quicktime', 4 << 30),
  json('application/json', 16 << 20);

  const WorldSource(this.mime, this.maxBytes);
  final String mime;
  final int maxBytes;

  static List<WorldSource> allowed(String mode, WireObject fields) =>
      switch (mode) {
        'floor_plan' => const [json],
        'video'
            when fields['video_mode'] == 'phone' &&
                !fields.containsKey('poses') =>
          const [mp4, mov],
        'video' => const [mp4],
        _ => const [],
      };
}

class WorldInput {
  const WorldInput._(this.mode, this.fields, {this.insufficientMotion = false});
  final bool insufficientMotion;
  final String mode;
  final WireObject fields;
  List<String> get extensions =>
      WorldSource.allowed(mode, fields).map((s) => s.name).toList();

  WorldSource sourceFor(String name) {
    final lower = name.toLowerCase();
    return WorldSource.allowed(mode, fields).firstWhere(
      (type) => lower.endsWith('.${type.name}'),
      orElse: () => throw const FormatException('Wrong file type'),
    );
  }

  const WorldInput.roomPlan() : this._('floor_plan', const {});

  factory WorldInput.map(int floors, int unitFloor, num lat, num lng) {
    if (floors < 1 ||
        floors > 200 ||
        unitFloor < 0 ||
        unitFloor >= floors ||
        !lat.isFinite ||
        lat.abs() > 85 ||
        !lng.isFinite ||
        lng.abs() > 180) {
      throw const FormatException('Check coordinates and floor range');
    }
    return WorldInput._('map', {
      'kind': 'massing',
      'floors': floors,
      'unit_floor': unitFloor,
      'lat': lat,
      'lng': lng,
    });
  }

  factory WorldInput.video(
    String mode,
    num seconds, {
    num? lat,
    num? lng,
    List<WireObject> poses = const [],
  }) {
    if (!const {'phone', '360', 'drone'}.contains(mode) ||
        !seconds.isFinite ||
        seconds < 2 ||
        seconds > 600 ||
        (mode == 'drone' &&
            (lat == null ||
                lng == null ||
                !lat.isFinite ||
                !lng.isFinite ||
                lat.abs() > 90 ||
                lng.abs() > 180)) ||
        poses.length > 18000 ||
        (poses.isNotEmpty && mode != 'phone')) {
      throw const FormatException('Check video length, type and location');
    }
    // At 2 fps the reconstruction needs at least three camera positions.
    // Recheck native measurements before starting a potentially paid upload.
    num last = -1;
    var moved = false;
    final bounds = _WalkBounds();
    for (final p in poses) {
      final t = p.field<num>('time_s');
      final length = math.sqrt(
        ['qx', 'qy', 'qz', 'qw'].fold<double>(0, (s, k) {
          final v = p.field<num>(k);
          return s + v * v;
        }),
      );
      if (p.length != 8 ||
          !t.isFinite ||
          t < 0 ||
          t <= last ||
          t > seconds ||
          !length.isFinite ||
          (length - 1).abs() > .01 ||
          ['x', 'y', 'z'].any(
            (k) => !p.field<num>(k).isFinite || p.field<num>(k).abs() > 1000,
          )) {
        throw const FormatException('Invalid camera track');
      }
      bounds.add(p, length);
      moved =
          moved ||
          ['x', 'y', 'z'].fold<double>(0, (sum, k) {
                final delta = p.field<num>(k) - poses.first.field<num>(k);
                return sum + delta * delta;
              }) >=
              .01;
      last = t;
    }
    if (poses.isNotEmpty &&
        (poses.length < 3 ||
            !moved ||
            last - poses.first.field<num>('time_s') < 2)) {
      throw const FormatException('Walk forward for at least two seconds');
    }
    return WorldInput._(
      'video',
      {
        'kind': mode == 'drone' ? 'exterior' : 'splat',
        'video_mode': mode,
        'duration_s': seconds,
        if (mode == 'drone') ...{'lat': lat, 'lng': lng},
        if (poses.isNotEmpty) 'poses': poses,
      },
      insufficientMotion:
          poses.isNotEmpty && (poses.length < 4 || bounds.insufficient),
    );
  }
}

class RoomPlanReview {
  const RoomPlanReview(this.version, this.rooms);
  final String version;
  final List<List<(double, double)>> rooms;
  factory RoomPlanReview.read(
    WireObject data,
    String tourId, {
    required bool confirmed,
  }) {
    final version = data.identifier('updated_at');
    final plan = data.field<WireObject>('plan');
    if (data['tour_id'] != tourId ||
        data['floor_index'] != 0 ||
        data['source'] != 'roomplan' ||
        data['verified'] != confirmed ||
        !DateTime.parse(version).isUtc ||
        plan['units'] != 'm') {
      throw const FormatException('Plan changed');
    }
    final rooms = plan.objects('rooms', (r) {
      final points = r.field<List>('polygon');
      if (points.length < 3 || points.length > 500) {
        throw const FormatException('Invalid polygon');
      }
      return points.map((point) {
        if (point is! List ||
            point.length != 2 ||
            point.any(
              (value) =>
                  value is! num || !value.isFinite || value.abs() > 10000,
            )) {
          throw const FormatException('Invalid point');
        }
        return ((point[0] as num).toDouble(), (point[1] as num).toDouble());
      }).toList();
    });
    if (rooms.isEmpty) throw const FormatException('No rooms');
    return RoomPlanReview(version, rooms);
  }

  List<List<List<double>>> get polygons => [
    for (final room in rooms)
      [
        for (final p in room) [p.$1, p.$2],
      ],
  ];
}

/// The worker needs six distinct image pairs (at least four frames), a
/// centre at least 25 cm from the sampled centroid and a 5° turn. A box
/// over *all* poses bounds any subset and its centroid. Deliberately allow
/// borderline clips, since the encoder may drop frames before sampling.
class _WalkBounds {
  final low = List.filled(7, double.infinity);
  final high = List.filled(7, double.negativeInfinity);
  List<double>? reference;

  void add(WireObject pose, double norm) {
    final q = [
      for (final key in ['qx', 'qy', 'qz', 'qw']) pose.field<num>(key) / norm,
    ];
    final first = reference ??= q;
    var dot = 0.0;
    for (var i = 0; i < 4; i++) {
      dot += first[i] * q[i];
    }
    // q and -q represent the same orientation. Use a common hemisphere.
    final point = [
      for (final key in ['x', 'y', 'z']) pose.field<num>(key).toDouble(),
      for (final v in q) dot < 0 ? -v : v,
    ];
    for (var i = 0; i < point.length; i++) {
      low[i] = math.min(low[i], point[i]);
      high[i] = math.max(high[i], point[i]);
    }
  }

  double diagonal(int start, int end) {
    var sum = 0.0;
    for (var i = start; i < end; i++) {
      final d = high[i] - low[i];
      sum += d * d;
    }
    return math.sqrt(sum);
  }

  // A physical turn of angle a separates unit quaternions by 2 sin(a / 4).
  bool get insufficient =>
      diagonal(0, 3) < .25 - 1e-6 ||
      diagonal(3, 7) < 2 * math.sin(5 * math.pi / 720) - 1e-6;
}
