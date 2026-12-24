import { GuestPanel } from '@/components/features/viewer/CoViewPanel';
import { invitationFor } from '@/lib/coView';
import { PresentRoom } from '@/components/features/viewer/PresentRoom';
import { applyVariant } from '@/lib/tourGuide';
import { TourGuide } from '@/components/features/viewer/TourGuide';
import { ViewerActions } from '@/components/features/viewer/ViewerActions';
import { readyWorlds } from '@/lib/viewerMedia';
import { WorldLayer } from '@/components/features/viewer/WorldLayer';
import { Link, useParams, useSearchParams } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { useState, useEffect, useCallback, useRef } from 'react';
import type { AxiosError } from 'axios';
import { MetaTags, VirtualTourStructuredData } from '@/components/common/MetaTags';
import {
  Share2,
  Heart,
  Expand,
  Minimize,
  Volume2,
  VolumeX,
  Info,
  Keyboard,
  X,
  Glasses,
} from 'lucide-react';
import { Button, PageLoader, Badge } from '@/components/ui';
import { toursApi } from '@/api';
import { ROUTES } from '@/constants';
import { PanoramaViewer } from '@/components/features/PanoramaViewer';
import { ShareModal } from '@/components/features/ShareModal';
import { FloorPlanOverlay } from '@/components/features/FloorPlanOverlay';
import { HotspotContentModal } from '@/components/features/HotspotContentModal';
import { publicTourQuery, usePublicTourViewer } from './usePublicTourViewer';
import { useImmersiveVrSupport, useTwoFingerSwipe } from '@/hooks';
import { cn } from '@/utils';
import { openHotspotLink, watermarkPositionClass } from '@/utils/publicViewer';
import { buildVrTourUrl, readVrBaseUrl } from '@/utils/webxr';
import { parseLinkHotspotContent } from '@/types/hotspotContent';
import type { Hotspot } from '@/types';

export function PublicTourPage() {
  const { id } = useParams<{ id: string }>();
  const [searchParams] = useSearchParams();
  const [isFullscreen, setIsFullscreen] = useState(false);
  const [showInfo, setShowInfo] = useState(false);
  const [showShare, setShowShare] = useState(false);
  const [showKeyboardHints, setShowKeyboardHints] = useState(false);
  const [isMuted, setIsMuted] = useState(true);
  const [isLiked, setIsLiked] = useState(false);
  const [likeCount, setLikeCount] = useState(0);
  const [isLiking, setIsLiking] = useState(false);
  const [activeHotspot, setActiveHotspot] = useState<Hotspot | null>(null);
  const [showHotspotModal, setShowHotspotModal] = useState(false);
  const thumbnailScrollRef = useRef<HTMLDivElement>(null);
  const viewerWrapRef = useRef<HTMLDivElement>(null);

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
    currentSceneId,
  } = usePublicTourViewer('public', id, tour, searchParams);
  const [style, chooseStyle] = useState({ scope: '', key: '' });
  const scope = (tour?.release_generation ?? tour?.id ?? '') + ':' + currentScene?.id;
  const variant = scope === style.scope ? style.key : '';
  const floorPlans = tour?.floor_plans ?? [];
  const branding = viewerSettings?.branding;
  const currentSceneIdForAnalytics = currentScene?.id;
  // True only on a browser that supports a WebXR headset session (immersive-vr).
  const vrSupported = useImmersiveVrSupport();

  // Hydrate the like count from the fetched tour. The public tour carries no
  // per-viewer liked flag: the server counts each viewer (client IP) once.
  const [likeSourceTour, setLikeSourceTour] = useState<typeof tour>(undefined);
  if (tour && tour !== likeSourceTour) {
    setLikeSourceTour(tour);
    setLikeCount(tour.like_count);
  }

  // Keep the latest currentSceneId in a ref so the keyboard listener can be
  // registered once per sortedScenes change instead of per scene navigation.
  const currentSceneIdRef = useRef(currentSceneId);
  useEffect(() => {
    currentSceneIdRef.current = currentSceneId;
  }, [currentSceneId]);

  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.defaultPrevented || document.querySelector('dialog[open]')) return;
      // Ctrl/Cmd+F, +P and +S belong to the browser.
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      // Ignore shortcuts while typing in form fields / contenteditable elements.
      const target = e.target as HTMLElement;
      if (
        target.tagName === 'INPUT' ||
        target.tagName === 'TEXTAREA' ||
        target.tagName === 'SELECT' ||
        target.isContentEditable
      ) {
        return;
      }

      if (!sortedScenes.length) return;

      const currentIndex = sortedScenes.findIndex(s => s.id === currentSceneIdRef.current);

      switch (e.key) {
        case 'ArrowRight':
          // PSV also uses ArrowRight for panning, so scene navigation via the
          // arrow keys requires Shift to avoid hijacking the viewer's pan.
          if (!e.shiftKey) break;
          if (currentIndex < sortedScenes.length - 1) {
            setCurrentScene(sortedScenes[currentIndex + 1].id);
          }
          break;
        case 'n':
          // Next scene (no PSV conflict — usable without modifier)
          if (currentIndex < sortedScenes.length - 1) {
            setCurrentScene(sortedScenes[currentIndex + 1].id);
          }
          break;
        case 'ArrowLeft':
          if (!e.shiftKey) break;
          if (currentIndex > 0) {
            setCurrentScene(sortedScenes[currentIndex - 1].id);
          }
          break;
        case 'p':
          // Previous scene (no PSV conflict — usable without modifier)
          if (currentIndex > 0) {
            setCurrentScene(sortedScenes[currentIndex - 1].id);
          }
          break;
        case 'f':
          // Toggle fullscreen
          if (fullscreenEnabled) {
            toggleFullscreen();
          }
          break;
        case 'm':
          // Toggle mute
          setIsMuted(prev => !prev);
          break;
        case 'i':
          // Toggle info
          setShowInfo(prev => !prev);
          break;
        case 's':
          // Show share modal
          setShowShare(true);
          break;
        case '?':
          // Toggle keyboard hints
          setShowKeyboardHints(prev => !prev);
          break;
        case 'Escape':
          // Close modals
          setShowShare(false);
          setShowKeyboardHints(false);
          setShowInfo(false);
          break;
      }
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [fullscreenEnabled, sortedScenes, setCurrentScene, toggleFullscreen]);

  // Listen for fullscreen changes
  useEffect(() => {
    const handleFullscreenChange = () => {
      const fullscreen = !!document.fullscreenElement;
      setIsFullscreen(fullscreen);
      if (!fullscreenEnabled) return;
      trackEvent(fullscreen ? 'fullscreen_enter' : 'fullscreen_exit', undefined, undefined, {
        is_fullscreen: fullscreen,
      });
    };

    document.addEventListener('fullscreenchange', handleFullscreenChange);
    return () => document.removeEventListener('fullscreenchange', handleFullscreenChange);
  }, [fullscreenEnabled, trackEvent]);

  useTwoFingerSwipe(viewerWrapRef, {
    enabled: sortedScenes.length > 1,
    onSwipeLeft: () => {
      if (currentIndex >= 0 && currentIndex < sortedScenes.length - 1)
        setCurrentScene(sortedScenes[currentIndex + 1].id);
    },
    onSwipeRight: () => {
      if (currentIndex > 0) setCurrentScene(sortedScenes[currentIndex - 1].id);
    },
  });

  const handleHotspotClick = useCallback(
    (hotspot: Hotspot) => {
      trackEvent('hotspot_click', currentSceneIdForAnalytics || undefined, hotspot.id);

      // Navigation is handled inside PanoramaViewer
      if (hotspot.type === 'navigation') return;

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
    [currentSceneIdForAnalytics, trackEvent]
  );

  // Handle like toggle
  const handleLikeToggle = useCallback(async () => {
    if (!id) return;
    // Guard against double-clicks / rapid toggles firing parallel mutations.
    if (isLiking) return;
    setIsLiking(true);

    const next = !isLiked;
    setIsLiked(next);
    setLikeCount(count => Math.max(0, count + (next ? 1 : -1)));

    try {
      const result = next ? await toursApi.likePublicTour(id) : await toursApi.unlikePublicTour(id);
      // Prefer the server's authoritative count over the optimistic guess.
      setLikeCount(result.like_count);
    } catch {
      setIsLiked(!next);
      setLikeCount(count => Math.max(0, count + (next ? -1 : 1)));
    } finally {
      setIsLiking(false);
    }
  }, [id, isLiked, isLiking]);

  // Handle share
  const handleShare = useCallback(() => {
    setShowShare(true);
  }, []);

  if (isLoadingTour) {
    return <PageLoader message="Loading tour..." />;
  }

  // A genuine fetch failure (network/5xx/401) is NOT the same as "tour not
  // found": show an error state with a retry so transient backend problems
  // don't masquerade as a deleted tour.
  const tourErrorStatus = (tourError as AxiosError | undefined)?.response?.status;
  if (tourError && tourErrorStatus !== 404) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-black">
        <div className="text-center text-white">
          <h1 className="text-2xl font-bold">Couldn&apos;t load this tour</h1>
          <p className="mt-2 text-white/70">Please check your connection and try again.</p>
          <Button variant="outline" className="mt-6" onClick={() => void refetchTour()}>
            Retry
          </Button>
        </div>
      </div>
    );
  }

  if (tourError || !tour || !playableTour) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-black">
        <div className="text-center text-white">
          <h1 className="text-2xl font-bold">Tour Not Found</h1>
          <p className="mt-2 text-white/70">
            This tour may have been removed or is no longer available.
          </p>
          <Link
            to={ROUTES.HOME}
            className="mt-6 inline-block text-sm font-medium text-white underline underline-offset-4 hover:text-white/80"
          >
            Go to homepage
          </Link>
        </div>
      </div>
    );
  }

  if (!sortedScenes.length && readyWorlds(tour).length)
    return (
      <main className="h-dvh">
        <ViewerActions tour={playableTour} sessionId={sessionId} />
        <WorldLayer
          worlds={readyWorlds(tour)}
          scenes={tour.scenes}
          plans={tour.plan_models}
          location={tour.location}
          standalone
        />
      </main>
    );
  if (sortedScenes.length === 0) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-black p-6">
        <div className="max-w-sm text-center text-white">
          <h1 className="text-2xl font-bold">No rooms available</h1>
          <p className="mt-2 text-white/70">
            This tour is published, but it does not contain any viewable scenes yet.
          </p>
        </div>
      </div>
    );
  }

  // The 360-vr app opens the tour by its id: `${VITE_VR_BASE_URL}/t/{tourId}`.
  // Use the fetched id, not the route param. No base URL hides the link.
  const vrTourUrl = buildVrTourUrl(readVrBaseUrl(), tour.id);
  const showEnterVr = vrSupported && vrTourUrl !== null && viewerSettings?.enable_vr !== false;

  return (
    <div
      className="relative flex h-dvh w-full flex-col overflow-hidden bg-black sm:block"
      style={{ fontFamily: branding?.font_family }}
    >
      {/* SEO Meta Tags */}
      {tour && (
        <>
          <MetaTags
            noindex={tour.visibility !== 'public' || tour.status !== 'published'}
            url={'https://tours.360ghar.com/view/' + encodeURIComponent(tour.id)}
            title={tour.title}
            description={tour.description || undefined}
            image={
              tour.thumbnail_url ||
              tour.scenes?.[0]?.thumbnail_url ||
              tour.scenes?.[0]?.image_url ||
              undefined
            }
            type="website"
            twitterCard="summary_large_image"
          />
          <VirtualTourStructuredData
            url={'https://tours.360ghar.com/view/' + encodeURIComponent(tour.id)}
            name={tour.title}
            description={tour.description || '360° virtual tour'}
            image={tour.thumbnail_url || tour.scenes?.[0]?.thumbnail_url || undefined}
            datePublished={tour.published_at || undefined}
            dateModified={tour.updated_at}
          />
        </>
      )}

      {/* Keep the phone action row clear of the watermark, label and panorama. */}
      <div className="order-[-3] flex shrink-0 items-center gap-2 overflow-x-auto px-3 py-1 sm:contents max-sm:[&>button]:static max-sm:[&>button]:shrink-0">
        <ViewerActions key={'actions-' + tour.id} tour={tour} sessionId={sessionId} />
        <WorldLayer
          key={tour.release_generation ?? tour.id}
          worlds={readyWorlds(tour)}
          scenes={tour.scenes}
          plans={tour.plan_models}
          location={tour.location}
          walkIn={() => setCurrentScene(sortedScenes[0].id)}
          openBuilding={!searchParams.get('scene') && !invitationFor(tour.id)}
        />
        {currentScene && (
          <TourGuide
            key={scope}
            scene={currentScene}
            tour={tour}
            variant={variant}
            onVariant={key => chooseStyle({ scope, key })}
          />
        )}
        {currentScene && (
          <PresentRoom
            key={'present:' + tour.id + tour.release_generation}
            scene={currentScene.id}
            scenes={sortedScenes}
            navigate={setCurrentScene}
          />
        )}
      </div>
      {/* Viewer */}
      {currentScene && (
        <div ref={viewerWrapRef} className="min-h-0 w-full flex-1 sm:h-full">
          <PanoramaViewer
            key={(tour.release_generation ?? tour.id) + ':' + variant}
            scenes={sortedScenes}
            plans={tour.plan_models}
            scene={applyVariant(currentScene, variant)}
            className="[&_.viewer-container]:min-h-0!"
            hotspots={currentScene.hotspots || []}
            tourSettings={viewerSettings}
            onSceneChange={sceneId => setCurrentScene(sceneId)}
            onHotspotClick={handleHotspotClick}
            onVrModeChange={enabled =>
              trackEvent(enabled ? 'vr_enter' : 'vr_exit', undefined, undefined, { mode: 'stereo' })
            }
            onGyroscopeChange={enabled =>
              trackEvent(enabled ? 'vr_enter' : 'vr_exit', undefined, undefined, {
                mode: 'gyroscope',
              })
            }
          />
        </div>
      )}

      {currentScene && invitationFor(tour.id) && (
        <div className="shrink-0 sm:contents max-sm:[&>aside]:static">
          <GuestPanel release={tour} scene={currentScene.id} select={setCurrentScene} />
        </div>
      )}

      {/* Floor Plan Overlay */}
      {floorPlans.length > 0 && (
        <FloorPlanOverlay
          floorPlans={floorPlans}
          currentSceneId={currentScene?.id || ''}
          scenes={sortedScenes}
          onSceneChange={sceneId => setCurrentScene(sceneId)}
          position="bottom-left"
        />
      )}

      {/* Top Bar */}
      <div className="order-first z-10 flex shrink-0 flex-col gap-1 px-3 pt-2 sm:absolute sm:inset-x-0 sm:top-0 sm:flex-row sm:items-center sm:justify-between sm:bg-gradient-to-b sm:from-black/70 sm:to-transparent sm:p-4">
        <div className="flex min-w-0 items-start gap-3">
          {branding?.logo_url && (
            <img
              src={branding.logo_url}
              alt={`${tour.title} logo`}
              className="h-6 max-w-20 shrink-0 object-contain sm:mt-0.5 sm:h-9 sm:max-w-[140px]"
            />
          )}
          <div className="min-w-0">
            <h1 className="truncate text-base font-bold text-white sm:text-xl">{tour.title}</h1>
            {tour.description && showInfo && (
              <p className="mt-1 max-h-[20dvh] max-w-md overflow-y-auto text-sm text-white/70">
                {tour.description}
              </p>
            )}
          </div>
        </div>
        <div className="flex max-w-full shrink-0 items-center justify-between overflow-x-auto sm:gap-2">
          <Button
            variant="ghost"
            size="icon"
            className="text-white hover:bg-white/20"
            onClick={() => setShowInfo(!showInfo)}
            aria-label={showInfo ? 'Hide tour details' : 'Show tour details'}
            aria-pressed={showInfo}
          >
            <Info className="h-5 w-5" />
          </Button>
          <Button
            variant="ghost"
            className={cn('text-white hover:bg-white/20', isLiked && 'text-red-500')}
            onClick={handleLikeToggle}
            disabled={isLiking}
            aria-label={isLiked ? 'Unlike this tour' : 'Like this tour'}
            aria-pressed={isLiked}
          >
            <Heart className={cn('h-5 w-5', isLiked && 'fill-current')} />
            <span className="text-sm tabular-nums">{likeCount}</span>
          </Button>
          {showEnterVr && (
            <Button asChild variant="ghost" className="text-white hover:bg-white/20">
              <a
                href={vrTourUrl}
                target="_blank"
                rel="noopener noreferrer"
                onClick={() => trackEvent('vr_enter', undefined, undefined, { mode: 'headset' })}
              >
                <Glasses className="h-5 w-5" aria-hidden="true" />
                <span className="sr-only sm:not-sr-only">Enter VR</span>
              </a>
            </Button>
          )}
          <Button
            variant="ghost"
            size="icon"
            className="text-white hover:bg-white/20"
            onClick={handleShare}
            aria-label="Share tour"
          >
            <Share2 className="h-5 w-5" />
          </Button>
          <Button
            variant="ghost"
            size="icon"
            className="text-white hover:bg-white/20"
            onClick={() => setIsMuted(!isMuted)}
            aria-label={isMuted ? 'Unmute tour media' : 'Mute tour media'}
            aria-pressed={isMuted}
          >
            {isMuted ? <VolumeX className="h-5 w-5" /> : <Volume2 className="h-5 w-5" />}
          </Button>
          <Button
            variant="ghost"
            size="icon"
            className="text-white hover:bg-white/20"
            onClick={() => setShowKeyboardHints(!showKeyboardHints)}
            aria-label={showKeyboardHints ? 'Hide keyboard shortcuts' : 'Show keyboard shortcuts'}
            aria-pressed={showKeyboardHints}
          >
            <Keyboard className="h-5 w-5" />
          </Button>
          <Button
            variant="ghost"
            size="icon"
            className="text-white hover:bg-white/20"
            onClick={toggleFullscreen}
            disabled={!fullscreenEnabled}
            aria-label={isFullscreen ? 'Exit fullscreen' : 'Enter fullscreen'}
            title={isFullscreen ? 'Exit fullscreen' : 'Enter fullscreen'}
          >
            {isFullscreen ? <Minimize className="h-5 w-5" /> : <Expand className="h-5 w-5" />}
          </Button>
        </div>
      </div>

      {/* Scene Thumbnails (if navbar enabled) */}
      {showNavbar && sortedScenes.length > 1 && (
        <div className="z-10 shrink-0 p-2 sm:absolute sm:inset-x-0 sm:bottom-0 sm:bg-gradient-to-t sm:from-black/70 sm:to-transparent sm:p-4">
          <div className="relative">
            <div className="pointer-events-none absolute left-0 top-0 bottom-2 z-10 w-8 bg-gradient-to-r from-black/70 to-transparent" />
            <div className="pointer-events-none absolute right-0 top-0 bottom-2 z-10 w-8 bg-gradient-to-l from-black/70 to-transparent" />
            <div
              ref={thumbnailScrollRef}
              className="flex gap-2 overflow-x-auto pb-2 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
            >
              {sortedScenes.map((scene, index) => (
                <button
                  key={scene.id}
                  type="button"
                  data-testid="scene-thumb"
                  onClick={() => setCurrentScene(scene.id)}
                  aria-label={`Open ${scene.title || `scene ${index + 1}`}`}
                  aria-current={currentScene?.id === scene.id}
                  className={cn(
                    'shrink-0 overflow-hidden rounded-lg border-2 transition-all',
                    currentScene?.id === scene.id
                      ? 'border-white'
                      : 'border-transparent opacity-70 hover:opacity-100'
                  )}
                >
                  <img
                    src={scene.thumbnail_url || scene.image_url}
                    alt={scene.title || 'Scene'}
                    loading="lazy"
                    className="h-12 w-20 object-cover sm:h-16 sm:w-24"
                  />
                </button>
              ))}
            </div>
          </div>
          {/* Scene counter */}
          <div className="mt-2 text-center text-xs text-white/70">
            Scene {currentIndex + 1} of {sortedScenes.length}
          </div>
        </div>
      )}

      {/* Current Scene Info */}
      {currentScene?.title && (
        <div className="pointer-events-none order-[-1] z-10 min-w-0 px-3 pb-1 sm:absolute sm:inset-x-4 sm:bottom-28 sm:p-0">
          <Badge variant="secondary" className="max-w-full bg-black/50 text-white">
            <span className="truncate">{currentScene.title}</span>
          </Badge>
        </div>
      )}

      {/* Keyboard Hints Overlay */}
      {showKeyboardHints && (
        <div
          className="absolute inset-0 z-20 flex items-center justify-center bg-black/80 p-4"
          role="dialog"
          aria-modal="true"
          aria-labelledby="public-viewer-shortcuts-title"
        >
          <div className="max-w-md rounded-lg bg-[var(--color-surface-elevated)] p-6">
            <div className="flex items-center justify-between mb-4">
              <h2 id="public-viewer-shortcuts-title" className="text-lg font-semibold">
                Keyboard Shortcuts
              </h2>
              <Button
                variant="ghost"
                size="icon-sm"
                onClick={() => setShowKeyboardHints(false)}
                aria-label="Close keyboard shortcuts"
              >
                <X className="h-4 w-4" />
              </Button>
            </div>
            <div className="space-y-2 text-sm">
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Next scene</span>
                <span className="font-mono">Shift+→ or N</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Previous scene</span>
                <span className="font-mono">Shift+← or P</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Toggle fullscreen</span>
                <span className="font-mono">F</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Toggle mute</span>
                <span className="font-mono">M</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Toggle info</span>
                <span className="font-mono">I</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Share</span>
                <span className="font-mono">S</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Show shortcuts</span>
                <span className="font-mono">?</span>
              </div>
              <div className="flex justify-between">
                <span className="text-[var(--color-text-muted)]">Close</span>
                <span className="font-mono">Esc</span>
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Branding */}
      {branding?.show_watermark !== false && (
        <div
          className={cn(
            'pointer-events-none z-10 shrink-0 px-3 pb-1 text-xs text-white/50 sm:absolute sm:p-0',
            branding?.watermark_position?.startsWith('top-') && 'max-sm:order-[-2]',
            branding?.watermark_position?.endsWith('-left') ? 'text-left' : 'text-right',
            watermarkPositionClass(branding?.watermark_position, 'page')
          )}
        >
          Powered by 360 Viewer
        </div>
      )}

      {/* Share Modal */}
      <ShareModal
        open={showShare}
        onOpenChange={setShowShare}
        tourId={id!}
        tourTitle={tour.title}
        tourDescription={tour.description || undefined}
        onTrackShare={platform => trackEvent('share', undefined, undefined, { platform })}
      />

      {/* Hotspot Content Modal */}
      <HotspotContentModal
        hotspot={activeHotspot}
        open={showHotspotModal}
        onOpenChange={setShowHotspotModal}
        muted={isMuted}
        onMutedChange={setIsMuted}
      />
    </div>
  );
}
