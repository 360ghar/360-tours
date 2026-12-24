import type { PlanModelResponse } from '@/types';
import type { components } from '@/lib/api/schema.gen';
import { normalizeDeg } from '@/lib/planGeometry';

type Pair = [number, number];

/** Build a new, unverified floor. Source tour, scan and media references stay behind. */
export function unitCopy(
  model: PlanModelResponse,
  mirror: boolean
): components['schemas']['PlanModelPut'] {
  if (!model.verified || model.floor_index !== 0)
    throw Error('Confirm the first floor plan before creating a unit.');
  const p = model.plan;
  let left = Infinity,
    right = -Infinity;
  function include([x]: Pair) {
    left = Math.min(left, x);
    right = Math.max(right, x);
  }
  if (mirror) {
    for (const room of p.rooms ?? []) room.polygon.forEach(include);
    for (const wall of p.walls ?? []) {
      include(wall.a);
      include(wall.b);
    }
    if (!Number.isFinite(left + right) || left >= right)
      throw Error('A mirrored unit needs a floor with a measurable width.');
  }
  function horizontal(x: number) {
    if (!mirror) return x;
    // Subtract from the nearer edge to keep both endpoints exact at the ±1000 m limit.
    const fromLeft = x - left,
      fromRight = right - x;
    return fromLeft <= fromRight ? right - fromLeft : left + fromRight;
  }
  const point = ([x, z]: Pair): Pair => [horizontal(x), z];
  const bearing = (value: number) => (mirror ? normalizeDeg(-value) : value);

  return {
    source: model.source,
    floor_index: 0,
    expected_updated_at: null,
    plan: {
      schema: p.schema,
      units: p.units,
      ceiling_height_m: p.ceiling_height_m,
      declared_carpet_area_m2: p.declared_carpet_area_m2,
      north_deg: p.north_deg == null ? p.north_deg : bearing(p.north_deg),
      // Endpoints keep their labels. Distances from A and opening widths are unchanged.
      walls: p.walls?.map(({ id, a, b, thickness_m }) => ({
        id,
        a: point(a),
        b: point(b),
        thickness_m,
      })),
      openings: p.openings?.map(({ id, wall_id, kind, offset_m, width_m, height_m, sill_m }) => ({
        id,
        wall_id,
        kind,
        offset_m,
        width_m,
        height_m,
        sill_m,
      })),
      rooms: p.rooms?.map(({ id, name, room_type, area_m2, polygon }) => {
        const ring = polygon.map(point);
        // Reflection reverses winding. Preserve the original winding, including closed rings.
        return { id, name, room_type, area_m2, polygon: mirror ? ring.reverse() : ring };
      }),
      furniture:
        p.furniture?.map(({ id, room_id, kind, x, z, yaw_deg, width_m, depth_m, height_m }) => ({
          id,
          room_id,
          kind,
          x: horizontal(x),
          z,
          yaw_deg: yaw_deg == null ? yaw_deg : bearing(yaw_deg),
          width_m,
          depth_m,
          height_m,
        })) ?? p.furniture,
    },
  };
}
