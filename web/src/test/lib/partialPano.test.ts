import * as fc from 'fast-check';
import { expect, it } from 'vitest';
import { partialPanoData, coversSeam } from '@/lib/partialPano';
const crop = { yaw_min_deg: -90, yaw_max_deg: 90, pitch_max_deg: 32.5, pitch_min_deg: -32.5 };
it('places a partial texture on the full sphere without rotating its yaw', () => {
  expect(partialPanoData(crop, 2770, 1000)).toEqual({
    fullWidth: 5540,
    fullHeight: 2770,
    croppedWidth: 2770,
    croppedHeight: 1000,
    croppedX: 1385,
    croppedY: 885,
  });
  expect(partialPanoData({ ...crop, yaw_min_deg: -180, yaw_max_deg: 180 }, 4000, 722)).toEqual({
    fullWidth: 4000,
    fullHeight: 2000,
    croppedWidth: 4000,
    croppedHeight: 722,
    croppedX: 0,
    croppedY: 639,
  });
});
it('keeps coverage for a 2:1 crop, with clamping at the sphere edges', () => {
  expect(
    partialPanoData({ ...crop, pitch_max_deg: 45, pitch_min_deg: -45 }, 4096, 2048)
  ).toMatchObject({ fullWidth: 8192, croppedX: 2048, croppedY: 1024 });
  expect(
    partialPanoData({ ...crop, pitch_max_deg: -44.999, pitch_min_deg: -90 }, 2000, 1001)
  ).toMatchObject({ croppedY: 999 });
});
it('routes seam crops to the padded VR texture and rejects invalid bounds', () => {
  const seam = { ...crop, yaw_min_deg: 100, yaw_max_deg: 260 };
  expect(coversSeam(seam)).toBe(true);
  expect(partialPanoData(seam, 100, 90)).toBeNull();
  expect(partialPanoData({ ...crop, yaw_max_deg: -90 }, 100, 90)).toBeNull();
  expect(partialPanoData(crop, 0, 10)).toBeNull();
  expect(partialPanoData({ ...crop, pitch_max_deg: NaN }, 100, 90)).toBeNull();
});

it('places every accepted crop inside a 2:1 image that is at least as large', async () => {
  const degree = fc.oneof(
    fc.double({ min: -190, max: 190 }),
    fc.constantFrom(-180, -90, 0, 90, 180, Infinity)
  );
  const pixels = fc.oneof(fc.integer({ min: -2, max: 16384 }), fc.constantFrom(1.5, Infinity));
  await fc.assert(
    fc.property(degree, degree, degree, degree, pixels, pixels, (a, b, c, d, w, h) => {
      const coverage = { yaw_min_deg: a, yaw_max_deg: b, pitch_min_deg: c, pitch_max_deg: d };
      const crop = partialPanoData(coverage, w, h);
      const usable =
        a >= -180 && b <= 180 && a < b && c >= -90 && d <= 90 && c < d &&
        w > 0 && h > 0 && Number.isFinite(w + h);
      if (!usable) {
        expect(crop).toBeNull();
        return;
      }
      // Only a sliver whose full image would pass the safe integer range has no crop.
      if (!crop) {
        expect(b - a).toBeLessThan(1e-6);
        return;
      }
      expect(crop.fullWidth).toBe(2 * crop.fullHeight);
      expect(crop.croppedX).toBeGreaterThanOrEqual(0);
      expect(crop.croppedY).toBeGreaterThanOrEqual(0);
      expect(crop.croppedX + w).toBeLessThanOrEqual(crop.fullWidth);
      expect(crop.croppedY + h).toBeLessThanOrEqual(crop.fullHeight);
    }),
    { numRuns: 1000 }
  );
});
