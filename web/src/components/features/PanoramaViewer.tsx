import { mediaHeaders } from '@/lib/previewMedia';
import { MediaImage } from '@/components/features/viewer/MediaImage';
import { ManualTour, manualLinks } from './viewer/ManualTour';
import { EquirectangularTilesAdapter } from '@photo-sphere-viewer/equirectangular-tiles-adapter';
import { tilePanorama } from '@/lib/viewerMedia';
import { RoomTools, type ViewerPlan } from './viewer/RoomTools';
import { coversSeam, partialPanoData } from '@/lib/partialPano';
import { listenForMarkerDrag } from '@/lib/markerDrag';
import { isEstimatedHotspot } from '@/utils/aiGeometry';
import { useEffect, useRef, useState, useCallback } from 'react';
import { Viewer, type ViewerConfig } from '@photo-sphere-viewer/core';
import { MarkersPlugin, type MarkerConfig } from '@photo-sphere-viewer/markers-plugin';
import { GyroscopePlugin } from '@photo-sphere-viewer/gyroscope-plugin';
import { StereoPlugin } from '@photo-sphere-viewer/stereo-plugin';
import '@photo-sphere-viewer/core/index.css';
import '@photo-sphere-viewer/markers-plugin/index.css';
import type { PublicScene, Hotspot, TourSettings } from '@/types';
import { VIEWER_DEFAULTS } from '@/constants';
import { cn, escapeHtml, viewerPositionToDegrees, degreesToViewerPosition } from '@/utils';
import { Smartphone, Glasses, X } from 'lucide-react';
import { Button, Spinner } from '@/components/ui';
import { Tooltip, TooltipContent, TooltipProvider, TooltipTrigger } from '@/components/ui';
import { useLocalStorage } from '@/hooks';

interface PanoramaViewerProps {
  /** A public scene; the editor's owner `Scene` is assignable to it. */
  scene: PublicScene;
  scenes?: PublicScene[];
  plans?: ViewerPlan[];
  hotspots: Hotspot[];
  isEditor?: boolean;
  tourSettings?: TourSettings;
  onHotspotClick?: (hotspot: Hotspot) => void;
  onHotspotSelect?: (hotspotId: string) => void;
  onPositionClick?: (position: { yaw: number; pitch: number }) => void;
  onHotspotDrag?: (hotspotId: string, position: { yaw: number; pitch: number }) => void;
  onSceneChange?: (sceneId: string) => void;
  onVrModeChange?: (enabled: boolean) => void;
  onGyroscopeChange?: (enabled: boolean) => void;
  showControls?: boolean;
  /** Embed thumbnails overlay the panorama at every width. The public page stacks them on phones. */
  sceneStrip?: 'page' | 'embed' | 'none';
  className?: string;
}

interface VRSupport {
  gyroscope: boolean;
  stereo: boolean;
}

// hotspot.icon_color is editor-controlled and gets interpolated into a style
// attribute — only allow a valid CSS hex/rgb(a) color, else fall back. Prevents
// attribute-breakout XSS (e.g. `" onmouseover="...`).
const safeColor = (color: string | null | undefined, fallback: string) =>
  color && /^(#[0-9A-Fa-f]{3,8}|rgba?\([\d.,\s%]+\))$/.test(color.trim()) ? color.trim() : fallback;

/**
 * Zoom of an initial view. A tour's `initial_view` has no zoom and an explicit
 * `null` is possible (`??` only replaces undefined on the left), so null and a
 * missing key both fall back to the default instead of throwing in the init effect.
 */
function initialZoom(view: object | null | undefined): number {
  return view && 'zoom' in view && typeof view.zoom === 'number'
    ? view.zoom
    : VIEWER_DEFAULTS.defaultZoom;
}

// icon_size is interpolated into a px length — coerce to a sane integer.
const safeSize = (size: number | null | undefined, fallback = 32) =>
  Number.isFinite(size) ? Math.min(Math.max(Math.round(size as number), 8), 256) : fallback;

/**
 * The info/audio/video/link/default markers are one component: a coloured
 * circular puck with a white 24x24 line icon. Only the class name, the fallback
 * colour and the icon geometry differ, so the markup lives here once instead of
 * five near-identical 18-line template literals.
 */
const PUCK_MARKERS: Record<string, { className: string; defaultColor: string; iconPaths: string }> =
  {
    info: {
      className: 'psv-marker-info',
      defaultColor: '#10b981',
      iconPaths: '<circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/>',
    },
    audio: {
      className: 'psv-marker-audio',
      defaultColor: '#FF5733',
      iconPaths:
        '<polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/>',
    },
    video: {
      className: 'psv-marker-video',
      defaultColor: '#ef4444',
      iconPaths: '<polygon points="5 3 19 12 5 21 5 3"/>',
    },
    link: {
      className: 'psv-marker-link',
      defaultColor: '#FF5733',
      iconPaths:
        '<path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>',
    },
    default: {
      className: 'psv-marker-default',
      defaultColor: '#f59e0b',
      iconPaths: '<circle cx="12" cy="12" r="3"/>',
    },
  };

const estimateOutline = 'outline: 2px dashed white; outline-offset: 3px;';
function puckMarkerHtml({
  className,
  estimated,
  markerId,
  label,
  size,
  color,
  iconPaths,
}: {
  className: string;
  estimated: boolean;
  markerId: string;
  /** Already HTML-escaped. */
  label: string;
  size: number;
  color: string;
  iconPaths: string;
}): string {
  return `
            <div class="${className}${estimated ? ' psv-hotspot--estimated' : ''}" role="button" tabindex="0" aria-label="${label}" data-marker-id="${markerId}" style="
              ${estimated ? estimateOutline : ''}
              width: ${size}px;
              height: ${size}px;
              background-color: ${color};
              border-radius: 50%;
              display: flex;
              align-items: center;
              justify-content: center;
              cursor: pointer;
              box-shadow: 0 2px 8px rgba(0,0,0,0.3);
              transition: transform 0.2s;
            ">
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="2">
                ${iconPaths}
              </svg>
            </div>
          `;
}

function panoramaSource(scene: PublicScene) {
  const coverage = scene.assets?.coverage;
  const padded =
    coverage && coversSeam(coverage) ? scene.assets?.vr?.url || scene.vr_url : undefined;
  const url = padded || scene.assets?.web?.url || scene.image_url;
  // Without a padded VR image PSV cannot wrap a single crop. Clamp its
  // right edge to the seam and preserve the angular span and pitch.
  const crop =
    coverage && !padded && coversSeam(coverage)
      ? {
          ...coverage,
          yaw_min_deg: 180 - (coverage.yaw_max_deg - coverage.yaw_min_deg),
          yaw_max_deg: 180,
        }
      : coverage;
  return {
    url,
    key: JSON.stringify([scene.id, url, coverage, scene.assets?.tiles]),
    // PSV reuses its last provider when the next provider is omitted.
    panoData: ({ width, height }: HTMLImageElement) =>
      (crop && !padded && partialPanoData(crop, width, height)) || {
        fullWidth: width,
        fullHeight: height,
        croppedWidth: width,
        croppedHeight: height,
        croppedX: 0,
        croppedY: 0,
      },
  };
}

export function PanoramaViewer(props: PanoramaViewerProps) {
  if (!props.scene.image_url)
    return (
      <div role="status" className="p-4">
        This scene has no panorama yet.
      </div>
    );
  const tiled = !!tilePanorama(props.scene);
  const manual = !!(!props.isEditor && props.scenes?.length && props.scene.position_m);
  return <ReadyPanorama key={JSON.stringify([manual, tiled])} {...props} />;
}

function ReadyPanorama({
  scene,
  scenes,
  plans,
  hotspots,
  isEditor = false,
  tourSettings,
  onHotspotClick,
  onHotspotSelect,
  onPositionClick,
  onHotspotDrag,
  onSceneChange,
  onVrModeChange,
  onGyroscopeChange,
  showControls = true,
  sceneStrip = 'page',
  className,
}: PanoramaViewerProps) {
  const source = panoramaSource(scene);
  const tiled = tilePanorama(scene);
  const manual = !!(!isEditor && scenes?.length && scene.position_m);
  const destinations = useRef(scenes);
  const tourPlugin = useRef<ManualTour | null>(null);
  const [readyViewer, setReadyViewer] = useState<Viewer | null>(null);
  useEffect(() => {
    destinations.current = scenes;
  }, [scenes]);
  const containerRef = useRef<HTMLDivElement>(null);
  const viewerRef = useRef<Viewer | null>(null);
  // Tracks the panorama URL currently loaded into the viewer. The Viewer
  // constructor already loads the initial panorama, so the scene-change effect
  // must NOT re-issue setPanorama for that same URL on mount — doing so races the
  // constructor's load and leaves Photo Sphere Viewer stuck on its loader.
  const loadedPanoramaKeyRef = useRef<string | null>(null);
  // Serialized panorama loading (see processSceneQueue): the latest desired scene,
  // whether a load is currently running, and a stable self-ref for re-invocation.
  const latestSceneRef = useRef(scene);
  const inFlightRef = useRef(false);
  const processQueueRef = useRef<(force?: boolean) => void>(() => {});
  const markersPluginRef = useRef<MarkersPlugin | null>(null);
  const gyroscopePluginRef = useRef<GyroscopePlugin | null>(null);
  const stereoPluginRef = useRef<StereoPlugin | null>(null);

  // Marker callbacks are read through refs so the markers effect does not
  // depend on their identity. Callers pass inline arrows, so depending on them
  // rebuilt every marker on every parent render (and a public tour re-renders
  // on each scene change, tick of analytics, etc.).
  const onHotspotClickRef = useRef(onHotspotClick);
  const onHotspotSelectRef = useRef(onHotspotSelect);
  const onSceneChangeRef = useRef(onSceneChange);
  const onHotspotDragRef = useRef(onHotspotDrag);
  useEffect(() => {
    onHotspotClickRef.current = onHotspotClick;
    onHotspotSelectRef.current = onHotspotSelect;
    onSceneChangeRef.current = onSceneChange;
    onHotspotDragRef.current = onHotspotDrag;
  });
  // Whether a drag handler exists DOES change behaviour (draggable markers +
  // the marker-dropped listener), so that stays a real dependency.
  const hasDragHandler = Boolean(onHotspotDrag);

  const [vrSupport, setVrSupport] = useState<VRSupport>({
    gyroscope: false,
    stereo: false,
  });
  const [gyroscopeEnabled, setGyroscopeEnabled] = useState(false);
  const [stereoEnabled, setStereoEnabled] = useState(false);
  const [vrError, setVrError] = useState<string | null>(null);
  const [isPanoramaLoading, setIsPanoramaLoading] = useState(true);
  const [prefersReducedMotion, setPrefersReducedMotion] = useState(false);
  // Photo Sphere Viewer discards markers added before the panorama texture has
  // loaded. We therefore only (re)apply markers once the viewer is ready, and
  // flip this back to false whenever a new panorama starts loading so markers are
  // re-applied for the new scene. Without this, markers vanish on load unless the
  // parent happens to re-render (which re-runs the markers effect) by luck.
  const [isViewerReady, setIsViewerReady] = useState(false);
  // Set when a panorama fails to load so we can show a friendly retry UI instead
  // of leaving the raw Photo Sphere Viewer "cannot be loaded" message.
  const [panoramaError, setPanoramaError] = useState(false);

  // Persisted VR intent flags (separate from the live enabled state) so that
  // user preferences survive scene/tour reloads. iOS still requires a gesture
  // for gyroscope, so persistence only auto-starts where the permission gate
  // is not required.
  const [persistedGyro, setPersistedGyro] = useLocalStorage<boolean>('360g:vr:gyroscope', false);
  const [, setPersistedStereo] = useLocalStorage<boolean>('360g:vr:stereo', false);

  // Keep the latest onPositionClick in a ref so changing the callback prop
  // doesn't force a full viewer destroy/rebuild (black flash, lost camera position).
  const onPositionClickRef = useRef(onPositionClick);
  useEffect(() => {
    onPositionClickRef.current = onPositionClick;
  });

  useEffect(() => {
    if (typeof window.matchMedia !== 'function') return;

    const mediaQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
    const updatePreference = () => setPrefersReducedMotion(mediaQuery.matches);
    updatePreference();

    if (typeof mediaQuery.addEventListener === 'function') {
      mediaQuery.addEventListener('change', updatePreference);
      return () => mediaQuery.removeEventListener('change', updatePreference);
    }

    mediaQuery.addListener(updatePreference);
    return () => mediaQuery.removeListener(updatePreference);
  }, []);

  // Track the latest scene so the serialized loader always resolves to the most
  // recently requested room when an in-flight load settles.
  useEffect(() => {
    latestSceneRef.current = scene;
  });

  const autoRotateFrameRef = useRef<number | null>(null);
  const autoRotateLastTimeRef = useRef<number | null>(null);
  const autoRotateIdleTimeoutRef = useRef<number | null>(null);

  const stopAutoRotate = useCallback(() => {
    if (autoRotateIdleTimeoutRef.current != null) {
      window.clearTimeout(autoRotateIdleTimeoutRef.current);
      autoRotateIdleTimeoutRef.current = null;
    }

    if (autoRotateFrameRef.current != null) {
      cancelAnimationFrame(autoRotateFrameRef.current);
      autoRotateFrameRef.current = null;
    }

    autoRotateLastTimeRef.current = null;
  }, []);

  const startAutoRotate = useCallback(() => {
    const viewer = viewerRef.current;
    if (!viewer) return;
    if (prefersReducedMotion) return;
    if (autoRotateFrameRef.current != null) return;

    const speedMultiplier = tourSettings?.auto_rotate_speed ?? 1;
    const baseRadPerSecond = 0.02;
    const speedRadPerSecond = baseRadPerSecond * speedMultiplier;

    const step = (timestamp: number) => {
      const currentViewer = viewerRef.current;
      if (!currentViewer) return;

      if (autoRotateLastTimeRef.current == null) {
        autoRotateLastTimeRef.current = timestamp;
      }

      const dtSeconds = (timestamp - autoRotateLastTimeRef.current) / 1000;
      autoRotateLastTimeRef.current = timestamp;

      const position = currentViewer.getPosition();
      currentViewer.rotate({
        yaw: position.yaw + speedRadPerSecond * dtSeconds,
        pitch: position.pitch,
      });

      autoRotateFrameRef.current = requestAnimationFrame(step);
    };

    autoRotateFrameRef.current = requestAnimationFrame(step);
  }, [prefersReducedMotion, tourSettings?.auto_rotate_speed]);

  const scheduleAutoRotate = useCallback(() => {
    if (isEditor) return;
    if (tourSettings?.auto_rotate !== true) return;
    if (prefersReducedMotion) return;
    if (gyroscopeEnabled || stereoEnabled) return;

    stopAutoRotate();
    autoRotateIdleTimeoutRef.current = window.setTimeout(() => {
      startAutoRotate();
    }, VIEWER_DEFAULTS.autorotateDelay);
  }, [
    gyroscopeEnabled,
    isEditor,
    prefersReducedMotion,
    startAutoRotate,
    stereoEnabled,
    stopAutoRotate,
    tourSettings?.auto_rotate,
  ]);

  // Check VR capabilities
  useEffect(() => {
    const checkVrSupport = async () => {
      const support: VRSupport = {
        gyroscope: false,
        stereo: false,
      };

      // Check for device orientation (gyroscope)
      if (window.DeviceOrientationEvent) {
        // On iOS 13+, we need to request permission
        if (
          typeof (
            DeviceOrientationEvent as unknown as { requestPermission?: () => Promise<string> }
          ).requestPermission === 'function'
        ) {
          // Permission will be requested when user clicks the button
          support.gyroscope = true;
        } else {
          // Non-iOS or older iOS
          support.gyroscope = true;
        }
      }

      // Stereo mode is available on all devices (cardboard-style)
      support.stereo = true;

      setVrSupport(support);
    };

    checkVrSupport();
  }, []);

  // Serialize tourSettings for stable dependency — avoids re-creating the
  // viewer when the parent passes a new object reference with identical values.
  const tourSettingsKey = JSON.stringify(tourSettings);

  // Initialize viewer
  useEffect(() => {
    const container = containerRef.current;
    if (!container) return;

    let viewerForCleanup: Viewer | null = null;

    // Defer construction by one macrotask so React StrictMode's development-only
    // throwaway mount can clean up before Photo Sphere Viewer starts image/texture
    // loading. That avoids destroying a three.js-backed viewer mid-load.
    const initViewer = () => {
      if (!container.isConnected) return;

      // Build navbar items based on settings
      const navbarItems: string[] = [];
      if (!isEditor) {
        if (tourSettings?.show_navbar !== false) {
          navbarItems.push('zoom');
          if (tourSettings?.enable_fullscreen !== false) {
            navbarItems.push('fullscreen');
          }
        }
      }

      // Build plugins array
      const plugins: NonNullable<ViewerConfig['plugins']> = [[MarkersPlugin, { markers: [] }]];

      // Add gyroscope plugin if VR is enabled
      if (tourSettings?.enable_vr !== false && tourSettings?.enable_gyroscope !== false) {
        plugins.push([
          GyroscopePlugin,
          {
            touchmove: true,
            absolutePosition: false,
            moveMode: 'smooth',
          },
        ]);
      }

      // Add stereo plugin if VR is enabled
      if (tourSettings?.enable_vr !== false) {
        plugins.push([StereoPlugin, {}]);
      }

      const initialView = scene.scene_metadata?.initial_view ?? tourSettings?.initial_view;

      if (manual)
        plugins.push([
          ManualTour,
          {
            dataMode: 'server',
            positionMode: 'manual',
            renderMode: '2d',
            preload: false,
            showLinkTooltip: false,
            getNode: (id: string) => {
              const room = latestSceneRef.current;
              if (room.id !== id) throw Error('Room changed');
              const media = panoramaSource(room);
              return {
                id,
                panorama: tilePanorama(room) ?? media.url,
                panoData: media.panoData,
                links: manualLinks(room, destinations.current ?? [], h => {
                  if (latestSceneRef.current.id !== id || inFlightRef.current) return;
                  onHotspotClickRef.current?.(h);
                  if (h.target_scene_id) onSceneChangeRef.current?.(h.target_scene_id);
                }),
              };
            },
          },
        ]);
      const viewer = new Viewer({
        requestHeaders: mediaHeaders,
        container,
        ...(tiled
          ? {
              adapter: [EquirectangularTilesAdapter, { baseBlur: false, showErrorTile: false }] as [
                typeof EquirectangularTilesAdapter,
                object,
              ],
            }
          : {}),
        panorama: manual ? undefined : (tiled ?? source.url),
        panoData: source.panoData,
        defaultPitch: initialView?.pitch ?? VIEWER_DEFAULTS.defaultPitch,
        defaultYaw: initialView?.yaw ?? VIEWER_DEFAULTS.defaultYaw,
        defaultZoomLvl: initialZoom(initialView),
        minFov: scene.scene_metadata?.camera?.min_fov ?? VIEWER_DEFAULTS.minFov,
        maxFov: scene.scene_metadata?.camera?.max_fov ?? VIEWER_DEFAULTS.maxFov,
        navbar: isEditor ? false : navbarItems.length > 0 ? navbarItems : false,
        plugins,
      });

      viewerForCleanup = viewer;
      viewerRef.current = viewer;
      // The constructor loads this panorama; record it so the scene-change effect
      // skips a redundant (and race-inducing) setPanorama for the same URL, and mark
      // the load in-flight so early scene switches are queued (not aborted) until
      // 'ready' fires.
      loadedPanoramaKeyRef.current = source.key;
      inFlightRef.current = true;
      // The Viewer constructor types every plugin as `AbstractPlugin<any>`, so the
      // specific plugin references need narrowing back to their concrete types.
      markersPluginRef.current = viewer.getPlugin(MarkersPlugin) as MarkersPlugin;

      // Hide the loading spinner once the viewer finishes its first render, and
      // mark the viewer ready so markers can be applied (PSV drops markers added
      // before this point).
      // Later swaps also emit panorama-error before their promises reject.
      // Settle those via the promise only, or an old error can stop a new load.
      let initialLoad = true;
      function finishInitial(ok: boolean) {
        if (!initialLoad || viewerRef.current !== viewer) return;
        initialLoad = false;
        inFlightRef.current = false;
        setIsPanoramaLoading(false);
        setReadyViewer(ok ? viewer : null);
        setIsViewerReady(ok);
        setPanoramaError(!ok);
        if (panoramaSource(latestSceneRef.current).key !== source.key)
          processQueueRef.current(false);
      }
      if (manual) {
        tourPlugin.current = viewer.getPlugin<ManualTour>(ManualTour);
        tourPlugin.current
          .setCurrentNode(latestSceneRef.current.id, {
            showLoader: false,
            effect: 'none',
            rotation: false,
          })
          .then(finishInitial, () => finishInitial(false));
      } else {
        viewer.addEventListener('ready', () => finishInitial(true));
        viewer.addEventListener('panorama-error', () => finishInitial(false));
      }

      // Get VR plugins if available
      if (tourSettings?.enable_vr !== false) {
        try {
          gyroscopePluginRef.current = viewer.getPlugin(GyroscopePlugin) as GyroscopePlugin;
          stereoPluginRef.current = viewer.getPlugin(StereoPlugin) as StereoPlugin;
        } catch {
          // Plugins not available
        }
      }

      if (
        !isEditor &&
        tourSettings?.enable_vr !== false &&
        tourSettings?.enable_gyroscope !== false &&
        (tourSettings?.gyroscope_auto_start === true || persistedGyro) &&
        gyroscopePluginRef.current &&
        typeof (DeviceOrientationEvent as unknown as { requestPermission?: () => Promise<string> })
          .requestPermission !== 'function'
      ) {
        gyroscopePluginRef.current.start().then(
          () => setGyroscopeEnabled(true),
          () => undefined
        );
      }

      // Handle click for adding hotspots in editor mode
      if (isEditor) {
        viewer.addEventListener('click', e => {
          const data = e.data as { yaw?: number; pitch?: number };
          // Accept both right-click and regular click for hotspot placement
          if (data?.yaw !== undefined && data?.pitch !== undefined) {
            // Convert from radians (viewer) to degrees (API)
            const position = viewerPositionToDegrees({
              yaw: data.yaw,
              pitch: data.pitch,
            });
            onPositionClickRef.current?.(position);
          }
        });
      }
    };

    const initTimeoutId = window.setTimeout(initViewer, 0);

    return () => {
      window.clearTimeout(initTimeoutId);
      stopAutoRotate();
      // Cleanup VR states
      setGyroscopeEnabled(false);
      setStereoEnabled(false);
      tourPlugin.current = null;
      viewerForCleanup?.destroy();
      viewerRef.current = null;
      loadedPanoramaKeyRef.current = null;
      markersPluginRef.current = null;
      gyroscopePluginRef.current = null;
      stereoPluginRef.current = null;
    };
    // IMPORTANT: scene-specific values (scene.id / image_url / metadata) are
    // intentionally NOT dependencies. The viewer is created ONCE and persists for
    // the component's lifetime; scene changes are handled by the scene-change
    // effect below via viewer.setPanorama() (PSV's cache-safe transition). Rebuilding
    // the viewer on every scene change destroys it mid-load, which aborts the
    // in-flight texture fetch and poisons three.js's cache for that URL — the cause
    // of intermittent "The panorama cannot be loaded" errors. We only rebuild for
    // structural changes (editor mode, tour settings, gyro preference).
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isEditor, stopAutoRotate, tourSettingsKey, persistedGyro]);

  // Swap to the latest desired scene via setPanorama — SERIALIZED. Only one
  // setPanorama runs at a time; new requests during a load are coalesced (latest
  // wins) and applied when the current load settles. This is deliberate: calling
  // setPanorama while another is in flight makes PSV abort the in-flight image
  // fetch, which surfaces as an unhandled "Failed to fetch" rejection (→ a global
  // error toast). Serializing avoids aborts entirely. `force` cache-busts the URL
  // for the Retry button.
  const processSceneQueue = useCallback(
    (force = false) => {
      const viewer = viewerRef.current;
      if (!viewer || inFlightRef.current) return; // re-checked when the current load settles
      const target = latestSceneRef.current;
      if (!target?.image_url) return;
      const next = panoramaSource(target);
      if (!force && loadedPanoramaKeyRef.current === next.key) return;

      const targetUrl = next.url;
      inFlightRef.current = true;
      setIsPanoramaLoading(true);
      // Markers are dropped during a swap; mark not-ready so they re-apply on resolve.
      setIsViewerReady(false);
      setPanoramaError(false);
      scheduleAutoRotate();

      // Apply per-scene field-of-view constraints (the viewer persists across scenes).
      const camera = target.scene_metadata?.camera;
      if (typeof camera?.min_fov === 'number') viewer.setOption('minFov', camera.min_fov);
      if (typeof camera?.max_fov === 'number') viewer.setOption('maxFov', camera.max_fov);

      const initialView = target.scene_metadata?.initial_view ?? tourSettings?.initial_view;
      const url = force
        ? `${targetUrl}${targetUrl.includes('?') ? '&' : '?'}reload=${Date.now()}`
        : targetUrl;

      const settle = (ok: boolean) => {
        if (viewerRef.current !== viewer) return;
        inFlightRef.current = false;
        setIsPanoramaLoading(false);
        loadedPanoramaKeyRef.current = ok ? next.key : null;
        setReadyViewer(ok ? viewer : null);
        setIsViewerReady(ok);
        setPanoramaError(!ok);
        if (panoramaSource(latestSceneRef.current).key !== next.key) processQueueRef.current(false);
      };

      const link = tourPlugin.current?.getCurrentNode()?.links?.find(l => l.nodeId === target.id);
      const request = tourPlugin.current
        ? tourPlugin.current.setCurrentNode(target.id, {
            forceUpdate: true,
            showLoader: false,
            rotateTo: link?.position as { yaw: number; pitch: number } | undefined,
            rotation: !!link,
            effect: 'fade',
            zoomTo: initialZoom(initialView),
          })
        : viewer.setPanorama(tilePanorama(target) ?? url, {
            panoData: next.panoData,
            transition: true,
            // The app renders its own branded loading overlay; suppress PSV's.
            showLoader: false,
            position: { pitch: initialView?.pitch ?? 0, yaw: initialView?.yaw ?? 0 },
            zoom: initialZoom(initialView),
          });
      request.then(settle, () => settle(false));
    },
    [scheduleAutoRotate, tourSettings?.initial_view]
  );

  // Keep a stable ref to the latest processSceneQueue so the settle() callback can
  // re-invoke it without stale closures.
  useEffect(() => {
    processQueueRef.current = processSceneQueue;
  }, [processSceneQueue]);

  // Swap panorama when the scene changes (no-op while a load is in flight; the
  // in-flight load picks up the latest scene when it settles).
  useEffect(() => {
    if (viewerRef.current) {
      processSceneQueue();
    }
  }, [source.key, processSceneQueue]);

  // Update markers when hotspots change. Gated on isViewerReady because PSV
  // discards markers added before the panorama has loaded.
  useEffect(() => {
    if (!markersPluginRef.current || !isViewerReady) return;

    // Clear existing markers
    markersPluginRef.current.clearMarkers();

    const arrows = new Set(tourPlugin.current?.getCurrentNode()?.links?.map(l => l.data?.id));
    // Add new markers
    hotspots.forEach(hotspot => {
      // `position` is null when the stored position failed validation: nothing to place.
      if (!hotspot.is_active || !hotspot.position || arrows.has(hotspot.id)) return;
      const markerId = escapeHtml(hotspot.id);

      const estimated = isEditor && isEstimatedHotspot(hotspot);
      const markerConfig: MarkerConfig = {
        id: hotspot.id,
        // Convert from degrees (API) to radians (viewer)
        position: degreesToViewerPosition({
          yaw: hotspot.position.yaw,
          pitch: hotspot.position.pitch,
        }),
        // Navigation pucks carry their own room-name label, so suppress the PSV
        // tooltip for them to avoid a duplicate; keep it for info/media markers.
        tooltip: estimated
          ? escapeHtml(hotspot.title || hotspot.type) + ' (estimated)'
          : hotspot.type === 'navigation' || !hotspot.title
            ? undefined
            : escapeHtml(hotspot.title),
        data: hotspot,
      };

      // Set marker appearance based on type
      if (hotspot.type === 'navigation') {
        const label = escapeHtml(hotspot.title || '');
        markerConfig.html = `
            <div class="psv-nav-marker${estimated ? ' psv-hotspot--estimated' : ''}" style="${estimated ? estimateOutline : ''}" role="button" tabindex="0" aria-label="${label || 'Go to room'}" data-marker-id="${markerId}">
              <span class="psv-nav-pulse" aria-hidden="true"></span>
              <span class="psv-nav-core" aria-hidden="true">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">
                  <polyline points="18 15 12 9 6 15" />
                </svg>
              </span>
              ${label ? `<span class="psv-nav-label">${label}</span>` : ''}
            </div>
          `;
      } else {
        const { className, defaultColor, iconPaths } =
          PUCK_MARKERS[hotspot.type] ?? PUCK_MARKERS.default;
        markerConfig.html = puckMarkerHtml({
          className,
          estimated,
          markerId,
          label: escapeHtml(hotspot.title || 'Hotspot'),
          size: safeSize(hotspot.icon_size),
          color: safeColor(hotspot.icon_color, defaultColor),
          iconPaths,
        });
      }

      markersPluginRef.current?.addMarker(markerConfig);
    });

    // Handle marker clicks
    const handleMarkerSelect = (e: { type: string; marker?: { data?: unknown } }) => {
      const hotspot = e.marker?.data as Hotspot;
      if (!hotspot) return;

      if (isEditor) {
        onHotspotSelectRef.current?.(hotspot.id);
      } else if (hotspot.type === 'navigation' && hotspot.target_scene_id) {
        onSceneChangeRef.current?.(hotspot.target_scene_id);
      }

      onHotspotClickRef.current?.(hotspot);
    };

    markersPluginRef.current.addEventListener('select-marker', handleMarkerSelect);

    const container = containerRef.current;
    const stopDrag =
      isEditor && hasDragHandler && container && viewerRef.current
        ? listenForMarkerDrag(
            container,
            viewerRef.current,
            (id, position) => onHotspotDragRef.current?.(id, position),
            id => {
              const hotspot = hotspots.find(item => item.id === id);
              if (hotspot) handleMarkerSelect({ type: 'select-marker', marker: { data: hotspot } });
            }
          )
        : undefined;

    const onMarkerKey = (e: KeyboardEvent) => {
      if (e.key !== 'Enter' && e.key !== ' ') return;
      const target = e.target as HTMLElement | null;
      const markerEl = target?.closest('[data-marker-id]') as HTMLElement | null;
      if (!markerEl) return;
      e.preventDefault();
      const markerId = markerEl.getAttribute('data-marker-id');
      const hotspot = hotspots.find(h => h.id === markerId);
      if (!hotspot) return;
      if (isEditor) onHotspotSelectRef.current?.(hotspot.id);
      else if (hotspot.type === 'navigation' && hotspot.target_scene_id)
        onSceneChangeRef.current?.(hotspot.target_scene_id);
      onHotspotClickRef.current?.(hotspot);
    };
    container?.addEventListener('keydown', onMarkerKey);

    return () => {
      markersPluginRef.current?.removeEventListener('select-marker', handleMarkerSelect);
      stopDrag?.();
      container?.removeEventListener('keydown', onMarkerKey);
    };
    // The callbacks are read through refs: callers pass fresh inline arrows on
    // every render (PublicTourPage, EmbedTourPage, TourEditPage), so depending
    // on their identity tore down and re-added every marker each render.
  }, [hotspots, isViewerReady, isEditor, hasDragHandler, scene.id]);

  useEffect(() => {
    if (!containerRef.current) return;

    const element = containerRef.current;

    const handleUserInteraction = () => {
      scheduleAutoRotate();
    };

    element.addEventListener('pointerdown', handleUserInteraction);
    element.addEventListener('wheel', handleUserInteraction, { passive: true });
    element.addEventListener('touchstart', handleUserInteraction, { passive: true });

    return () => {
      element.removeEventListener('pointerdown', handleUserInteraction);
      element.removeEventListener('wheel', handleUserInteraction);
      element.removeEventListener('touchstart', handleUserInteraction);
    };
  }, [scheduleAutoRotate]);

  useEffect(() => {
    if (isEditor) return;

    if (
      tourSettings?.auto_rotate === true &&
      !gyroscopeEnabled &&
      !stereoEnabled &&
      !prefersReducedMotion
    ) {
      scheduleAutoRotate();
      return;
    }

    stopAutoRotate();
  }, [
    gyroscopeEnabled,
    isEditor,
    prefersReducedMotion,
    scheduleAutoRotate,
    stereoEnabled,
    stopAutoRotate,
    tourSettings?.auto_rotate,
  ]);

  // Toggle gyroscope
  const toggleGyroscope = useCallback(async () => {
    if (!gyroscopePluginRef.current) {
      setVrError('Gyroscope not available');
      return;
    }

    try {
      if (gyroscopeEnabled) {
        gyroscopePluginRef.current.stop();
        setGyroscopeEnabled(false);
        setPersistedGyro(false);
        onGyroscopeChange?.(false);
      } else {
        stopAutoRotate();
        // Request permission on iOS 13+
        if (
          typeof (
            DeviceOrientationEvent as unknown as { requestPermission?: () => Promise<string> }
          ).requestPermission === 'function'
        ) {
          const permission = await (
            DeviceOrientationEvent as unknown as { requestPermission: () => Promise<string> }
          ).requestPermission();
          if (permission !== 'granted') {
            setVrError('Gyroscope permission denied');
            return;
          }
        }

        await gyroscopePluginRef.current.start();
        setGyroscopeEnabled(true);
        setPersistedGyro(true);
        onGyroscopeChange?.(true);
        setVrError(null);
      }
    } catch (error) {
      console.error('Gyroscope error:', error);
      setVrError('Failed to enable gyroscope');
    }
  }, [gyroscopeEnabled, onGyroscopeChange, setPersistedGyro, stopAutoRotate]);

  // Toggle stereo (VR) mode
  const toggleStereo = useCallback(async () => {
    if (!stereoPluginRef.current) {
      setVrError('VR mode not available');
      return;
    }

    try {
      if (stereoEnabled) {
        stereoPluginRef.current.stop();
        setStereoEnabled(false);
        setPersistedStereo(false);
        onVrModeChange?.(false);
      } else {
        stopAutoRotate();
        // Enter fullscreen for better VR experience
        if (containerRef.current && !document.fullscreenElement) {
          await containerRef.current.requestFullscreen?.();
        }

        stereoPluginRef.current.start();
        setStereoEnabled(true);
        setPersistedStereo(true);
        onVrModeChange?.(true);
        setVrError(null);

        // Also enable gyroscope if available
        if (gyroscopePluginRef.current && !gyroscopeEnabled && vrSupport.gyroscope) {
          try {
            await gyroscopePluginRef.current.start();
            setGyroscopeEnabled(true);
            setPersistedGyro(true);
          } catch {
            // Gyroscope optional for stereo mode
          }
        }
      }
    } catch (error) {
      console.error('Stereo mode error:', error);
      setVrError('Failed to enable VR mode');
    }
  }, [
    gyroscopeEnabled,
    onVrModeChange,
    setPersistedGyro,
    setPersistedStereo,
    stereoEnabled,
    stopAutoRotate,
    vrSupport.gyroscope,
  ]);

  // Exit stereo mode on fullscreen exit
  useEffect(() => {
    const handleFullscreenChange = () => {
      if (!document.fullscreenElement && stereoEnabled) {
        stereoPluginRef.current?.stop();
        setStereoEnabled(false);
        onVrModeChange?.(false);
      }
    };

    document.addEventListener('fullscreenchange', handleFullscreenChange);
    return () => document.removeEventListener('fullscreenchange', handleFullscreenChange);
  }, [onVrModeChange, stereoEnabled]);

  // PSV reserves the bottom 40px for its own controls whenever the navbar opens.
  const hasNavbar = tourSettings?.show_navbar !== false;
  const hasStrip = hasNavbar && (scenes?.length ?? 0) > 1;

  // Check if VR controls should be shown
  const showVrControls =
    showControls &&
    !isEditor &&
    tourSettings?.enable_vr !== false &&
    (vrSupport.gyroscope || vrSupport.stereo);

  return (
    <div className={cn('relative h-full w-full', className)}>
      {!isEditor && isViewerReady && readyViewer && (
        <RoomTools key={source.key} scene={scene} plans={plans} viewer={readyViewer} />
      )}
      {isPanoramaLoading && scene.thumbnail_url && !panoramaError && (
        <MediaImage
          key={scene.id}
          src={scene.thumbnail_url}
          className="pointer-events-none absolute inset-0 z-[1] h-full w-full object-cover blur-sm"
          alt=""
        />
      )}
      {isPanoramaLoading && !panoramaError && (
        <div
          className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-3 bg-black/50"
          role="status"
          aria-live="polite"
        >
          <Spinner size="lg" />
          <span className="text-sm font-medium text-white/80">Loading room…</span>
        </div>
      )}
      {panoramaError && (
        <div
          className="absolute inset-0 z-20 flex items-center justify-center bg-black/70 p-6 text-center"
          role="alert"
        >
          <div className="max-w-sm">
            <div className="mx-auto mb-3 flex h-12 w-12 items-center justify-center rounded-full bg-[var(--color-primary-500)]/15 text-[var(--color-primary-400)]">
              <svg
                width="24"
                height="24"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2"
                strokeLinecap="round"
                strokeLinejoin="round"
              >
                <path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z" />
                <line x1="12" y1="9" x2="12" y2="13" />
                <line x1="12" y1="17" x2="12.01" y2="17" />
              </svg>
            </div>
            <h2 className="text-lg font-semibold text-white">This room couldn’t load</h2>
            <p className="mt-1 text-sm text-white/60">
              The panorama failed to load. Check your connection and try again.
            </p>
            <Button className="mt-4" onClick={() => processSceneQueue(true)}>
              Retry
            </Button>
          </div>
        </div>
      )}
      <div
        ref={containerRef}
        className="viewer-container h-full w-full"
        data-testid="panorama-viewer"
        aria-label={scene.title ? `${scene.title} panorama viewer` : '360 panorama viewer'}
        style={{ minHeight: '400px' }}
      />

      {/* VR Controls */}
      {showVrControls && (
        <div
          className={cn(
            'absolute right-4 z-10 flex items-center gap-2',
            hasNavbar ? 'bottom-12' : 'bottom-4',
            hasStrip && sceneStrip === 'page' && 'sm:bottom-32',
            hasStrip && sceneStrip === 'embed' && 'bottom-36',
            hasStrip &&
              sceneStrip !== 'none' &&
              '[@media(min-width:640px)_and_(max-height:480px)]:right-44'
          )}
        >
          <TooltipProvider>
            {/* Gyroscope toggle */}
            {vrSupport.gyroscope && tourSettings?.enable_gyroscope !== false && (
              <Tooltip>
                <TooltipTrigger asChild>
                  <Button
                    variant={gyroscopeEnabled ? 'default' : 'secondary'}
                    size="icon"
                    onClick={toggleGyroscope}
                    aria-label={
                      gyroscopeEnabled ? 'Disable gyroscope control' : 'Enable gyroscope control'
                    }
                    aria-pressed={gyroscopeEnabled}
                    className={cn(
                      'rounded-full shadow-lg',
                      gyroscopeEnabled && 'bg-[var(--color-primary-500)]'
                    )}
                  >
                    <Smartphone className="h-5 w-5" />
                  </Button>
                </TooltipTrigger>
                <TooltipContent>
                  {gyroscopeEnabled ? 'Disable gyroscope' : 'Enable gyroscope control'}
                </TooltipContent>
              </Tooltip>
            )}

            {/* VR/Stereo mode toggle */}
            {vrSupport.stereo && (
              <Tooltip>
                <TooltipTrigger asChild>
                  <Button
                    variant={stereoEnabled ? 'default' : 'secondary'}
                    size="icon"
                    onClick={toggleStereo}
                    aria-label={stereoEnabled ? 'Exit VR mode' : 'Enter VR mode'}
                    aria-pressed={stereoEnabled}
                    className={cn(
                      'rounded-full shadow-lg',
                      stereoEnabled && 'bg-[var(--color-primary-500)]'
                    )}
                  >
                    <Glasses className="h-5 w-5" />
                  </Button>
                </TooltipTrigger>
                <TooltipContent>
                  {stereoEnabled ? 'Exit VR mode' : 'Enter VR mode (cardboard)'}
                </TooltipContent>
              </Tooltip>
            )}
          </TooltipProvider>
        </div>
      )}

      {/* VR Error message */}
      {vrError && (
        <div className="absolute top-4 left-1/2 -translate-x-1/2 z-20">
          <div className="flex items-center gap-2 rounded-lg bg-[var(--color-error-500)] px-4 py-2 text-white shadow-lg">
            <span className="text-sm">{vrError}</span>
            <button
              onClick={() => setVrError(null)}
              className="hover:opacity-80"
              aria-label="Dismiss VR error"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>
      )}

      {/* Stereo mode overlay instructions */}
      {stereoEnabled && (
        <div className="absolute top-4 left-1/2 -translate-x-1/2 z-10">
          <div className="rounded-lg bg-black/70 px-4 py-2 text-white text-sm">
            Place phone in VR headset. Tap screen to exit.
          </div>
        </div>
      )}
    </div>
  );
}
