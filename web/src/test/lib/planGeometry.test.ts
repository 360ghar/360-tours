import { expect, it } from 'vitest';
import {
  planBearingDeg,
  planViewBox,
  northPlanBearing,
  tourHeadingFromNorth,
  normalizeDeg,
  svgToPlan,
  planToSvg,
} from '@/lib/planGeometry';
it('maps positive plan z up and compass bearings clockwise', () => {
  const origin = { x: 0, z: 0 };
  for (const [x, z, bearing] of [
    [0, 1, 0],
    [1, 0, 90],
    [0, -1, 180],
    [-1, 0, 270],
  ])
    expect(planBearingDeg(origin, { x, z })).toBe(bearing);
  expect(planToSvg({ x: 1, z: 2 })).toEqual({ x: 1, y: -2 });
  expect(svgToPlan({ x: 1, y: -2 })).toEqual({ x: 1, z: 2 });
});
it('uses negative plan heading for north and normalizes a full turn', () => {
  expect(northPlanBearing(null)).toBeNull();
  expect(northPlanBearing(undefined)).toBeNull();
  expect(northPlanBearing(0)).toBe(0);
  expect(northPlanBearing(90)).toBe(270);
  expect(northPlanBearing(359)).toBe(1);
  expect(tourHeadingFromNorth(270)).toBe(90);
  expect(normalizeDeg(-720)).toBe(0);
});
it('centres the minimum viewport and includes all corners', () => {
  expect(planViewBox([], 1, 6)).toBe('-3 -3 6 6');
  expect(planViewBox([{ x: 2, z: 1 }], 1, 6)).toBe('-1 -4 6 6');
  expect(
    planViewBox(
      [
        { x: 0, z: 10 },
        { x: 12, z: 0 },
      ],
      1,
      6
    )
  ).toBe('-1 -11 14 12');
});
