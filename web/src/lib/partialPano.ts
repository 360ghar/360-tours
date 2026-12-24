import type { components } from '@/lib/api/schema.gen';
type Coverage = components['schemas']['PanoCoverage'];
export type PanoCoverageLike = Omit<Coverage, 'estimated'> & { estimated?: boolean };
export interface PanoDataLike {
  fullWidth: number;
  fullHeight: number;
  croppedWidth: number;
  croppedHeight: number;
  croppedX: number;
  croppedY: number;
}
export function isFullAspect(width: number, height: number): boolean {
  return height > 0 && Math.abs(width - 2 * height) <= 0.02 * height;
}
export function coversSeam(c: PanoCoverageLike): boolean {
  return c.yaw_max_deg > 180;
}
export function partialPanoData(c: PanoCoverageLike, w: number, h: number): PanoDataLike | null {
  const span = c.yaw_max_deg - c.yaw_min_deg;
  if (
    ![w, h, span, c.pitch_max_deg, c.pitch_min_deg, c.yaw_min_deg].every(Number.isFinite) ||
    Math.min(w, h, span) <= 0 ||
    coversSeam(c) ||
    c.yaw_min_deg < -180 ||
    c.pitch_max_deg > 90 ||
    c.pitch_min_deg < -90 ||
    c.pitch_max_deg <= c.pitch_min_deg
  )
    return null;
  // Scale the crop and its offset as a single equirectangular image.
  // Do not apply poseHeading. The saved yaw of a hotspot is texture-relative.
  const fullHeight = Math.max(Math.round((w * 180) / span), Math.ceil(w / 2), h);
  const fullWidth = 2 * fullHeight;
  if (!Number.isSafeInteger(fullWidth)) return null;
  return {
    fullWidth,
    fullHeight,
    croppedWidth: w,
    croppedHeight: h,
    croppedX: Math.min(
      fullWidth - w,
      Math.max(0, Math.round(((c.yaw_min_deg + 180) * fullWidth) / 360))
    ),
    croppedY: Math.min(
      fullHeight - h,
      Math.max(0, Math.round(((90 - c.pitch_max_deg) * fullHeight) / 180))
    ),
  };
}
