import * as fc from 'fast-check';
import { expect, it } from 'vitest';
import {
  degreesToViewerPosition,
  normalizeYaw,
  viewerPositionToDegrees,
} from '@/utils/coordinates';

const angle = fc.double({ min: -1e4, max: 1e4, noNaN: true });

it('normalizes any yaw into -180 to 180 without changing the direction', async () => {
  await fc.assert(
    fc.property(angle, yaw => {
      const result = normalizeYaw(yaw);
      expect(Math.abs(result)).toBeLessThanOrEqual(180);
      const turns = (yaw - result) / 360;
      expect(turns).toBeCloseTo(Math.round(turns), 8);
    })
  );
});

it('returns an API position unchanged after a trip through the viewer', async () => {
  await fc.assert(
    fc.property(
      fc.double({ min: -179.9, max: 179.9, noNaN: true }),
      fc.double({ min: -90, max: 90, noNaN: true }),
      fc.integer({ min: -3, max: 3 }),
      (yaw, pitch, turns) => {
        const viewer = degreesToViewerPosition({ yaw, pitch });
        const back = viewerPositionToDegrees({ ...viewer, yaw: viewer.yaw + turns * 2 * Math.PI });
        expect(back.yaw).toBeCloseTo(yaw, 8);
        expect(back.pitch).toBeCloseTo(pitch, 8);
      }
    )
  );
});
