import 'dart:convert';
import 'dart:io';

/// A native export may contain a useful USDZ and wall measurements but no
/// floor polygon. Reject incomplete inputs locally before creating a draft.
/// The backend still validates polygon intersections, area and opening bounds.
Future<bool> supportsRoomPlanBuild(File source, {bool captured = false}) async {
  try {
    if (await source.length() > 16 << 20) return false;
    return hasRoomPlanGeometry(
      jsonDecode(await source.readAsString()),
      captured: captured,
    );
  } on FileSystemException {
    return false;
  } on FormatException {
    return false;
  }
}

bool _vector(Object? value, int length) =>
    value is List &&
    value.length == length &&
    value.every((v) => v is num && v.isFinite);

List<num>? _matrix(Object? value) {
  if (value is! List) return null;
  if (value.length == 4 && value.every((c) => _vector(c, 4))) {
    return [for (final c in value) ...(c as List).cast<num>()];
  }
  return _vector(value, 16) ? value.cast<num>() : null;
}

bool _dimensions(Object? value) =>
    value is List && _vector(value, 3) && value[0] > 0 && value[1] > 0;

bool _unique(Object? id, Set<String> ids) =>
    id is String && id.isNotEmpty && id.length <= 64 && ids.add(id);

bool _length(Object? value, {bool positive = false, num maximum = 1000}) =>
    value is num &&
    value.isFinite &&
    (positive ? value > 0 : value >= 0) &&
    value <= maximum;

bool _point(Object? value) =>
    _vector(value, 2) &&
    (value as List).every((coordinate) => (coordinate as num).abs() <= 1000);

bool _metricOpening(Map opening) =>
    const {'door', 'window', 'opening'}.contains(opening['kind']) &&
    _length(opening['offset_m']) &&
    _length(opening['width_m'], positive: true) &&
    (opening['height_m'] == null ||
        _length(opening['height_m'], positive: true)) &&
    (opening['sill_m'] == null || _length(opening['sill_m']));

bool _floor(Object? corners, List<num>? matrix) {
  if (corners is! List || corners.length < 3 || corners.length > 500) {
    return false;
  }
  final points = <(double, double)>[];
  for (final p in corners) {
    if (matrix == null ? !_point(p) : !_vector(p, 3)) return false;
    final v = (p as List).cast<num>();
    // CapturedRoom matrices are column-major. Project into the same XZ
    // plane as the server, including for floors expressed in local XY.
    double coordinate(int i) => matrix == null
        ? v[i].toDouble()
        : (matrix[12 + i] +
                  matrix[i] * v[0] +
                  matrix[4 + i] * v[1] +
                  matrix[8 + i] * v[2])
              .toDouble();
    final point = (coordinate(0), coordinate(matrix == null ? 1 : 2));
    if (!point.$1.isFinite || !point.$2.isFinite) return false;
    points.add(point);
  }
  if (points.last == points.first) points.removeLast();
  if (points.length > 500 || points.toSet().length != points.length) {
    return false;
  }
  double twiceArea = 0;
  var previous = points.last;
  for (final p in points) {
    twiceArea += previous.$1 * p.$2 - p.$1 * previous.$2;
    previous = p;
  }
  return twiceArea.isFinite && twiceArea.abs() >= 0.2;
}

bool hasRoomPlanGeometry(Object? data, {bool captured = false}) {
  if (data is! Map) return false;
  final metric = data['schema'] == 'tours360.plan-model/1';
  if (metric && (captured || data['units'] != 'm')) return false;
  final walls = data['walls'];
  final floors = data[metric ? 'rooms' : 'floors'];
  if (walls is! List ||
      walls.isEmpty ||
      walls.length > 500 ||
      floors is! List ||
      floors.isEmpty ||
      floors.length > 60) {
    return false;
  }
  final key = metric ? 'id' : 'identifier';
  final wallIds = <String>{};
  for (final wall in walls) {
    if (wall is! Map || !_unique(wall[key], wallIds)) return false;
    if (metric) {
      if (!_point(wall['a']) ||
          !_point(wall['b']) ||
          !_length(wall['thickness_m'], positive: true, maximum: 5)) {
        return false;
      }
    } else {
      if (!_dimensions(wall['dimensions']) ||
          _matrix(wall['transform']) == null) {
        return false;
      }
    }
  }
  final roomIds = <String>{};
  for (final room in floors) {
    if (room is! Map || !_unique(room[key], roomIds)) return false;
    final matrix = metric ? null : _matrix(room['transform']);
    if (!metric && matrix == null) return false;
    if (!_floor(room[metric ? 'polygon' : 'polygonCorners'], matrix)) {
      return false;
    }
  }
  final ids = <String>{};
  for (final field in [
    if (!metric) ...['doors', 'windows'],
    'openings',
  ]) {
    if (!data.containsKey(field)) continue;
    final entries = data[field];
    if (entries is! List || ids.length + entries.length > 300) return false;
    for (final opening in entries) {
      if (opening is! Map ||
          !_unique(opening[key], ids) ||
          !wallIds.contains(opening[metric ? 'wall_id' : 'parentIdentifier'])) {
        return false;
      }
      if (metric && !_metricOpening(opening)) return false;
      if (!metric &&
          (!_dimensions(opening['dimensions']) ||
              _matrix(opening['transform']) == null)) {
        return false;
      }
    }
  }
  return true;
}
