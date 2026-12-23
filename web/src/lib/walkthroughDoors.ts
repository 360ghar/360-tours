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
// Membership can only change where the segment crosses a boundary. Split
// at every edge intersection, including vertices and collinear overlaps.
function staysInside(w: Wall, polygon: Pair[]): boolean {
  if (!inside(point(w.a), polygon) || !inside(point(w.b), polygon)) return false;
  const cuts = [0, 1];
  const dx = w.b[0] - w.a[0], dz = w.b[1] - w.a[1];
  for (let i = 0; i < polygon.length; i++) {
    const p = polygon[i], q = polygon[(i + 1) % polygon.length];
    const ex = q[0] - p[0], ez = q[1] - p[1];
    const px = p[0] - w.a[0], pz = p[1] - w.a[1];
    const cross = dx * ez - dz * ex;
    if (Math.abs(cross) < 1e-10) {
      if (Math.abs(px * dz - pz * dx) < 1e-10) cuts.push(projection(w, p), projection(w, q));
      continue;
    }
    const t = (px * ez - pz * ex) / cross;
    const u = (px * dz - pz * dx) / cross;
    if (t > 0 && t < 1 && u >= 0 && u <= 1) cuts.push(t);
  }
  cuts.sort((a, b) => a - b);
  return cuts.every((t, i) => !i || inside(point(at(w, (cuts[i - 1] + t) / 2)), polygon));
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
      !plan.rooms?.some(r => staysInside(wall, r.polygon)) ||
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
