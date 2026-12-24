import { useMemo, useRef } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { aiApi, toursApi } from '@/api';
import { QUERY_KEYS } from '@/constants';
import { indexSceneStates, SCENE_JOB_TYPES } from '@/lib/sceneState';
import type { Scene, AIProcessingJob } from '@/types';
import { accountSignal } from '@/lib/accountStorage';

const POLL_MS = 4000;
const MAX_POLL_MS = 60_000;

export function useSceneProcessing(tourId: string | undefined, scenes: Scene[]) {
  const client = useQueryClient();
  const missing = useMemo(
    () => scenes.filter(s => !s.image_url).map(s => s.id).sort(),
    [scenes]
  );
  const queryKey = [QUERY_KEYS.AI_JOBS, 'scene-processing', tourId, missing];
  const refresh = () => client.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, tourId] });
  const emptyPolls = useRef(0);
  const {
    data: jobs,
    isPending,
    isError,
    refetch,
  } = useQuery({
    queryKey,
    enabled: !!tourId && missing.length > 0,
    queryFn: async ({ signal }) => {
      const missingIds = new Set(missing);
      const open = (await aiApi.getOpenTourJobs(tourId!)).filter(
        j =>
          j.scene_id &&
          missingIds.has(j.scene_id) &&
          j.job_type &&
          SCENE_JOB_TYPES.includes(j.job_type)
      );
      // A job can finish before the first poll or between two polls. Read the
      // scene again whenever a tracked job disappears, including on first load.
      const previous = client.getQueryData<AIProcessingJob[]>(queryKey);
      const openIds = new Set(open.map(job => job.id));
      if (!signal.aborted && (!open.length || !previous || previous.some(j => !openIds.has(j.id)))) {
        void refresh();
      }
      emptyPolls.current = open.length || previous?.length !== 0 ? 0 : emptyPolls.current + 1;
      return open;
    },
    // Another client can enqueue processing after an empty poll, so keep asking,
    // but slow down: a scene that failed for good stays without an image.
    refetchInterval: () =>
      missing.length > 0 && Math.min(POLL_MS * 2 ** emptyPolls.current, MAX_POLL_MS),
  });
  const states = useMemo(() => indexSceneStates(scenes, jobs ?? []), [scenes, jobs]);
  async function retry(sceneId: string) {
    const owner = accountSignal();
    const { job } = await toursApi.preprocessScene(sceneId);
    if (owner.aborted) return;
    if (job.scene_id !== sceneId || job.tour_id !== tourId)
      throw new Error('The server returned a different scene.');
    // A fast job may finish before this response. Include its ID so the
    // very next list request refreshes the scene even in that case.
    client.setQueryData<AIProcessingJob[]>(queryKey, old => [
      ...(old ?? []).filter(j => j.id !== job.id),
      job,
    ]);
    await refetch();
  }
  return {
    hasUnready: missing.length > 0,
    isChecking: missing.length > 0 && isPending,
    isError,
    retry,
    stateOf(sceneId: string) {
      return states.get(sceneId) ?? ('not_processed' as const);
    },
  };
}
