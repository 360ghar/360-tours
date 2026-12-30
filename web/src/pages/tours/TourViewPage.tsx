import { RecipientLinks } from '@/components/features/viewer/RecipientLinks';
import { ownerShareBlock } from '@/utils/publicTour';
import { HostPanel } from '@/components/features/viewer/CoViewPanel';
import { StageRoom } from '@/components/features/StageRoom';
import { applyVariant } from '@/lib/tourGuide';
import { StreetViewExport } from '@/components/features/StreetViewExport';
import { CloneUnit } from '@/components/features/CloneUnit';
import { WorldBuilder } from '@/components/features/WorldBuilder';
import type { BuildMode } from '@/lib/tourBuild';
import { MediaImage } from '@/components/features/viewer/MediaImage';
import { readyWorlds } from '@/lib/viewerMedia';
import { WorldLayer } from '@/components/features/viewer/WorldLayer';

import { useSceneProcessing } from '@/hooks/useSceneProcessing';
import { useState, useMemo } from 'react';
import { useParams, Link, useSearchParams } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { ArrowLeft, Pencil, Share2, BarChart3, Building2 } from 'lucide-react';
import {
  Button,
  PageLoader,
  Badge,
  Card,
  CardContent,
  Tooltip,
  TooltipContent,
  TooltipProvider,
  TooltipTrigger,
} from '@/components/ui';
import { propertiesApi, toursApi } from '@/api';
import { ENABLE_AI_FEATURES, QUERY_KEYS, ROUTES } from '@/constants';
import { formatCompactNumber, formatDate } from '@/utils/format';
import { PanoramaViewer } from '@/components/features/PanoramaViewer';
import { ShareModal } from '@/components/features/ShareModal';
import { HotspotContentModal } from '@/components/features/HotspotContentModal';
import { SpatialNavigationPanel } from '@/components/features/ai/SpatialNavigationPanel';
import type { Hotspot } from '@/types';

export function TourViewPage() {
  const { id } = useParams<{ id: string }>();
  const [params] = useSearchParams();
  const [build, setBuild] = useState<BuildMode | undefined>(() =>
    params.get('review') === 'plan' ? 'floor_plan' : undefined
  );
  const [shareId, setShareId] = useState<string>();
  const shareOpen = !!id && shareId === id;
  const setShareOpen = (open: boolean) => setShareId(open ? id : undefined);
  // The scene currently shown in the hero preview (navigation hotspots switch
  // it); defaults to the first scene. Info hotspots open the content modal.
  const [style, chooseStyle] = useState({ scene: '', key: '' });
  const [previewSceneId, setPreviewSceneId] = useState<string | undefined>(undefined);
  const [previewHotspot, setPreviewHotspot] = useState<Hotspot | null>(null);

  const {
    data: tour,
    isLoading: isLoadingTour,
    isError: tourError,
  } = useQuery({
    queryKey: [QUERY_KEYS.TOUR, id],
    queryFn: () => toursApi.getTour(id!),
    enabled: !!id,
    refetchOnWindowFocus: 'always',
    refetchInterval: shareOpen ? 60000 : false,
  });

  const shareBlock = tourError ? 'Refresh the tour to check sharing.' : ownerShareBlock(tour);
  if (shareId && (shareId !== id || shareBlock)) setShareId(undefined);
  const { data: scenes, isLoading: isLoadingScenes } = useQuery({
    queryKey: [QUERY_KEYS.SCENES, id],
    queryFn: () => toursApi.getScenes(id!),
    enabled: !!id,
  });

  useSceneProcessing(id, scenes ?? []);

  // The linked listing's title. Only the owner's listings are readable here.
  const { data: properties } = useQuery({
    queryKey: [QUERY_KEYS.MY_PROPERTIES],
    queryFn: () => propertiesApi.getMyProperties(),
    enabled: tour?.property_id != null,
  });
  const propertyTitle = properties?.find(p => p.id === tour?.property_id)?.title;

  const sortedScenes = useMemo(
    () =>
      scenes
        ? scenes.filter(s => s.image_url).sort((a, b) => a.order_index - b.order_index)
        : undefined,
    [scenes]
  );

  if (isLoadingTour || isLoadingScenes) {
    return <PageLoader message="Loading tour..." />;
  }

  if (!tour) {
    return (
      <div className="flex flex-col items-center justify-center py-16">
        <h2 className="text-xl font-semibold">Tour not found</h2>
        <Link to={ROUTES.TOURS}>
          <Button variant="outline" className="mt-4">
            Back to Tours
          </Button>
        </Link>
      </div>
    );
  }

  const hiddenRooms = (scenes?.length ?? 0) - (sortedScenes?.length ?? 0);
  const firstScene = sortedScenes?.[0];
  const previewScene =
    sortedScenes?.find(s => s.id === (previewSceneId ?? params.get('scene'))) ?? firstScene;

  const variant = style.scene === previewScene?.id ? style.key : '';
  // Navigation hotspots are handled by the viewer via onSceneChange; the other
  // types (info/audio/video/link/custom) open the content modal.
  const handlePreviewHotspotClick = (hotspot: Hotspot) => {
    if (hotspot.type !== 'navigation') {
      setPreviewHotspot(hotspot);
    }
  };

  return (
    <div className="animate-fade-in space-y-6">
      {/* Header */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
        <div className="flex items-start gap-4">
          <Link to={ROUTES.TOURS}>
            <Button variant="ghost" size="icon" aria-label="Back to tours">
              <ArrowLeft className="h-5 w-5" />
            </Button>
          </Link>
          <div>
            <div className="flex flex-wrap items-center gap-2">
              <h1 className="text-2xl font-bold text-[var(--color-text-primary)]">{tour.title}</h1>
              <Badge variant={tour.status === 'published' ? 'success' : 'secondary'}>
                {tour.status}
              </Badge>
            </div>
            {shareBlock &&
              (tour.status === 'published' ||
                tour.moderation_status === 'flagged' ||
                tour.moderation_status === 'rejected') && <p role="status">{shareBlock}</p>}
            {propertyTitle && (
              <p className="mt-1 flex items-center gap-1.5 text-sm text-[var(--color-text-secondary)]">
                <Building2 className="h-4 w-4 flex-shrink-0" aria-hidden="true" />
                {propertyTitle}
              </p>
            )}
            {tour.description && (
              <p className="mt-1 text-[var(--color-text-muted)]">{tour.description}</p>
            )}
          </div>
        </div>
        <div className="flex flex-wrap items-center gap-2 lg:shrink-0">
          <Link to={`/tours/${id}/analytics`}>
            <Button variant="outline">
              <BarChart3 className="h-4 w-4" />
              Analytics
            </Button>
          </Link>
          {!shareBlock ? (
            <Button variant="outline" onClick={() => setShareOpen(true)}>
              <Share2 className="h-4 w-4" />
              Share
            </Button>
          ) : (
            <TooltipProvider>
              <Tooltip>
                <TooltipTrigger asChild>
                  <span tabIndex={0}>
                    <Button variant="outline" disabled title={shareBlock}>
                      <Share2 className="h-4 w-4" />
                      Share
                    </Button>
                  </span>
                </TooltipTrigger>
                <TooltipContent>{shareBlock}</TooltipContent>
              </Tooltip>
            </TooltipProvider>
          )}
          <Button variant="outline" asChild>
            <Link to={`/tours/${id}/edit?walkthrough=1`}>Edit walkthrough</Link>
          </Button>
          <Link to={`/tours/${id}/edit`} className="max-sm:order-first">
            <Button>
              <Pencil className="h-4 w-4" />
              Edit Tour
            </Button>
          </Link>
        </div>
      </div>

      {/* Preview */}
      <Card>
        <CardContent className="p-0">
          <div className="relative aspect-video min-h-72 w-full overflow-hidden rounded-t-xl">
            <WorldLayer
              scenes={tour.scenes}
              worlds={readyWorlds(tour)}
              standalone={!previewScene}
            />
            {previewScene ? (
              <PanoramaViewer
                scenes={sortedScenes}
                key={variant}
                scene={variant ? applyVariant(previewScene, variant) : previewScene}
                hotspots={previewScene.hotspots.filter(
                  h =>
                    h.type !== 'navigation' || sortedScenes?.some(s => s.id === h.target_scene_id)
                )}
                onSceneChange={sceneId => setPreviewSceneId(sceneId)}
                onHotspotClick={handlePreviewHotspotClick}
              />
            ) : readyWorlds(tour).length ? null : (
              <div className="flex h-full min-h-[400px] items-center justify-center bg-[var(--color-surface)]">
                <p className="text-[var(--color-text-muted)]">
                  No scenes available. Add 360° images to view the tour.
                </p>
              </div>
            )}
          </div>
          <div className="flex flex-wrap items-center gap-4 p-4 empty:hidden">
            {previewScene && sortedScenes && sortedScenes.length > 1 && (
              <label className="flex min-w-0 max-w-full flex-wrap items-center gap-2">
                Preview room
                <select
                  className="max-w-full rounded border p-2"
                  value={previewScene.id}
                  onChange={event => setPreviewSceneId(event.target.value)}
                >
                  {sortedScenes.map((scene, index) => (
                    <option key={scene.id} value={scene.id}>
                      {scene.title || 'Scene ' + (index + 1)}
                    </option>
                  ))}
                </select>
              </label>
            )}
            {previewScene && !!previewScene.assets?.variants?.length && (
              <label>
                Preview style{' '}
                <select
                  className="rounded border p-2"
                  value={variant}
                  onChange={e => chooseStyle({ scene: previewScene.id, key: e.target.value })}
                >
                  <option value="">Base view</option>
                  {previewScene.assets.variants.map(v => (
                    <option key={v.key} value={v.key}>
                      {v.label} · {v.provenance.replaceAll('_', ' ')}
                    </option>
                  ))}
                </select>
              </label>
            )}
          </div>
        </CardContent>
      </Card>

      {previewScene && !shareBlock && (
        <HostPanel
          key={'lead:' + tour.id}
          tour={tour}
          scene={previewScene.id}
          select={setPreviewSceneId}
        />
      )}

      {/* Tour Info */}
      <div className="grid grid-cols-2 gap-4 lg:grid-cols-4 lg:gap-6">
        <Card>
          <CardContent className="p-4">
            <p className="text-sm text-[var(--color-text-muted)]">Total Views</p>
            <p className="mt-1 text-2xl font-bold">{formatCompactNumber(tour.view_count)}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-sm text-[var(--color-text-muted)]">Likes</p>
            <p className="mt-1 text-2xl font-bold">{formatCompactNumber(tour.like_count)}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-sm text-[var(--color-text-muted)]">Shares</p>
            <p className="mt-1 text-2xl font-bold">{formatCompactNumber(tour.share_count)}</p>
          </CardContent>
        </Card>
        <Card>
          <CardContent className="p-4">
            <p className="text-sm text-[var(--color-text-muted)]">Scenes</p>
            <p className="mt-1 text-2xl font-bold">{scenes?.length || 0}</p>
          </CardContent>
        </Card>
      </div>

      {/* Tools */}
      {tour.status === 'draft' && (
        <Card>
          <CardContent className="space-y-4 p-5">
            <div className="flex flex-wrap items-center gap-2">
              <span>Add or resume a build</span>
              {build ? (
                <Button variant="outline" onClick={() => setBuild(undefined)}>
                  Close builder
                </Button>
              ) : (
                <>
                  <Button variant="outline" onClick={() => setBuild('video')}>
                    Video
                  </Button>
                  <Button variant="outline" onClick={() => setBuild('floor_plan')}>
                    Floor plan
                  </Button>
                  {import.meta.env.VITE_ATLAS_ENABLED === 'true' && (
                    <Button variant="outline" onClick={() => setBuild('atlas')}>
                      Atlas AI
                    </Button>
                  )}
                  <Button variant="outline" onClick={() => setBuild('map')}>
                    Map/building
                  </Button>
                </>
              )}
            </div>
            {build && (
              <WorldBuilder
                mode={build}
                tour={tour.id}
                propertyId={tour.property_id}
                onDone={() => setBuild(undefined)}
              />
            )}
          </CardContent>
        </Card>
      )}
      {(tour.moderation_status === 'none' || tour.moderation_status === 'approved') && (
        <CloneUnit key={tour.id} tour={tour.id} />
      )}
      {previewScene && <StreetViewExport tour={tour} scene={previewScene.id} />}
      {previewScene && tour.status === 'draft' && <StageRoom scene={previewScene} />}

      {ENABLE_AI_FEATURES && id && (
        <SpatialNavigationPanel
          tourId={id}
          sceneCount={sortedScenes?.length ?? 0}
          tourStatus={tour.status}
        />
      )}

      {/* Scenes Grid */}
      {sortedScenes && sortedScenes.length > 0 && (
        <div>
          <h2 className="mb-4 text-lg font-semibold">Scenes</h2>
          <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
            {sortedScenes.map(scene => (
              <Card key={scene.id} className="overflow-hidden">
                <div className="aspect-video overflow-hidden bg-[var(--color-surface)]">
                  {scene.thumbnail_url ? (
                    <MediaImage
                      src={scene.thumbnail_url}
                      alt={scene.title || 'Scene'}
                      loading="lazy"
                      className="h-full w-full object-cover"
                    />
                  ) : (
                    <MediaImage
                      src={scene.image_url}
                      alt={scene.title || 'Scene'}
                      loading="lazy"
                      className="h-full w-full object-cover"
                    />
                  )}
                </div>
                <CardContent className="p-3">
                  <p className="truncate font-medium">
                    {scene.title || `Scene ${scene.order_index + 1}`}
                  </p>
                  <p className="text-sm text-[var(--color-text-muted)]">
                    {scene.hotspots?.length || 0}{' '}
                    {scene.hotspots?.length === 1 ? 'hotspot' : 'hotspots'}
                  </p>
                </CardContent>
              </Card>
            ))}
          </div>
        </div>
      )}

      {hiddenRooms > 0 && (
        <p className="text-sm text-[var(--color-text-muted)]">
          {hiddenRooms === 1 ? '1 room has' : `${hiddenRooms} rooms have`} no picture yet: still
          processing, or processing failed. Open the editor to check.
        </p>
      )}

      {/* Tour Details */}
      <Card>
        <CardContent className="p-6">
          <h2 className="mb-4 text-lg font-semibold">Tour Details</h2>
          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            <div>
              <p className="text-sm text-[var(--color-text-muted)]">Created</p>
              <p className="font-medium">{formatDate(tour.created_at)}</p>
            </div>
            <div>
              <p className="text-sm text-[var(--color-text-muted)]">Last Updated</p>
              <p className="font-medium">{formatDate(tour.updated_at)}</p>
            </div>
            {tour.published_at && (
              <div>
                <p className="text-sm text-[var(--color-text-muted)]">Published</p>
                <p className="font-medium">{formatDate(tour.published_at)}</p>
              </div>
            )}
            <div>
              <p className="text-sm text-[var(--color-text-muted)]">Visibility</p>
              <Badge
                variant={
                  tour.visibility === 'public'
                    ? 'success'
                    : tour.visibility === 'unlisted'
                      ? 'warning'
                      : 'secondary'
                }
              >
                {tour.visibility === 'public'
                  ? 'Public'
                  : tour.visibility === 'unlisted'
                    ? 'Unlisted'
                    : 'Private'}
              </Badge>
            </div>
            <div>
              <p className="text-sm text-[var(--color-text-muted)]">Auto Rotate</p>
              <p className="font-medium">{tour.settings?.auto_rotate ? 'Enabled' : 'Disabled'}</p>
            </div>
            <div>
              <p className="text-sm text-[var(--color-text-muted)]">VR Mode</p>
              <p className="font-medium">{tour.settings?.enable_vr ? 'Enabled' : 'Disabled'}</p>
            </div>
          </div>
        </CardContent>
      </Card>

      {shareBlock && Number.isInteger(tour.user_id) && <RecipientLinks tour={tour.id} revokeOnly />}
      {/* Share Modal */}
      <ShareModal
        owner
        propertyId={tour.visibility === 'public' ? tour.property_id : null}
        open={shareOpen && !shareBlock}
        onOpenChange={setShareOpen}
        tourId={id!}
        tourTitle={tour.title}
        tourDescription={tour.description || undefined}
      />

      {/* Hotspot content modal (info/audio/video/link/custom hotspots in the preview) */}
      <HotspotContentModal
        hotspot={previewHotspot}
        open={previewHotspot !== null}
        onOpenChange={open => {
          if (!open) setPreviewHotspot(null);
        }}
      />
    </div>
  );
}
