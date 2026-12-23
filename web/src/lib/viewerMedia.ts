import { getMedia } from '@/lib/previewMedia';
import type { PublicScene, PublicTour } from '@/types';
import { normalizeYaw } from '@/utils/coordinates';
type Coverage = NonNullable<PublicScene['assets']>['coverage'];
export function sceneLabel(
  scene: Pick<PublicScene, 'provenance'> & { verified_capture?: boolean }
) {
  switch (scene.provenance) {
    case 'ai_edited':
      return 'AI edited';
    case 'rendered_from_plan':
      return 'AI visualisation — artist’s impression';
    case 'ai_generated':
      return 'AI visualisation';
    default:
      return scene.verified_capture === true ? 'Verified capture' : null;
  }
}
export function tilePanorama(scene: PublicScene) {
  const tiles = scene.assets?.tiles;
  if (
    !tiles?.levels?.length ||
    scene.assets?.coverage ||
    !tiles.base_url ||
    /[?#]/.test(tiles.base_url)
  )
    return null;
  const base = tiles.base_url.replace(/\/$/, '');
  const levels = tiles.levels.map(({ width, cols, rows }) => ({ width, cols, rows }));
  if (
    levels.some(
      ({ width, cols, rows }, i) =>
        !Number.isInteger(cols) ||
        cols < 2 ||
        cols > 64 ||
        (cols & (cols - 1)) !== 0 ||
        rows !== cols / 2 ||
        width !== cols * (tiles.tile_size ?? 512) ||
        (i > 0 && width <= levels[i - 1].width)
    )
  )
    return null;
  return {
    baseUrl: scene.assets?.web?.url || scene.image_url,
    levels,
    tileUrl(col: number, row: number, level: number) {
      const size = levels[level];
      return size &&
        Number.isInteger(row) &&
        Number.isInteger(col) &&
        col >= 0 &&
        row >= 0 &&
        col < size.cols &&
        row < size.rows
        ? base + '/' + level + '/' + col + '_' + row + '.jpg'
        : null;
    },
  };
}
export interface DepthMap {
  width: number;
  height: number;
  data: Uint16Array;
  mask?: Uint8Array;
  maskWidth?: number;
  maskHeight?: number;
}
export interface Point3 {
  x: number;
  y: number;
  z: number;
}
export function measurementPoint(
  map: DepthMap,
  ray: { yaw: number; pitch: number },
  crop?: Coverage
): Point3 | null {
  let yaw = normalizeYaw(ray.yaw);
  const pitch = ray.pitch;
  if (yaw === 180) yaw = -180;
  const min = crop?.yaw_min_deg ?? -180;
  const max = crop?.yaw_max_deg ?? 180;
  const top = crop?.pitch_max_deg ?? 90;
  const bottom = crop?.pitch_min_deg ?? -90;
  if (yaw < min) yaw += 360;
  const u = (yaw - min) / (max - min),
    v = (top - pitch) / (top - bottom);
  if (!(u >= 0 && u < 1 && v >= 0 && v <= 1)) return null;
  const offset = (width: number, height: number) =>
    Math.floor(u * width) + Math.min(height - 1, Math.floor(v * height)) * width;
  if (map.mask?.[offset(map.maskWidth ?? map.width, map.maskHeight ?? map.height)]) return null;
  const radius = map.data[offset(map.width, map.height)] / 1000;
  if (!radius) return null;
  const a = (yaw * Math.PI) / 180,
    b = (pitch * Math.PI) / 180;
  return {
    x: radius * Math.cos(b) * Math.sin(a),
    y: radius * Math.sin(b),
    z: radius * Math.cos(b) * Math.cos(a),
  };
}
export const distance = (a: Point3, b: Point3) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);
export async function loadDepth(
  url: string,
  mask: string | null | undefined,
  signal: AbortSignal
): Promise<DepthMap> {
  const { decode } = await import('fast-png');
  async function load(src: string, depth: number) {
    const response = await getMedia(src, signal);
    if (!response.ok) throw Error('Map unavailable');
    const bytes = await response.arrayBuffer();
    const header = new DataView(bytes);
    if (
      bytes.byteLength > 12 * 1024 * 1024 ||
      header.getUint32(16) > 4096 ||
      header.getUint32(20) > 2048 ||
      header.getUint8(24) !== depth ||
      header.getUint8(25) !== 0
    )
      throw Error('Invalid map');
    signal.throwIfAborted();
    return decode(bytes);
  }
  const [image, fill] = await Promise.all([load(url, 16), mask ? load(mask, 8) : null]);
  if (!(image.data instanceof Uint16Array) || image.channels !== 1 || (fill && fill.channels !== 1))
    throw Error('Invalid depth');
  return {
    width: image.width,
    height: image.height,
    data: image.data,
    mask: fill ? new Uint8Array(fill.data) : undefined,
    maskWidth: fill?.width,
    maskHeight: fill?.height,
  };
}

export function readyWorlds(tour: Pick<PublicTour, 'worlds'>) {
  return (tour.worlds ?? []).filter(
    w => w.status === 'ready' && w.url?.trim() && ['glb', 'spz', 'rad', 'sog'].includes(w.format)
  );
}

// Public variants must be siblings of the released panorama. Never let a
// stale selection turn an owner preview, original or retired URL into a request.
export function releasedRoom(
  scene: PublicScene,
  tour: string,
  generation?: string | null
): PublicScene {
  const variants = scene.assets?.variants;
  if (!variants?.length) return scene;
  const base = scene.image_url.slice(0, scene.image_url.lastIndexOf('/') + 1);
  const current =
    !!generation &&
    scene.tour_id === tour &&
    base.endsWith('/api/v1/public/tours/' + tour + '/media/' + generation + '/');
  return {
    ...scene,
    assets: {
      ...scene.assets,
      variants: current
        ? variants.filter(
            v => v.url.startsWith(base) && /^[a-f0-9]{32}$/.test(v.url.slice(base.length))
          )
        : [],
    },
  };
}
