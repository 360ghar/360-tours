import type { QueryClient } from '@tanstack/react-query';
import { QUERY_KEYS } from '@/constants';
import type { Scene, Hotspot } from '@/types';

// Do not let an older scene read overwrite the authoritative PATCH or PUT response.
export async function replaceHotspot(client: QueryClient, tourId: string, updated: Hotspot) {
  const queryKey = [QUERY_KEYS.SCENES, tourId];
  await client.cancelQueries({ queryKey, exact: true });
  client.setQueryData<Scene[]>(queryKey, scenes =>
    scenes?.map(scene =>
      scene.id === updated.scene_id
        ? { ...scene, hotspots: scene.hotspots?.map(h => (h.id === updated.id ? updated : h)) }
        : scene
    )
  );
}
