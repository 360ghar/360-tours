import * as fc from 'fast-check';
import { expect, it } from 'vitest';
import { unitCopy } from '@/lib/unitCopy';
import { planArea } from '@/lib/tourBuild';
import { makePlanModel } from '../fixtures';

const metre = fc.double({ min: -1000, max: 1000, noNaN: true });
const point = fc.tuple(metre, metre);

it('mirrors a floor inside its own bounds, and a second mirror restores it', async () => {
  const north = fc.option(fc.double({ min: 0, max: 359.9, noNaN: true }));
  const rooms = fc.array(fc.array(point, { minLength: 3, maxLength: 6 }), { minLength: 1, maxLength: 3 });
  await fc.assert(
    fc.property(rooms, north, (polygons, north_deg) => {
      const xs = polygons.flat().map(([x]) => x);
      const left = Math.min(...xs);
      const right = Math.max(...xs);
      fc.pre(left < right);
      const model = makePlanModel({ verified: true });
      const plan = {
        ...model.plan,
        north_deg,
        walls: [],
        openings: [],
        furniture: [],
        rooms: polygons.map((polygon, i) => ({ id: `r${i}`, name: 'Room', polygon })),
      } as unknown as typeof model.plan;
      const once = unitCopy({ ...model, plan }, true);
      const twice = unitCopy({ ...model, plan: once.plan as typeof model.plan }, true);
      once.plan.rooms!.forEach((room, r) => {
        for (const [x] of room.polygon) {
          expect(x).toBeGreaterThanOrEqual(left);
          expect(x).toBeLessThanOrEqual(right);
        }
        expect(planArea(room.polygon)).toBeCloseTo(planArea(polygons[r]), 5);
        twice.plan.rooms![r].polygon.forEach(([x, z], i) => {
          expect(x).toBeCloseTo(polygons[r][i][0], 8);
          expect(z).toBe(polygons[r][i][1]);
        });
      });
      if (north_deg === null) expect(twice.plan.north_deg).toBeNull();
      else expect(twice.plan.north_deg).toBeCloseTo(north_deg, 8);
    })
  );
});
