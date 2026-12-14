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
    queryFn: () => toursApi.getPublicTour(id!),
    enabled: !!id,
  });
}

export function usePublicTourViewer(
  route: 'public' | 'embed',
  id: string | undefined,
  tour: PublicTour | undefined,
  params: URLSearchParams
) {
  const scope = id ? getViewerSceneScope(route, id) : null;
  const currentSceneId = useViewerStore(state =>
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

  const playableTour = tour && isPlayablePublicTour(tour) ? tour : undefined;
  const scenes = playableTour?.scenes;
  const sortedScenes = useMemo(
    () => [...(scenes ?? [])].sort((a, b) => a.order_index - b.order_index),
    [scenes]
  );
  const selection = sortedScenes.findIndex(scene => scene.id === currentSceneId);
  const currentIndex = sortedScenes.length ? Math.max(0, selection) : -1;
  const currentScene = sortedScenes[currentIndex];
  const validId = (candidate?: string | null) =>
    candidate && sortedScenes.some(scene => scene.id === candidate) ? candidate : undefined;
  const requested = validId(params.get('scene'));
  const initialScene =
    requested ?? validId(playableTour?.settings?.initial_scene_id) ?? sortedScenes[0]?.id;

  useEffect(() => {
    if (!initialScene) {
      if (route === 'public' && currentSceneId !== null) setCurrentScene(null);
    } else if (selection < 0 || (requested && requested !== currentSceneId)) {
      setCurrentScene(initialScene);
    }
  }, [initialScene, currentSceneId, selection, requested, route, setCurrentScene]);

  const viewerSettings = useMemo(
    () => tour && resolveViewerSettings(tour.settings, params, route),
    [params, route, tour]
  );
  const fullscreenEnabled = viewerSettings?.enable_fullscreen !== false;
  const toggleFullscreen = useCallback(() => {
    if (!fullscreenEnabled) return;
    const request = document.fullscreenElement
      ? document.exitFullscreen()
      : document.documentElement.requestFullscreen();
    void request.catch(() => undefined);
  }, [fullscreenEnabled]);

  const { trackEvent } = usePublicTourTracking({
    tourId: id,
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
  };
}
