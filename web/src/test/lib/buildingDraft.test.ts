import { expect, it } from 'vitest';
import {
  buildingRequest,
  readOutline,
  traceMetres,
  validPin,
  validFloors,
} from '@/lib/buildingDraft';

it('keeps ground, negative coordinates and a closed manual outline in metres', () => {
  const data = new FormData();
  for (const [key, value] of Object.entries({ lat: '0', lng: '-77', floors: '7', unit: '1' }))
    data.set(key, value);
  expect(() => buildingRequest(data)).toThrow(/explicitly choose/);
  data.set('outlineSource', 'osm');
  expect(buildingRequest(data)).toStrictEqual({
    kind: 'massing',
    lat: 0,
    lng: -77,
    floors: 7,
    unit_floor: 0,
  });
  data.set('footprint', '-2, 1\n5 1\n5,7\n-2,1');
  expect(() => buildingRequest(data)).toThrow(/one outline/);
  data.set('outlineSource', 'manual');
  expect(buildingRequest(data).footprint).toEqual([
    [-2, 1],
    [5, 1],
    [5, 7],
    [-2, 1],
  ]);
  // Existing pending builds must still have the same receipt on retry.
  expect(JSON.stringify(buildingRequest(data))).toBe(
    JSON.stringify({
      kind: 'massing',
      floors: 7,
      unit_floor: 0,
      lat: 0,
      lng: -77,
      footprint: [
        [-2, 1],
        [5, 1],
        [5, 7],
        [-2, 1],
      ],
    })
  );
  data.set('lat', '');
  expect(() => buildingRequest(data)).toThrow(/latitude/);
});

it('rejects malformed, degenerate or self-intersecting footprints before charging', () => {
  for (const text of [
    '1,\n1,5\n0,5',
    '0,0\n0,1\nNaN,1',
    '0,0\n0,1\n2,1\n0,1',
    '0,0\n9,4\n0,3\n9,0',
    '0,0\n0,0.01\n1,0',
    '0,0\n1000.1,0\n20,10',
    Array.from({ length: 151 }, (_, i) => i + ',1').join('\n'),
  ])
    expect(() => readOutline(text)).toThrow();
});

it('uses the declared width for both axes relative to the pin and never invents a scale', () => {
  expect(
    traceMetres(
      [
        [45, 50],
        [0, 70],
        [90, 10],
      ],
      90,
      20
    )
  ).toEqual([
    [-10, 4.444],
    [10, -8.889],
  ]);
  expect(
    traceMetres(
      [
        [0, 0],
        [3, 3],
      ],
      100,
      0
    )
  ).toEqual([]);
  expect(validPin(0, -180)).toBe(true);
  expect(validPin(null, 77)).toBe(false);
  expect(validPin(86, 77)).toBe(false);
  expect(validPin(NaN, 0)).toBe(false);
  expect(validFloors(0)).toBe(false);
  expect(validFloors(1.5)).toBe(false);
  expect(validFloors(201)).toBe(false);
});
