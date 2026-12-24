import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/models/room_plan_input.dart';

import 'support/roomplan.dart';

void main() {
  test('raw RoomPlan uses floor polygons transformed into world XZ', () {
    expect(hasRoomPlanGeometry(nativeRoom, captured: true), isTrue);
    final localFloor = {
      ...nativeFloor,
      'transform': [
        [1, 0, 0, 0],
        [0, 0, 1, 0],
        [0, -1, 0, 0],
        [0, 0, 0, 1],
      ],
      'polygonCorners': [
        [0, 0, 0],
        [3, 0, 0],
        [3, 2, 0],
        [0, 2, 0],
        [0, 0, 0],
      ],
    };
    expect(
      hasRoomPlanGeometry({
        ...nativeRoom,
        'floors': [localFloor],
      }),
      isTrue,
    );
    expect(
      hasRoomPlanGeometry({
        ...nativeRoom,
        'floors': [
          {...localFloor, 'transform': nativeTransform},
        ],
      }),
      isFalse,
    );
  });

  test('preflight rejects missing, malformed or unusable native geometry', () {
    for (final room in [
      null,
      {'walls': nativeRoom['walls']},
      {...nativeRoom, 'floors': []},
      {...nativeRoom, 'walls': []},
      {
        ...nativeRoom,
        'floors': [nativeFloor, nativeFloor],
      },
      {
        ...nativeRoom,
        'floors': [
          {...nativeFloor, 'polygonCorners': []},
        ],
      },
      {
        ...nativeRoom,
        'floors': [
          {
            ...nativeFloor,
            'transform': [1, 2],
          },
        ],
      },
      {
        ...nativeRoom,
        'floors': [
          {
            ...nativeFloor,
            'polygonCorners': [
              [0, 0, 0],
              [0, double.nan, 1],
              [1, 0, 0],
            ],
          },
        ],
      },
      {
        ...nativeRoom,
        'openings': [
          {
            'identifier': 'O',
            'dimensions': [1, 2, 0],
            'transform': nativeTransform,
            'parentIdentifier': 'missing',
          },
        ],
      },
      {
        ...nativeRoom,
        'windows': [
          {
            'identifier': 'X',
            'dimensions': [1, 2, 0],
            'transform': nativeTransform,
          },
        ],
      },
    ]) {
      expect(hasRoomPlanGeometry(room, captured: true), isFalse);
    }
  });

  test('normalized metric imports remain distinct from CapturedRoom', () {
    const metric = {
      'schema': 'tours360.plan-model/1',
      'units': 'm',
      'walls': [
        {
          'id': 'W',
          'a': [0, 0],
          'b': [1, 1],
          'thickness_m': 0.1,
        },
      ],
      'rooms': [
        {
          'id': 'R',
          'polygon': [
            [0, 0],
            [3, 0],
            [0, 4],
          ],
        },
      ],
    };
    expect(hasRoomPlanGeometry(metric), isTrue);
    final wall = (metric['walls'] as List).single as Map;
    for (final thickness in [null, 0, -1, 6, 'bad']) {
      expect(
        hasRoomPlanGeometry({
          ...metric,
          'walls': [
            {...wall, 'thickness_m': thickness},
          ],
        }),
        isFalse,
      );
    }
    const opening = {
      'id': 'D',
      'kind': 'door',
      'wall_id': 'W',
      'width_m': 1,
      'offset_m': 0,
    };
    expect(
      hasRoomPlanGeometry({
        ...metric,
        'openings': [opening],
      }),
      isTrue,
    );
    for (final change in [
      {'kind': 'wrong'},
      {'width_m': null},
      {'offset_m': -1},
      {'height_m': 0},
      {'sill_m': double.nan},
    ]) {
      expect(
        hasRoomPlanGeometry({
          ...metric,
          'openings': [
            {...opening, ...change},
          ],
        }),
        isFalse,
      );
    }
    for (final count in [500, 501]) {
      final points = List.generate(
        count,
        (i) => [
          math.sin(2 * math.pi * i / count),
          math.cos(2 * math.pi * i / count),
        ],
      );
      expect(
        hasRoomPlanGeometry({
          ...metric,
          'rooms': [
            {'id': 'R', 'polygon': points},
          ],
        }),
        count == 500,
      );
    }
    expect(hasRoomPlanGeometry(metric, captured: true), isFalse);
    expect(hasRoomPlanGeometry({...metric, 'units': 'ft'}), isFalse);
  });

  test('invalid JSON cannot create a world', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/room.json');
    expect(await supportsRoomPlanBuild(file), isFalse);
    file.writeAsStringSync('{x');
    expect(await supportsRoomPlanBuild(file), isFalse);
  });
}
