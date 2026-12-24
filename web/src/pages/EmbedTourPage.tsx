import { applyVariant } from '@/lib/tourGuide';
import { TourGuide } from '@/components/features/viewer/TourGuide';
import { ViewerActions } from '@/components/features/viewer/ViewerActions';
import { readyWorlds } from '@/lib/viewerMedia';
import { WorldLayer } from '@/components/features/viewer/WorldLayer';
import { useParams, useSearchParams } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { useState, useEffect, useCallback, useMemo, useRef } from 'react';
import { ChevronLeft, ChevronRight, Expand, Minimize } from 'lucide-react';
import { PageLoader, Button } from '@/components/ui';
import { MetaTags } from '@/components/common/MetaTags';
import { PanoramaViewer } from '@/components/features/PanoramaViewer';
import { FloorPlanOverlay } from '@/components/features/FloorPlanOverlay';
import { HotspotContentModal } from '@/components/features/HotspotContentModal';
import { publicTourQuery, usePublicTourViewer } from './usePublicTourViewer';
import { cn, parseBooleanParam } from '@/utils';
import { parseEmbedInboundCommand, parseEmbedOriginParam } from '@/types/embedMessages';
import { parseLinkHotspotContent } from '@/types/hotspotContent';
import { openHotspotLink, watermarkPositionClass } from '@/utils/publicViewer';
import type { Hotspot } from '@/types';
import type { EmbedOutboundMessage } from '@/types/embedMessages';

export function EmbedTourPage() {
  const { id } = useParams<{ id: string }>();
  const [searchParams] = useSearchParams();
  const [isFullscreen, setIsFullscreen] = useState(false);
  const [showControls, setShowControls] = useState(true);
  const [activeHotspot, setActiveHotspot] = useState<Hotspot | null>(null);
  const [showHotspotModal, setShowHotspotModal] = useState(false);
  const hasPostedReadyRef = useRef(false);
  const hasPostedTourErrorRef = useRef(false);

  const {
    data: tour,
    isLoading: isLoadingTour,
    error: tourError,
    refetch: refetchTour,
  } = useQuery(publicTourQuery(id));
  const {
    playableTour,
    sortedScenes,
    currentScene,
    currentIndex,
    setCurrentScene,
    viewerSettings,
    showNavbar,
    fullscreenEnabled,
    toggleFullscreen,
    trackEvent,
    sessionId,
    initialScene,
  } = usePublicTourViewer('embed', id, tour, searchParams);
  const floorPlans = tour?.floor_plans ?? [];
  const showBrandingAssets = parseBooleanParam(searchParams.get('branding')) !== false;
  const showWatermark = viewerSettings?.branding?.show_watermark !== false;
  const minimalChrome = parseBooleanParam(searchParams.get('minimal')) ?? false;
  const autoHideControls = parseBooleanParam(searchParams.get('autohide')) ?? false;
  const editMode = searchParams.get('editmode') === '1';
  const modelDialog = useRef<HTMLDialogElement>(null);
  const buyerControls = !minimalChrome && !editMode;
  const modelOnly =
    !!playableTour && !currentScene && readyWorlds(playableTour).length > 0 && !editMode;
  const [style, chooseStyle] = useState({ scope: '', key: '' });
  const scope = JSON.stringify([id, playableTour?.release_generation, currentScene?.id]);
  const variant = buyerControls && style.scope === scope ? style.key : '';

  // When public/embed.js loaded us it appends the embedding page's `origin` param,
  // which we validate and prefer as the targetOrigin — this keeps outbound tour
  // metadata from leaking to unknown parents and lets inbound commands require
  // an exact origin match instead of a mere source-window check.
  const embedOrigin = useMemo(() => parseEmbedOriginParam(window.location.search), []);
  const postMessage = useCallback(
    (message: EmbedOutboundMessage) => {
      if (window.parent !== window && embedOrigin) {
        window.parent.postMessage(message, embedOrigin);
        return;
      }
      if (window.parent !== window) {
        try {
          window.parent.postMessage(message, window.parent.origin);
        } catch {
          // Cross-origin: fall back to wildcard (parent can still filter by origin)
          window.parent.postMessage(message, '*');
        }
      } else {
        // Top-level window (e.g. Flutter WebView): deliver to in-page listeners
        window.postMessage(message, '*');
      }
    },
    [embedOrigin]
  );

  const handleHotspotClick = useCallback(
    (hotspot: Hotspot) => {
      trackEvent('hotspot_click', currentScene?.id, hotspot.id);

      // Navigation is handled inside PanoramaViewer
      if (hotspot.type === 'navigation') return;

      // Notify parent of hotspot click
      postMessage({
        type: 'hotspotClick',
        tourId: id!,
        data: {
          hotspotId: hotspot.id,
          hotspotType: hotspot.type,
          hotspotTitle: hotspot.title,
        },
      });

      // For link hotspots, open directly without modal if URL exists
      if (hotspot.type === 'link') {
        const content = parseLinkHotspotContent(hotspot.content);
        const url = content?.url;
        const target = content?.target ?? '_blank';
        if (url && openHotspotLink(url, target)) {
          return;
        }
      }

      // For all other types, show the modal
      setActiveHotspot(hotspot);
      setShowHotspotModal(true);
    },
    [id, postMessage, trackEvent, currentScene?.id]
  );

  // Edit mode: report panorama clicks (degrees) to the parent so it can place hotspots
  const handlePositionClick = useCallback(
    (position: { yaw: number; pitch: number }) => {
      postMessage({
        type: 'panoramaClick',
        tourId: id!,
        data: { yaw: position.yaw, pitch: position.pitch, sceneId: currentScene?.id },
      });
    },
    [id, postMessage, currentScene?.id]
  );

  useEffect(() => {
    hasPostedReadyRef.current = false;
    hasPostedTourErrorRef.current = false;
  }, [id]);

  useEffect(() => {
    if (!playableTour || (!initialScene && !modelOnly) || hasPostedReadyRef.current) return;
    hasPostedReadyRef.current = true;
    postMessage({
      type: 'ready',
      tourId: id!,
      tour_id: id!,
      data: {
        title: playableTour.title,
        sceneCount: sortedScenes.length,
        scene_count: sortedScenes.length,
        ...(initialScene ? { currentSceneId: initialScene, current_scene_id: initialScene } : {}),
      },
    });
  }, [playableTour, sortedScenes.length, initialScene, id, postMessage, modelOnly]);

  // Notify parent on scene change (scene_view analytics handled by usePublicTourTracking)
  useEffect(() => {
    if (currentScene?.id) {
      postMessage({
        type: 'sceneChange',
        tourId: id!,
        tour_id: id!,
        data: {
          sceneId: currentScene.id,
          scene_id: currentScene.id,
          sceneTitle: currentScene.title,
          scene_title: currentScene.title,
          sceneIndex: currentIndex,
          scene_index: currentIndex,
        },
      });
    }
  }, [currentIndex, currentScene, id, postMessage]);

  // Listen for messages from parent
  useEffect(() => {
    const handleMessage = (event: MessageEvent) => {
      // Only accept messages from our parent window. This prevents arbitrary
      // third-party sites/iframes from driving scene navigation or fullscreen.
      // event.source is the originating window; for a top-level embed it equals
      // window.parent, and for same-origin it equals window.
      if (event.source !== window.parent && event.source !== window) return;
      // embed.js told us the embedding page's origin: also require an exact match.
      if (embedOrigin && event.origin !== embedOrigin) return;
      const command = parseEmbedInboundCommand(event.data);
      if (!command) return;

      switch (command.type) {
        case 'goToScene':
          if (sortedScenes.some(scene => scene.id === command.sceneId)) {
            modelDialog.current?.close();
            setCurrentScene(command.sceneId);
          }
          break;
        case 'nextScene':
          if (currentScene?.id) {
            if (currentIndex < sortedScenes.length - 1) {
              modelDialog.current?.close();
              setCurrentScene(sortedScenes[currentIndex + 1].id);
            }
          }
          break;
        case 'previousScene':
          if (currentScene?.id) {
            if (currentIndex > 0) {
              modelDialog.current?.close();
              setCurrentScene(sortedScenes[currentIndex - 1].id);
            }
          }
          break;
        case 'toggleFullscreen':
          if (fullscreenEnabled) {
            toggleFullscreen();
          }
          break;
      }
    };

    window.addEventListener('message', handleMessage);
    return () => window.removeEventListener('message', handleMessage);
  }, [
    currentIndex,
    currentScene,
    embedOrigin,
    fullscreenEnabled,
    setCurrentScene,
    sortedScenes,
    toggleFullscreen,
  ]);

  // Listen for fullscreen changes
  useEffect(() => {
    const handleFullscreenChange = () => {
      const fullscreen = !!document.fullscreenElement;
      setIsFullscreen(fullscreen);
      if (fullscreenEnabled) {
        trackEvent(fullscreen ? 'fullscreen_enter' : 'fullscreen_exit', undefined, undefined, {
          is_fullscreen: fullscreen,
        });
      }
      postMessage({
        type: 'fullscreenChange',
        tourId: id!,
        tour_id: id!,
        data: { isFullscreen: fullscreen, is_fullscreen: fullscreen },
      });
    };

    document.addEventListener('fullscreenchange', handleFullscreenChange);
    return () => document.removeEventListener('fullscreenchange', handleFullscreenChange);
  }, [fullscreenEnabled, id, postMessage, trackEvent]);

  // Auto-hide controls on inactivity
  useEffect(() => {
    if (!autoHideControls) return;

    let timeout: ReturnType<typeof setTimeout>;

    const handleMouseMove = () => {
      setShowControls(true);
      clearTimeout(timeout);
      timeout = setTimeout(() => setShowControls(false), 3000);
    };

    const handleMouseLeave = () => {
      clearTimeout(timeout);
      timeout = setTimeout(() => setShowControls(false), 1000);
    };

    // Reuse the same show+reset logic for touch devices so a tap anywhere
    // brings the controls back (and re-arms the auto-hide timer).
    const handleTouchStart = () => {
      setShowControls(true);
      clearTimeout(timeout);
      timeout = setTimeout(() => setShowControls(false), 3000);
    };

    window.addEventListener('mousemove', handleMouseMove);
    window.addEventListener('mouseleave', handleMouseLeave);
    window.addEventListener('touchstart', handleTouchStart);

    // Initial hide after 3 seconds
    timeout = setTimeout(() => setShowControls(false), 3000);

    return () => {
      window.removeEventListener('mousemove', handleMouseMove);
      window.removeEventListener('mouseleave', handleMouseLeave);
      window.removeEventListener('touchstart', handleTouchStart);
      clearTimeout(timeout);
    };
  }, [autoHideControls]);

  // Handle errors
  useEffect(() => {
    if (tourError) {
      postMessage({
        type: 'error',
        tourId: id!,
        data: { message: (tourError as Error).message || 'Failed to load tour' },
      });
    }
  }, [tourError, id, postMessage]);

  // Notify the parent when the tour content itself is missing or empty —
  // distinct from the fetch `error` message above. A parent (e.g. the Flutter
  // WebView hotspot editor) needs a signal that no viewer content will ever
  // render, otherwise it waits forever for `ready`.
  useEffect(() => {
    if (
      hasPostedReadyRef.current ||
      hasPostedTourErrorRef.current ||
      tourError ||
      isLoadingTour ||
      modelOnly ||
      currentScene
    )
      return;
    hasPostedTourErrorRef.current = true;
    postMessage({
      type: 'tour_error',
      tourId: id!,
      tour_id: id!,
      data: { message: 'Tour not available' },
    });
  }, [currentScene, id, isLoadingTour, postMessage, tourError, modelOnly]);

  if (isLoadingTour) {
    return (
      <div className="flex h-screen w-screen items-center justify-center bg-black">
        <PageLoader message="Loading tour..." />
      </div>
    );
  }

  if (tourError) {
    return (
      <div className="flex h-screen w-screen flex-col items-center justify-center bg-black">
        <p className="text-white">Failed to load tour</p>
        <p className="mt-1 text-sm text-white/50">Please check the link or try again later.</p>
        <Button variant="outline" className="mt-4" onClick={() => void refetchTour()}>
          Retry
        </Button>
      </div>
    );
  }

  if (playableTour && modelOnly)
    return (
      <main className="h-dvh">
        <ViewerActions tour={playableTour} sessionId={sessionId} />
        <WorldLayer
          worlds={readyWorlds(playableTour)}
          scenes={playableTour.scenes}
          plans={playableTour.plan_models}
          location={playableTour.location}
          standalone
        />
      </main>
    );
  if (!tour || !currentScene) {
    return (
      <div className="flex h-screen w-screen items-center justify-center bg-black">
        <p className="text-white">Tour not available</p>
      </div>
    );
  }

  const hasPrevious = currentIndex > 0;
  const hasNext = currentIndex < sortedScenes.length - 1;

  const branding = viewerSettings?.branding;
  const hasSceneStrip = !minimalChrome && showNavbar && sortedScenes.length > 1;
  const primaryColor = branding?.primary_color || '#FF5733';

  return (
    <div
      className="relative h-screen w-screen overflow-hidden bg-black"
      style={{ fontFamily: viewerSettings?.branding?.font_family }}
    >
      <MetaTags noindex title="Embedded tour" />
      {/* Viewer */}
      <ViewerActions key={'actions-' + tour.id} tour={tour} sessionId={sessionId} />
      <WorldLayer
        key={tour.release_generation ?? tour.id}
        worlds={readyWorlds(tour)}
        scenes={tour.scenes}
        plans={tour.plan_models}
        location={tour.location}
        dialogRef={modelDialog}
        openBuilding={buyerControls && !searchParams.get('scene')}
        walkIn={() => setCurrentScene(sortedScenes[0].id)}
      />
      {buyerControls && !!currentScene.assets?.variants?.length && (
        <TourGuide
          key={scope}
          scene={currentScene}
          tour={tour}
          variant={variant}
          onVariant={key => chooseStyle({ scope, key })}
        />
      )}
      <PanoramaViewer
        key={(tour.release_generation ?? tour.id) + ':' + variant}
        scenes={sortedScenes}
        plans={tour.plan_models}
        scene={applyVariant(currentScene, variant)}
        hotspots={currentScene.hotspots || []}
        tourSettings={viewerSettings}
        showControls={showControls}
        sceneStrip={hasSceneStrip ? 'embed' : 'none'}
        className="[&_.viewer-container]:min-h-0!"
        onSceneChange={sceneId => setCurrentScene(sceneId)}
        onHotspotClick={handleHotspotClick}
        // isEditor is required for PanoramaViewer to register its position-click listener
        isEditor={editMode}
        onPositionClick={editMode ? handlePositionClick : undefined}
        onVrModeChange={enabled =>
          trackEvent(enabled ? 'vr_enter' : 'vr_exit', undefined, undefined, { mode: 'stereo' })
        }
        onGyroscopeChange={enabled =>
          trackEvent(enabled ? 'vr_enter' : 'vr_exit', undefined, undefined, { mode: 'gyroscope' })
        }
      />

      {/* Tour logo */}
      {!minimalChrome && showBrandingAssets && branding?.logo_url && (
        <img
          src={branding.logo_url}
          alt={`${tour.title} logo`}
          className={cn(
            'pointer-events-none absolute left-3 top-3 z-10 h-8 max-w-[120px] object-contain transition-opacity duration-300',
            showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
          )}
        />
      )}

      {/* Floor Plan Overlay */}
      {!minimalChrome && floorPlans.length > 0 && (
        <FloorPlanOverlay
          floorPlans={floorPlans}
          currentSceneId={currentScene.id}
          scenes={sortedScenes}
          onSceneChange={sceneId => setCurrentScene(sceneId)}
          position="bottom-left"
          className={cn(
            'transition-opacity duration-300',
            hasSceneStrip ? 'bottom-36' : showNavbar && 'bottom-12',
            showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
          )}
        />
      )}

      {/* Navigation Controls (if not minimal chrome and navbar enabled) */}
      {hasSceneStrip && (
        <div
          className={cn(
            'absolute left-0 right-0 bottom-10 z-10 transition-opacity duration-300',
            showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
          )}
        >
          {/* Scene thumbnails */}
          <div className="bg-gradient-to-t from-black/80 to-transparent p-3">
            <div className="flex items-center justify-center gap-2">
              {/* Previous button */}
              <Button
                variant="ghost"
                size="icon"
                className="shrink-0 text-white hover:bg-white/20 disabled:opacity-30"
                onClick={() => hasPrevious && setCurrentScene(sortedScenes[currentIndex - 1].id)}
                disabled={!hasPrevious}
                aria-label="Previous scene"
              >
                <ChevronLeft className="h-5 w-5" />
              </Button>

              {/* Thumbnail strip */}
              <div className="flex gap-1.5 overflow-x-auto max-w-[70vw] py-1">
                {sortedScenes.map((scene, index) => (
                  <button
                    key={scene.id}
                    type="button"
                    data-testid="scene-thumb"
                    onClick={() => setCurrentScene(scene.id)}
                    aria-label={`Open ${scene.title || `scene ${index + 1}`}`}
                    aria-current={currentScene?.id === scene.id}
                    className={cn(
                      'shrink-0 overflow-hidden rounded transition-all',
                      currentScene?.id === scene.id
                        ? 'ring-2 ring-offset-1 ring-offset-black'
                        : 'opacity-60 hover:opacity-100'
                    )}
                    style={{
                      ['--tw-ring-color' as string]:
                        currentScene?.id === scene.id ? primaryColor : undefined,
                    }}
                    title={scene.title || `Scene ${index + 1}`}
                  >
                    <img
                      src={scene.thumbnail_url || scene.image_url}
                      alt={scene.title || `Scene ${index + 1}`}
                      loading="lazy"
                      className="h-10 w-16 object-cover"
                    />
                  </button>
                ))}
              </div>

              {/* Next button */}
              <Button
                variant="ghost"
                size="icon"
                className="shrink-0 text-white hover:bg-white/20 disabled:opacity-30"
                onClick={() => hasNext && setCurrentScene(sortedScenes[currentIndex + 1].id)}
                disabled={!hasNext}
                aria-label="Next scene"
              >
                <ChevronRight className="h-5 w-5" />
              </Button>
            </div>

            {/* Scene counter */}
            <div className="mt-1.5 text-center text-xs text-white/70">
              {currentIndex + 1} / {sortedScenes.length}
            </div>
          </div>
        </div>
      )}

      {/* Minimal navigation arrows (for minimal chrome mode) */}
      {minimalChrome && sortedScenes.length > 1 && (
        <>
          {hasPrevious && (
            <button
              onClick={() => setCurrentScene(sortedScenes[currentIndex - 1].id)}
              aria-label="Previous scene"
              className={cn(
                'absolute left-2 top-1/2 -translate-y-1/2 z-10 p-2 rounded-full bg-black/50 text-white hover:bg-black/70 transition-opacity duration-300',
                showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
              )}
            >
              <ChevronLeft className="h-6 w-6" />
            </button>
          )}
          {hasNext && (
            <button
              onClick={() => setCurrentScene(sortedScenes[currentIndex + 1].id)}
              aria-label="Next scene"
              className={cn(
                'absolute right-2 top-1/2 -translate-y-1/2 z-10 p-2 rounded-full bg-black/50 text-white hover:bg-black/70 transition-opacity duration-300',
                showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
              )}
            >
              <ChevronRight className="h-6 w-6" />
            </button>
          )}
        </>
      )}

      {/* Compact scene counter for minimal mode */}
      {minimalChrome && sortedScenes.length > 1 && (
        <div
          className={cn(
            'pointer-events-none absolute left-1/2 -translate-x-1/2 z-10 rounded-full bg-black/60 px-3 py-1 text-xs text-white/80 transition-opacity duration-300',
            showNavbar ? 'bottom-12' : 'bottom-2',
            showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
          )}
        >
          {currentIndex + 1} / {sortedScenes.length}
        </div>
      )}

      {/* Fullscreen button */}
      {!minimalChrome && fullscreenEnabled && (
        <button
          onClick={toggleFullscreen}
          className={cn(
            'absolute top-3 right-3 z-10 p-2 rounded-full bg-black/50 text-white hover:bg-black/70 transition-opacity duration-300',
            showControls ? 'opacity-100' : 'opacity-0 pointer-events-none'
          )}
          aria-label={isFullscreen ? 'Exit fullscreen' : 'Enter fullscreen'}
          title={isFullscreen ? 'Exit fullscreen' : 'Enter fullscreen'}
        >
          {isFullscreen ? <Minimize className="h-4 w-4" /> : <Expand className="h-4 w-4" />}
        </button>
      )}

      {/* Branding/Watermark */}
      {showWatermark && (
        <div
          className={cn(
            'pointer-events-none absolute z-10 transition-opacity duration-300',
            watermarkPositionClass(branding?.watermark_position, 'embed'),
            showControls ? 'opacity-100' : 'opacity-50'
          )}
        >
          <span className="text-xs text-white/50">Powered by 360 Viewer</span>
        </div>
      )}

      {/* Hotspot Content Modal */}
      <HotspotContentModal
        hotspot={activeHotspot}
        open={showHotspotModal}
        onOpenChange={setShowHotspotModal}
      />
    </div>
  );
}
