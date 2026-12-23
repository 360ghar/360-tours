import { z } from 'zod';
import type { PlanModelResponse } from '@/types';
import { placementError, type Furniture } from '../components/features/walkthrough/layout.ts';

const id = z.string().min(1).max(64);
const length = z.number().min(0.05).max(10);
const item = z.strictObject({
  id,
  room_id: id,
  kind: z.enum(['bed', 'sofa', 'chair', 'table', 'cabinet', 'counter']),
  x: z.number().min(-1000).max(1000),
  z: z.number().min(-1000).max(1000),
  yaw_deg: z.number().min(0).lt(360),
  width_m: length,
  depth_m: length,
  height_m: length,
});
const file = z.strictObject({
  schema: z.literal('tours360.walkthrough/1'),
  floor_index: z.number().int(),
  revision: z.string(),
  geometry: z.unknown(),
  furniture: z.array(item).max(200),
});

export function exportLayout(model: PlanModelResponse) {
  const p = model.plan;
  // Never serialize account, tour, media, free-text room names or location fields.
  return {
    schema: 'tours360.walkthrough/1',
    floor_index: model.floor_index,
    revision: model.updated_at,
    geometry: {
      units: 'm',
      ceiling_height_m: p.ceiling_height_m ?? 3,
      rooms: (p.rooms ?? []).map(({ id, polygon }) => ({ id, polygon })),
      walls: p.walls ?? [],
      openings: p.openings ?? [],
    },
    furniture: (p.furniture ?? []).map(i => ({ ...i, yaw_deg: i.yaw_deg ?? 0 })),
  };
}

// Only traverse the known shape. A file can reorder object keys, never geometry.
function same(expected: unknown, actual: unknown): boolean {
  if (expected === actual) return true;
  if (
    !expected ||
    !actual ||
    typeof expected !== 'object' ||
    typeof actual !== 'object' ||
    Array.isArray(expected) !== Array.isArray(actual)
  )
    return false;
  const entries = Object.entries(expected);
  return (
    entries.length === Object.keys(actual).length &&
    entries.every(
      ([key, value]) =>
        Object.hasOwn(actual, key) && same(value, (actual as Record<string, unknown>)[key])
    )
  );
}
export function readLayout(model: PlanModelResponse, raw: string): Furniture[] {
  let value: unknown;
  try {
    value = JSON.parse(raw);
  } catch {
    throw Error('Choose a valid JSON file.');
  }
  const result = file.safeParse(value);
  if (!result.success)
    throw Error(
      'The file does not match the walkthrough format. Check item fields and the 200 item limit.'
    );
  const original = exportLayout(model);
  const next = result.data;
  if (
    next.floor_index !== original.floor_index ||
    next.revision !== original.revision ||
    !same(original.geometry, next.geometry)
  )
    throw Error(
      'The floor, revision or geometry changed. Download the current layout and edit only the furniture.'
    );
  const ids = new Set<string>();
  for (const f of next.furniture) {
    if (ids.has(f.id)) throw Error('Each item needs a unique ID.');
    ids.add(f.id);
    const error = placementError(model.plan, f, next.furniture);
    if (error) throw Error(f.kind + ' · ' + error);
  }
  return next.furniture;
}
