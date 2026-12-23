import type { PlanModelResponse } from '@/types';

type Model = PlanModelResponse['plan'];
export type Room = NonNullable<Model['rooms']>[number];
export type Opening = NonNullable<Model['openings']>[number];
type Wall = Pick<NonNullable<Model['walls']>[number], 'a' | 'b'> & {
  id?: string | null;
  thickness_m?: number;
};
export type StoredItem = NonNullable<Model['furniture']>[number];
export type WalkPlan = Pick<Model, 'rooms' | 'openings' | 'ceiling_height_m' | 'north_deg'> & {
  walls?: Wall[];
  furniture?: StoredItem[] | null;
};
export interface Furniture {
  id: string;
  room_id: string;
  kind: 'sofa' | 'bed' | 'chair' | 'table' | 'cabinet' | 'counter';
  x: number;
  z: number;
  yaw_deg: number;
  width_m: number;
  height_m: number;
  depth_m: number;
}
export type Point = { x: number; z: number };
export type Box = Point & { angle: number; width: number; depth: number };
export type Gap = Box & { opening: Opening; sill: number; top: number; passable: boolean };
export type Panel = Box & { base: number; top: number };
export type Layout = {
  rooms: Room[];
  barriers: Box[];
  panels: Panel[];
  gaps: Gap[];
  doors: Gap[];
  ceiling: number;
};
const radius = 0.19;
const eps = 1e-6;
export const radians = Math.PI / 180;
export function point(pair: [number, number]): Point {
  return { x: pair[0], z: pair[1] };
}
export function offset(p: Point, angle: number, x: number, z = 0): Point {
  const c = Math.cos(angle),
    s = Math.sin(angle);
  return { x: p.x + c * x - s * z, z: p.z + s * x + c * z };
}
function local(b: Box, p: Point) {
  return offset({ x: 0, z: 0 }, -b.angle, p.x - b.x, p.z - b.z);
}
export function distance(a: Point, b: Point) {
  return Math.hypot(a.x - b.x, a.z - b.z);
}
export function bounds(room: Room) {
  const xs = room.polygon.map(p => p[0]),
    zs = room.polygon.map(p => p[1]);
  const left = Math.min(...xs),
    bottom = Math.min(...zs);
  const width = Math.max(...xs) - left,
    depth = Math.max(...zs) - bottom;
  return { x: left + width / 2, z: bottom + depth / 2, width, depth };
}
export function inside(p: Point, poly: Room['polygon']) {
  let result = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [x, z] = poly[i],
      [a, b] = poly[j];
    const cross = (p.x - x) * (b - z) - (p.z - z) * (a - x);
    if (Math.abs(cross) < eps && (p.x - x) * (p.x - a) <= eps && (p.z - z) * (p.z - b) <= eps)
      return true;
    if (z > p.z !== b > p.z && p.x < x + ((p.z - z) * (a - x)) / (b - z)) result = !result;
  }
  return result;
}
export function roomAt(layout: Layout, p: Point) {
  return layout.rooms.find(r => inside(p, r.polygon));
}
function wallLine(wall: Wall) {
  const a = point(wall.a),
    b = point(wall.b);
  const angle = Math.atan2(b.z - a.z, b.x - a.x),
    length = distance(a, b);
  const line = (start: number, end: number): Box => ({
    ...offset(a, angle, (start + end) / 2),
    angle,
    width: end - start,
    depth: wall.thickness_m ?? 0.1,
  });
  return { line, length };
}
export function prepare(plan: WalkPlan): Layout {
  const ceiling = plan.ceiling_height_m ?? 3;
  const layout: Layout = {
    rooms: (plan.rooms ?? []).filter(
      r => r.polygon.length >= 3 && r.polygon.every(p => p.every(Number.isFinite))
    ),
    panels: [],
    gaps: [],
    doors: [],
    barriers: [],
    ceiling,
  };
  const openings = new Map<string, Opening[]>();
  for (const op of plan.openings ?? []) {
    const row = openings.get(op.wall_id) ?? [];
    row.push(op);
    openings.set(op.wall_id, row);
  }
  for (const wall of plan.walls ?? []) {
    const { line, length } = wallLine(wall);
    if (!(length > eps && (wall.thickness_m ?? 0.1) > 0)) continue;
    let start = 0;
    const fill = (end: number) => {
      if (end - start <= eps) return;
      const slab = line(start, end);
      layout.panels.push({ ...slab, base: 0, top: ceiling });
      layout.barriers.push(slab);
    };
    for (const op of (openings.get(wall.id ?? '') ?? []).sort((a, b) => a.offset_m - b.offset_m)) {
      const end = op.offset_m + op.width_m;
      if (op.offset_m < start || end > length + eps || !(op.width_m > 0)) continue;
      fill(op.offset_m);
      start = end;
      const slab = line(op.offset_m, end);
      const sill = Math.min(ceiling, Math.max(0, op.sill_m ?? (op.kind === 'window' ? 0.9 : 0)));
      const top = Math.min(ceiling, sill + (op.height_m ?? (op.kind === 'window' ? 1.3 : 2.1)));
      const passable = op.kind !== 'window' && sill <= 0.08 && top >= 1.75;
      const opening = { ...slab, opening: op, sill, top, passable };
      layout.gaps.push(opening);
      if (op.kind === 'door') layout.doors.push(opening);
      if (!passable) layout.barriers.push(slab);
      if (sill > eps) layout.panels.push({ ...slab, base: 0, top: sill });
      if (top < ceiling - eps) layout.panels.push({ ...slab, base: top, top: ceiling });
    }
    fill(length);
  }
  return layout;
}

export function itemBox(f: Furniture): Box {
  // Plan yaw is clockwise from north. Box angles instead measure the width axis from east.
  return { x: f.x, z: f.z, width: f.width_m, depth: f.depth_m, angle: -f.yaw_deg * radians };
}
export function hinge(d: Gap) {
  return offset(d, d.angle, -d.width / 2 + 0.025);
}
export function doorSlab(d: Gap, swing: number): Box {
  const width = Math.max(0.01, d.width - 0.05),
    angle = d.angle + swing;
  return { ...offset(hinge(d), angle, width / 2), width, angle, depth: 0.045 };
}
export function near(b: Box, p: Point, r: number) {
  const v = local(b, p);
  return (
    Math.hypot(Math.max(0, Math.abs(v.x) - b.width / 2), Math.max(0, Math.abs(v.z) - b.depth / 2)) <
    r
  );
}
// Separating axes of the two oriented footprints.
export function overlap(a: Box, b: Box) {
  const fit = (box: Box, angle: number) =>
    (Math.abs(Math.cos(box.angle - angle)) * box.width +
      Math.abs(Math.sin(box.angle - angle)) * box.depth) /
    2;
  return [a.angle, b.angle, a.angle + Math.PI / 2, b.angle + Math.PI / 2].every(
    angle =>
      Math.abs((a.x - b.x) * Math.cos(angle) + (a.z - b.z) * Math.sin(angle)) <
      fit(a, angle) + fit(b, angle) - eps
  );
}
// A concave room can have an edge crossing the footprint even with all corners inside.
export function cutsInterior(box: Box, p: Point, q: Point) {
  const a = local(box, p),
    b = local(box, q);
  let min = 0,
    max = 1;
  for (const k of ['x', 'z'] as const) {
    const half = (k === 'x' ? box.width : box.depth) / 2 - eps;
    const delta = b[k] - a[k];
    if (Math.abs(delta) < eps) {
      if (Math.abs(a[k]) >= half) return false;
      continue;
    }
    const from = (-half - a[k]) / delta,
      to = (half - a[k]) / delta;
    min = Math.max(min, Math.min(from, to));
    max = Math.min(max, Math.max(from, to));
    if (min >= max) return false;
  }
  return true;
}
export function placementError(plan: WalkPlan, f: Furniture, others: Furniture[]): string | null {
  if (
    !f.id?.trim() ||
    f.id.length > 64 ||
    !f.room_id?.trim() ||
    f.room_id.length > 64 ||
    !Object.hasOwn(sizes, f.kind)
  )
    return 'Choose an item and a room.';
  if (
    !(Math.abs(f.x) <= 1000 && Math.abs(f.z) <= 1000 && f.yaw_deg >= 0 && f.yaw_deg < 360) ||
    ![f.width_m, f.depth_m, f.height_m].every(n => n >= 0.05 && n <= 10) ||
    f.height_m > (plan.ceiling_height_m ?? 3)
  )
    return 'Check the position, dimensions and rotation.';
  const room = plan.rooms?.find(r => r.id === f.room_id);
  if (!room) return 'Place the item inside a room.';
  if (others.length >= 200 && !others.some(o => o.id === f.id))
    return 'A floor can hold up to 200 items.';
  const box = itemBox(f);
  for (const x of [-box.width / 2, box.width / 2])
    for (const z of [-box.depth / 2, box.depth / 2]) {
      if (!inside(offset(box, box.angle, x, z), room.polygon))
        return 'Keep the entire item inside one room.';
    }
  if (
    room.polygon.some((v, i, poly) =>
      cutsInterior(box, point(v), point(poly[(i + 1) % poly.length]))
    )
  )
    return 'Keep the entire item inside one room.';
  const layout = prepare(plan);
  if (layout.barriers.some(b => overlap(b, box))) return 'Move the item clear of the wall.';
  if (layout.gaps.some(g => g.passable && overlap({ ...g, depth: g.depth + 0.45 }, box)))
    return 'Keep the doorway clear.';
  if (others.some(o => o.id !== f.id && overlap(itemBox(o), box)))
    return 'Another item occupies this space.';
  return null;
}
export function canSwing(
  d: Gap,
  from: number,
  to: number,
  player: Point | undefined,
  obstacles: Box[]
) {
  const steps = Math.max(1, Math.ceil((Math.abs(to - from) * d.width) / 0.04));
  for (let i = 1; i <= steps; i++) {
    const slab = doorSlab(d, from + ((to - from) * i) / steps);
    if ((player && near(slab, player, radius)) || obstacles.some(b => overlap(b, slab)))
      return false;
  }
  return true;
}
export function free(layout: Layout, p: Point, solids: Box[]) {
  if (layout.barriers.some(b => near(b, p, radius)) || solids.some(b => near(b, p, radius)))
    return false;
  return !!roomAt(layout, p) || layout.gaps.some(g => g.passable && near(g, p, 0.01));
}
export function move(layout: Layout, start: Point, delta: Point, solids: Box[]) {
  let p = start;
  const steps = Math.max(1, Math.ceil(Math.hypot(delta.x, delta.z) / 0.06));
  for (let i = 0; i < steps; i++) {
    const x = { x: p.x + delta.x / steps, z: p.z };
    if (free(layout, x, solids)) p = x;
    const z = { x: p.x, z: p.z + delta.z / steps };
    if (free(layout, z, solids)) p = z;
  }
  return p;
}
export function candidates(room: Room) {
  const b = bounds(room);
  const result: Point[] = [];
  for (let i = -8; i <= 8; ++i)
    for (let j = -8; j <= 8; ++j)
      result.push({ x: b.x + (i * b.width) / 18, z: b.z + (j * b.depth) / 18 });
  return result.sort((a, c) => distance(a, b) - distance(c, b));
}
export function spawn(layout: Layout, room: Room, solids: Box[]) {
  return candidates(room).find(p => inside(p, room.polygon) && free(layout, p, solids));
}
export const sizes: Record<Furniture['kind'], [number, number, number]> = {
  sofa: [2, 0.84, 0.84],
  bed: [1.5, 2, 0.93],
  chair: [0.5, 0.52, 0.86],
  table: [1.3, 0.78, 0.76],
  cabinet: [1.1, 0.5, 1.85],
  counter: [1.8, 0.62, 0.92],
};
