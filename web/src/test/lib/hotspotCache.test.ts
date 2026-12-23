import { QueryClient } from '@tanstack/react-query';
import { it, expect } from 'vitest';
import { QUERY_KEYS } from '@/constants';
import { replaceHotspot } from '@/lib/hotspotCache';
import { makeScene, makeHotspot } from '../fixtures';
it('cancels an old read without undoing another manual edit', async () => {
  const client = new QueryClient();
  const queryKey = [QUERY_KEYS.SCENES, 'tour-1'];
  const old = makeHotspot({ auto_source: 'geometry' });
  const scene = makeScene({ hotspots: [old] });
  client.setQueryData(queryKey, [scene]);
  const stale = client
    .fetchQuery({ queryKey, queryFn: () => new Promise<never>(() => {}) })
    .catch(() => undefined);
  const first = makeHotspot({ id: 'first', auto_source: 'manual' });
  client.setQueryData(queryKey, [{ ...scene, hotspots: [old, first] }]);
  const updated = makeHotspot({ auto_source: 'manual' });
  await replaceHotspot(client, 'tour-1', updated);
  await stale;
  expect(client.getQueryData(queryKey)).toEqual([{ ...scene, hotspots: [updated, first] }]);
  client.clear();
});
