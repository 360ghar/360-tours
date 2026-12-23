import { point, inside } from '@/components/features/walkthrough/layout';
import type { PlanModelResponse } from '@/types';

export type Plan = PlanModelResponse['plan'];
export type Wall = NonNullable<Plan['walls']>[number];
export type Pair = Wall['a'];
const width = 0.9;
export function at(w: Wall, k: number): Pair {
  return [w.a[0] + (w.b[0] - w.a[0]) * k, w.a[1] + (w.b[1] - w.a[1]) * k];
}
export function length(w: Wall) {
  return Math.hypot(w.b[0] - w.a[0], w.b[1] - w.a[1]);
}
export function projection(w: Wall, [x, z]: Pair) {
  return Math.max(
    0,
    Math.min(
      1,
      ((x - w.a[0]) * (w.b[0] - w.a[0]) + (z - w.a[1]) * (w.b[1] - w.a[1])) / length(w) ** 2
    )
  );
}
function intersects(w: Wall, other: Wall) {
  const side = ({ a, b }: Wall, p: Pair) =>
    (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
  const lo = side(w, other.a),
    hi = side(w, other.b);
  if (Math.abs(lo) + Math.abs(hi) < 1e-6) {
    return Math.abs(projection(w, other.a) - projection(w, other.b)) > 1e-6;
  }
  return lo * hi <= 1e-6 && side(other, w.a) * side(other, w.b) < -1e-6;
}
export function addDoor(plan: Plan, wall: Wall, center: number, partition = false): Plan {
  const len = length(wall);
  if (
    !Number.isFinite(center) ||
    len < width + 0.2 ||
    len > 1000 ||
    (plan.ceiling_height_m ?? 3) < 2.1
  )
    throw Error('A door needs a wall at least 1.1 m long and 2.1 m high.');
  const walls = plan.walls ?? [],
    openings = plan.openings ?? [];
  if (openings.length >= 300 || (partition && walls.length >= 500))
    throw Error('This floor has reached its wall or opening limit.');
  if (partition) {
    if (
      !plan.rooms?.some(r =>
        Array.from({ length: 101 }, (_, i) => point(at(wall, i / 100))).every(p =>
          inside(p, r.polygon)
        )
      ) ||
      walls.some(w => intersects(wall, w))
    )
      throw Error('Keep the partition inside one room and clear of other walls.');
  }
  const offset = Math.min(len - width - 0.1, Math.max(0.1, center * len - width / 2));
  if (
    openings.some(
      o =>
        o.wall_id === wall.id &&
        offset < o.offset_m + o.width_m + 0.05 &&
        offset + width + 0.05 > o.offset_m
    )
  )
    throw Error('Leave space between doors and windows.');
  return {
    ...plan,
    walls: partition ? [...walls, wall] : walls,
    openings: [
      ...openings,
      {
        id: crypto.randomUUID(),
        wall_id: wall.id,
        kind: 'door',
        width_m: width,
        offset_m: offset,
        height_m: 2.1,
        sill_m: 0,
      },
    ],
  };
}
