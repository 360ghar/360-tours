// Compare a local edit to the owner's original download. No API or account access.
import { readFile, stat } from 'node:fs/promises';
import { z } from 'zod';
import { readLayout } from '../src/lib/walkthroughFile.ts';

const coordinate = z.number().min(-1000).max(1000);
const point = z.tuple([coordinate, coordinate]);
const id = z.string().min(1).max(64);
const original = z.object({
  schema: z.literal('tours360.walkthrough/1'),
  floor_index: z.number().int(),
  revision: z.string().min(1),
  geometry: z.object({
    units: z.literal('m'),
    ceiling_height_m: z.number().positive().max(20),
    rooms: z
      .array(z.object({ id, polygon: z.array(point).min(3).max(500) }))
      .min(1)
      .max(60),
    walls: z
      .array(z.object({ id, a: point, b: point, thickness_m: z.number().positive() }))
      .max(500),
    openings: z
      .array(
        z.object({
          id,
          wall_id: id,
          kind: z.enum(['window', 'door', 'opening']),
          width_m: z.number().positive(),
          offset_m: z.number().nonnegative(),
          sill_m: z.number().nullish(),
          height_m: z.number().nullish(),
        })
      )
      .max(300),
  }),
});

async function load(path) {
  const info = await stat(path);
  if (!info.isFile() || info.size > 1048576) throw Error('Use a JSON file up to 1 MB.');
  return readFile(path, 'utf8');
}

try {
  const [before, after] = process.argv.slice(2);
  if (!before || !after) throw Error('Usage: npm run check:layout -- original.json edited.json');
  const source = JSON.parse(await load(before));
  if (!original.safeParse(source).success)
    throw Error('Use the original unmodified layout download as the first file.');
  const next = readLayout(
    {
      plan: source.geometry,
      floor_index: source.floor_index,
      updated_at: source.revision,
    },
    await load(after)
  );
  console.log(
    'Valid edit for floor ' +
      source.floor_index +
      ' with ' +
      next.length +
      ' items. Preview before saving.'
  );
} catch (error) {
  console.error(error instanceof SyntaxError ? 'Invalid JSON.' : error.message);
  process.exitCode = 1;
}
