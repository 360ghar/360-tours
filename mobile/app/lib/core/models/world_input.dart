import 'dart:math' as math;

import 'wire_object.dart';

class WorldInput {
  const WorldInput._(this.mode, this.fields);
  final String mode;
  final WireObject fields;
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
    return WorldInput._('video', {
      'kind': mode == 'drone' ? 'exterior' : 'splat',
      'video_mode': mode,
      'duration_s': seconds,
      if (mode == 'drone') ...{'lat': lat, 'lng': lng},
      if (poses.isNotEmpty) 'poses': poses,
    });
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
