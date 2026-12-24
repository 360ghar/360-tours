import { releasedRoom } from '@/lib/viewerMedia';
import { queryOptions } from '@tanstack/react-query';
import { useCallback, useEffect, useMemo } from 'react';
import { toursApi } from '@/api';
import { usePublicTourTracking } from '@/hooks/usePublicTourTracking';
import { getViewerSceneScope, useViewerStore } from '@/stores';
import type { PublicTour } from '@/types';
import { isPlayablePublicTour } from '@/utils/publicTour';
import { sceneViewDirection } from '@/utils/publicViewer';
import { resolveViewerSettings } from '@/utils/tourSettings';

export function publicTourQuery(id: string | undefined) {
  // The server counts the view at fetch time, once per viewer per 30 minutes.
  return queryOptions({
    queryKey: ['public-tour', id],
    queryFn: ({ client, queryKey }) =>
      navigator.doNotTrack === '1' ||
      (navigator as Navigator & { globalPrivacyControl?: boolean }).globalPrivacyControl ||
      client.getQueryData(queryKey)
        ? toursApi.getPublicTour(id!, { track: false })
        : toursApi.getPublicTour(id!),
    gcTime: 0,
    staleTime: 0,
    refetchOnWindowFocus: 'always',
    retry: false,
    refetchInterval: query =>
      (query.state.data as { release_generation?: string } | undefined)?.release_generation
        ? 60000
        : false,
    enabled: !!id,
  });
}

type ViewerRoute = 'public' | 'embed';

function useSceneSelection(route: ViewerRoute, id: string | undefined, start: string | null) {
  const scope = id ? getViewerSceneScope(route, id, start) : null;
  const selectedId = useViewerStore(state =>
    scope ? (state.currentSceneIdsByScope[scope] ?? null) : null
  );
  const setScene = useViewerStore(state => state.setCurrentSceneForScope);
  const clearScope = useViewerStore(state => state.clearCurrentSceneScope);
  const setCurrentScene = useCallback(
    (sceneId: string | null) => {
      if (scope) setScene(scope, sceneId);
    },
    [scope, setScene]
  );

  useEffect(
    () => () => {
      if (scope) clearScope(scope);
    },
    [scope, clearScope]
  );

  return { selectedId, setCurrentScene };
}

export function usePublicTourViewer(
  route: ViewerRoute,
  id: string | undefined,
  tour: PublicTour | undefined,
  params: URLSearchParams
) {
  const start = params.get('scene');
  const { selectedId, setCurrentScene } = useSceneSelection(route, id, start);
  const playableTour = tour && isPlayablePublicTour(tour) ? tour : undefined;
  const scenes = playableTour?.scenes;
  const release = playableTour?.release_generation;
  const sortedScenes = useMemo(
    () =>
      (scenes ?? [])
        .map(scene => releasedRoom(scene, id ?? '', release))
        .sort((a, b) => a.order_index - b.order_index),
    [scenes, id, release]
  );
  const validId = (candidate?: string | null) =>
    candidate && sortedScenes.some(scene => scene.id === candidate) ? candidate : undefined;
  const initialScene =
    validId(start) ?? validId(playableTour?.settings?.initial_scene_id) ?? sortedScenes[0]?.id;
  // A deep link sets the opening room. A later hotspot or thumbnail choice takes priority.
  const currentSceneId = validId(selectedId) ?? initialScene ?? null;
  const currentIndex = sortedScenes.findIndex(scene => scene.id === currentSceneId);
  const currentScene = sortedScenes[currentIndex];

  const viewerSettings = useMemo(
    () => tour && resolveViewerSettings(tour.settings, params, route),
    [params, route, tour]
  );
  const fullscreenEnabled = viewerSettings?.enable_fullscreen !== false;
  const toggleFullscreen = useCallback(() => {
    if (!fullscreenEnabled) return;
    // iPhone Safari has no element fullscreen, and some browsers return no promise.
    const request = document.fullscreenElement
      ? document.exitFullscreen?.()
      : document.documentElement.requestFullscreen?.();
    void request?.catch(() => undefined);
  }, [fullscreenEnabled]);

  const { trackEvent, sessionId } = usePublicTourTracking({
    tourId: id,
    generation: playableTour?.release_generation,
    tourLoaded: !!playableTour,
    currentSceneId: currentScene?.id,
    currentSceneView: sceneViewDirection(currentScene, tour?.settings),
  });

  return {
    playableTour,
    sortedScenes,
    currentSceneId,
    currentScene,
    initialScene,
    currentIndex,
    setCurrentScene,
    viewerSettings,
    showNavbar: viewerSettings?.show_navbar !== false,
    fullscreenEnabled,
    toggleFullscreen,
    trackEvent,
    sessionId,
  };
}
