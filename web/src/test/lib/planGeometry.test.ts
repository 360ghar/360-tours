import * as fc from 'fast-check';
import { expect, it } from 'vitest';
import {
  planViewBox,
  northPlanBearing,
  normalizeDeg,
  planToSvg,
} from '@/lib/planGeometry';
it('maps positive plan z up', () => {
  expect(planToSvg({ x: 1, z: 2 })).toEqual({ x: 1, y: -2 });
});
it('uses negative plan heading for north and normalizes a full turn', () => {
  expect(northPlanBearing(null)).toBeNull();
  expect(northPlanBearing(undefined)).toBeNull();
  expect(northPlanBearing(0)).toBe(0);
  expect(northPlanBearing(90)).toBe(270);
  expect(northPlanBearing(359)).toBe(1);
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

it('turns a heading into a bearing that cancels it, for any heading', async () => {
  await fc.assert(
    fc.property(fc.double({ min: -1e4, max: 1e4, noNaN: true }), heading => {
      const bearing = northPlanBearing(heading)!;
      expect(bearing).toBeGreaterThanOrEqual(0);
      expect(bearing).toBeLessThan(360);
      const turns = (heading + bearing) / 360;
      expect(turns).toBeCloseTo(Math.round(turns), 8);
    })
  );
});

it('keeps every corner inside the view box', async () => {
  const metre = fc.double({ min: -1000, max: 1000, noNaN: true });
  await fc.assert(
    fc.property(fc.array(fc.record({ x: metre, z: metre }), { maxLength: 12 }), points => {
      const [x, y, width, height] = planViewBox(points).split(' ').map(Number);
      expect(Math.min(width, height)).toBeGreaterThanOrEqual(6);
      for (const p of points.map(planToSvg)) {
        expect(p.x).toBeGreaterThan(x);
        expect(p.x).toBeLessThan(x + width);
        expect(p.y).toBeGreaterThan(y);
        expect(p.y).toBeLessThan(y + height);
      }
    })
  );
});
