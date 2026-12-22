import { expect, it } from 'vitest';
import { partialPanoData, isFullAspect, coversSeam } from '@/lib/partialPano';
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
  expect(isFullAspect(4096, 2048)).toBe(true);
  expect(isFullAspect(0, 0)).toBe(false);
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
