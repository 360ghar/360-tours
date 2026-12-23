import 'dart:io';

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
