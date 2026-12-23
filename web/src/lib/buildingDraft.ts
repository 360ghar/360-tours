import type { components } from '@/lib/api/schema.gen';

export type Massing = components['schemas']['Massing'];
export type Point = [number, number];

export function validPin(lat?: number | null, lng?: number | null) {
  return (
    typeof lat === 'number' &&
    Math.abs(lat) <= 85 &&
    typeof lng === 'number' &&
    Math.abs(lng) <= 180
  );
}

export function validFloors(n?: number | null): n is number {
  return typeof n === 'number' && Number.isInteger(n) && n >= 1 && n <= 200;
}

// A north-up image has the same x (east), z (south) axes as the OSM builder.
// All clicks are in image coordinates, so resizing the preview preserves the outline.
export function traceMetres(
  [anchor, ...corners]: Point[],
  imageWidth: number,
  widthM: number
): Point[] {
  if (!anchor || !Number.isFinite(widthM) || widthM <= 0 || imageWidth <= 0) return [];
  const scale = widthM / imageWidth;
  return corners.map(([x, z]) => [
    Number(((x - anchor[0]) * scale).toFixed(3)),
    Number(((z - anchor[1]) * scale).toFixed(3)),
  ]);
}

function turn(a: Point, b: Point, c: Point) {
  return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
}

function crosses(a: Point, b: Point, c: Point, d: Point) {
  for (const axis of [0, 1]) {
    if (
      Math.max(a[axis], b[axis]) < Math.min(c[axis], d[axis]) ||
      Math.max(c[axis], d[axis]) < Math.min(a[axis], b[axis])
    )
      return false;
  }
  return turn(a, b, c) * turn(a, b, d) <= 0 && turn(c, d, a) * turn(c, d, b) <= 0;
}

// Mirror metric_plan.simple before a paid build. The server closes the ring.
export function readOutline(text: string): Point[] {
  const rows = text.trim().split(/\n/);
  if (rows.length > 150) throw Error('Use at most 150 corners.');
  const points = rows.map(line => {
    const parts = line.trim().split(/\s*,\s*|\s+/);
    if (
      parts.length !== 2 ||
      parts.some(
        s => !/^[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?$/.test(s) || Math.abs(Number(s)) > 1000
      )
    ) {
      throw Error('Use one x,z pair per line, within 1,000 m of each axis.');
    }
    return parts.map(Number) as Point;
  });
  const last = points.at(-1)!;
  const closed = last[0] === points[0][0] && last[1] === points[0][1];
  const ring = closed ? points.slice(0, -1) : points;
  const n = ring.length;
  if (new Set(ring.map(p => p.join(','))).size !== n) throw Error('Remove duplicate corners.');
  let twiceArea = 0;
  for (let i = 0; i < n; i++) {
    const a = ring[i],
      b = ring[(i + 1) % n];
    twiceArea += a[0] * b[1] - a[1] * b[0];
    for (let j = i + 2; j < n; j++) {
      if (i === 0 && j === n - 1) continue;
      if (crosses(a, b, ring[j], ring[(j + 1) % n])) throw Error('The outline crosses itself.');
    }
  }
  if (n < 3 || Math.abs(twiceArea) < 0.2)
    throw Error('Draw at least three corners enclosing 0.1 m² or more.');
  return points;
}

export function buildingRequest(data: FormData): Massing {
  const value = (name: string) => {
    const s = String(data.get(name) ?? '').trim();
    return s ? Number(s) : NaN;
  };
  const lat = value('lat'),
    lng = value('lng'),
    floors = value('floors'),
    unit = value('unit');
  if (!validPin(lat, lng)) throw Error('Check latitude (−85 to 85) and longitude (−180 to 180).');
  if (!validFloors(floors) || !validFloors(unit) || unit > floors)
    throw Error('Choose a floor inside the building.');
  const source = data.get('outlineSource');
  const outline = String(data.get('footprint') ?? '').trim();
  if (source === 'trace') {
    const width = value('traceWidth');
    if (!Number.isFinite(width) || width < 0.001) throw Error('Set the full width in metres.');
    if (!outline) throw Error('Place the pin, then draw the building corners.');
  }
  if (!outline && source !== 'osm')
    throw Error('Provide an outline or explicitly choose OpenStreetMap.');
  if (source === 'osm' && outline) throw Error('Choose one outline source.');
  // Existing pending receipts hash JSON.stringify(body). Preserve field order
  // and any closing vertex the owner supplied so previous retries still match.
  return {
    kind: 'massing',
    floors,
    unit_floor: unit - 1,
    lat,
    lng,
    ...(outline ? { footprint: readOutline(outline) } : {}),
  };
}
