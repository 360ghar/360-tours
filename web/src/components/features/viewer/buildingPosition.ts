import type { PublicTour } from '@/types';
import {
  Box3,
  Color,
  DoubleSide,
  ExtrudeGeometry,
  Group,
  Mesh,
  MeshBasicMaterial,
  EdgesGeometry,
  LineSegments,
  LineBasicMaterial,
  Object3D,
  Shape,
  SphereGeometry,
  Vector3,
} from 'three';

type Pair = [number, number];
type Plan = NonNullable<PublicTour['plan_models']>[number];
type World = NonNullable<PublicTour['worlds']>[number];
type Anchor = NonNullable<World['geo_anchor']>;
interface Storey {
  floor: number;
  base_m: number;
  level_m: number;
  height_m: number;
  footprint: Pair[];
  source: 'osm' | 'owner';
}
const validPair = (p: unknown): p is Pair =>
  Array.isArray(p) && p.length === 2 && p.every(n => Number.isFinite(n) && Math.abs(n) <= 1000);
export function storey(data: unknown): Storey | undefined {
  // GLB extras can also come from an external upload. Read bounded values only.
  if (!data || typeof data !== 'object') return;
  const s = data as Storey & { version: number };
  if (
    s.version !== 1 ||
    !Number.isInteger(s.floor) ||
    s.floor < 0 ||
    s.floor >= 200 ||
    ![s.base_m, s.height_m, s.level_m].every(Number.isFinite) ||
    s.level_m < 1 ||
    s.level_m > 15 ||
    Math.abs(s.base_m - s.floor * s.level_m) > 0.01 ||
    s.height_m < s.base_m + s.level_m - 0.01 ||
    s.height_m > 1000 ||
    (s.source !== 'osm' && s.source !== 'owner') ||
    !Array.isArray(s.footprint) ||
    s.footprint.length < 3 ||
    s.footprint.length > 150 ||
    !s.footprint.every(validPair)
  )
    return;
  let area = 0;
  const ring = s.footprint;
  for (let i = 0; i < ring.length; i++) {
    const a = ring[i],
      b = ring[(i + 1) % ring.length];
    if (Math.hypot(a[0] - b[0], a[1] - b[1]) < 1e-5) return;
    area += a[0] * b[1] - a[1] * b[0];
    for (let j = i + 2; j < ring.length; j++) {
      if (i === 0 && j === ring.length - 1) continue;
      if (crosses(a, b, ring[j], ring[(j + 1) % ring.length])) return;
    }
  }
  if (Math.abs(area) < 0.2) return;
  return s;
}
export function localPoint(anchor: Anchor, lat: number, lng: number): Pair | undefined {
  if (
    Math.abs(anchor.lat) > 85 ||
    Math.abs(anchor.lng) > 180 ||
    ![anchor.lat, anchor.lng, lat, lng].every(Number.isFinite) ||
    Math.abs(lat) > 85 ||
    Math.abs(lng) > 180
  )
    return;
  const east = (lng - anchor.lng) * 111320 * Math.cos((anchor.lat * Math.PI) / 180);
  const south = (anchor.lat - lat) * 111320;
  return Math.hypot(east, south) <= 300 ? [east, south] : undefined;
}
function contained(p: Pair, ring: Pair[]) {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [x, y] = ring[i],
      [u, v] = ring[j];
    if (y > p[1] !== v > p[1] && p[0] < x + ((u - x) * (p[1] - y)) / (v - y)) inside = !inside;
  }
  return inside;
}
function crosses(a: Pair, b: Pair, c: Pair, d: Pair) {
  const side = (u: Pair, v: Pair, p: Pair) =>
    (v[0] - u[0]) * (p[1] - u[1]) - (v[1] - u[1]) * (p[0] - u[0]);
  // Conservative at a shared vertex or collinear edge. The overlay should
  // disappear rather than place a slice of a flat outside the building.
  const epsilon = 1e-6;
  for (const k of [0, 1]) {
    if (
      Math.max(a[k], b[k]) + epsilon < Math.min(c[k], d[k]) ||
      Math.max(c[k], d[k]) + epsilon < Math.min(a[k], b[k])
    )
      return false;
  }
  const spans = (x: number, y: number) =>
    (x <= epsilon && y >= -epsilon) || (y <= epsilon && x >= -epsilon);
  return spans(side(a, b, c), side(a, b, d)) && spans(side(c, d, a), side(c, d, b));
}

export function placedRooms(
  s: Storey,
  anchor: Anchor,
  plans: Plan[],
  location: PublicTour['location']
) {
  const confirmed = plans.filter(p => p.verified && p.rooms.length && p.walls.length);
  const same = confirmed.filter(p => p.floor_index === s.floor);
  if (same.length > 1) return;
  const plan =
    same[0] ??
    (confirmed.length === 1 && confirmed[0].floor_index === 0 ? confirmed[0] : undefined);
  if (!plan || !location || plan.rooms.length > 200) return;
  const offset = localPoint(anchor, location.latitude, location.longitude);
  const heading = plan.north_deg != null ? -plan.north_deg : location.heading_deg;
  if (
    !offset ||
    heading == null ||
    !Number.isFinite(heading) ||
    Math.abs(heading) >= 360 ||
    (plan.north_deg != null ? plan.north_deg < 0 : heading < 0)
  )
    return;
  const points = plan.rooms.flatMap(r => r.polygon);
  if (!points.length || points.length > 8000 || !points.every(validPair)) return;
  const mid = (axis: 0 | 1) => {
    const coords = points.map(p => p[axis]);
    return (Math.min(...coords) + Math.max(...coords)) / 2;
  };
  const cx = mid(0),
    cz = mid(1);
  const a = (heading * Math.PI) / 180,
    sin = Math.sin(a),
    cos = Math.cos(a);
  // Placement is an estimate. A property pin anchors the plan centre. The
  // plan uses +Z north, while the local GLB uses +Z south.
  const rooms = plan.rooms.map(r =>
    r.polygon.map(([x, z]): Pair => [
      offset[0] + (x - cx) * cos + (z - cz) * sin,
      offset[1] + (x - cx) * sin - (z - cz) * cos,
    ])
  );
  // Never shrink a real plan to fit. A concave notch can cut an edge even
  // if both end points are inside the footprint.
  for (const room of rooms) {
    if (room.length < 3) return;
    for (let i = 0; i < room.length; i++) {
      const p = room[i],
        q = room[(i + 1) % room.length];
      if (
        !contained(p, s.footprint) ||
        s.footprint.some((u, k) => crosses(p, q, u, s.footprint[(k + 1) % s.footprint.length]))
      )
        return;
    }
  }
  return { plan, rooms };
}

export function buildingPosition(
  root: Object3D,
  world: World,
  context: Pick<PublicTour, 'location' | 'worlds' | 'plan_models'>
) {
  const anchor = world.geo_anchor;
  if (
    !anchor ||
    world.kind !== 'massing' ||
    world.provenance !== 'map_data' ||
    world.transform_4x4 ||
    anchor.heading_deg
  )
    return;
  let s: Storey | undefined;
  root.traverse(obj => {
    s ??= storey(obj.userData.tours360Building);
  });
  if (!s) return;
  const projected = placedRooms(s, anchor, context.plan_models ?? [], context.location);
  const group = new Group();
  const unit = new Group();
  group.add(unit);
  if (projected) {
    for (const ring of projected.rooms) {
      const shape = new Shape();
      ring.forEach(([x, z], i) => (i ? shape.lineTo(x, -z) : shape.moveTo(x, -z)));
      shape.closePath();
      const material = new MeshBasicMaterial({
        color: new Color(0x1bcead),
        side: DoubleSide,
        depthTest: false,
        depthWrite: false,
        transparent: true,
        opacity: 0.8,
      });
      const slab = new Mesh(
        new ExtrudeGeometry(shape, { depth: 0.08, bevelEnabled: false }),
        material
      );
      slab.rotation.x = -Math.PI / 2;
      slab.position.y = s.base_m + 0.04;
      slab.renderOrder = 2;
      unit.add(slab);
      const walls = new ExtrudeGeometry(shape, {
        depth: Math.min(1.1, s.level_m / 2),
        bevelEnabled: false,
      });
      const line = new LineSegments(
        new EdgesGeometry(walls),
        new LineBasicMaterial({
          color: 0xe6fffb,
          depthTest: false,
          transparent: true,
          opacity: 0.92,
          depthWrite: false,
        })
      );
      walls.dispose();
      line.rotation.x = -Math.PI / 2;
      line.position.y = s.base_m + 0.1;
      line.renderOrder = 3;
      unit.add(line);
    }
  }
  // A drone scan has its own scale. Mark its geotag without stretching it
  // onto the shell. Only the release's own exterior can be opened.
  const exteriors = (context.worlds ?? []).filter(
    w =>
      w.kind === 'exterior' &&
      w.tour_id === world.tour_id &&
      w.status === 'ready' &&
      w.url &&
      w.geo_anchor
  );
  const exterior = exteriors.length === 1 ? exteriors[0] : undefined;
  const pin =
    exterior?.geo_anchor && localPoint(anchor, exterior.geo_anchor.lat, exterior.geo_anchor.lng);
  if (pin) {
    const marker = new Mesh(
      new SphereGeometry(0.85, 16, 12),
      new MeshBasicMaterial({ color: 0xffcc4c, depthTest: false, transparent: true })
    );
    marker.position.set(pin[0], 1, pin[1]);
    marker.renderOrder = 4;
    group.add(marker);
  }
  const box = new Box3();
  for (const [x, z] of s.footprint) {
    box.expandByPoint(new Vector3(x, 0, z));
    box.expandByPoint(new Vector3(x, s.height_m, z));
  }
  if (pin) box.expandByPoint(new Vector3(pin[0], 1, pin[1]));
  root.add(group);
  return {
    storey: s,
    unit: projected?.plan.floor_index,
    exterior: pin ? exterior?.id : undefined,
    box,
  };
}
