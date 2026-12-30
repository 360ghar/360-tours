import { invalidateTourPublication } from '@/lib/tourMediaCache';
import { ownerShareBlock, moderationBlock } from '@/utils/publicTour';
import { resolveTourSettings } from '@/utils/tourSettings';
import { ScenePositionEditor } from '@/components/features/ScenePositionEditor';
import { useSceneProcessing } from '@/hooks/useSceneProcessing';
import { accountSignal } from '@/lib/accountStorage';
import { replaceHotspot } from '@/lib/hotspotCache';
import { useParams, useNavigate, useBlocker, useSearchParams } from 'react-router-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  ArrowLeft,
  Eye,
  Save,
  Settings,
  Share2,
  Trash2,
  MoreVertical,
  Archive,
  Copy,
  Upload,
  Crosshair,
  Palette,
  Map,
  Route,
  Sparkles,
  Wand2,
  Lightbulb,
  X,
} from 'lucide-react';
import {
  Button,
  PageLoader,
  Badge,
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuItem,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
  Tooltip,
  TooltipContent,
  TooltipProvider,
  TooltipTrigger,
  Sheet,
  SheetContent,
  SheetHeader,
  SheetTitle,
  SheetDescription,
} from '@/components/ui';
import { toursApi } from '@/api';
import { errorText, parseApiError } from '@/api/errors';
import { QUERY_KEYS, ROUTES } from '@/constants';
import { useAuthStore, useTourEditorStore } from '@/stores';
import { PanoramaViewer } from '@/components/features/PanoramaViewer';
import { ScenePanel } from '@/components/features/ScenePanel';
import { HotspotPanel } from '@/components/features/HotspotPanel';
import { HotspotEditorModal } from '@/components/features/HotspotEditorModal';
import { TourSettingsPanel, type TourSettingsSave } from '@/components/features/TourSettingsPanel';
import { BulkUploader } from '@/components/features/BulkUploader';
import { BrandingPanel } from '@/components/features/BrandingPanel';
import { FloorPlanEditor } from '@/components/features/FloorPlanEditor';
import { ShareModal } from '@/components/features/ShareModal';
import {
  SceneAnalysis,
  DescriptionGenerator,
  HotspotSuggestions,
  ConnectRoomsDialog,
} from '@/components/features/ai';
import { cn } from '@/utils';
import { lazy, Suspense, useEffect, useState, useCallback, useRef } from 'react';
import { useToast } from '@/hooks/useToast';
import { useIsMobile } from '@/hooks';
import { syncFloorPlans, type FloorPlanDraft } from '@/lib/floorPlanSync';
import { API_LIMITS } from '@/lib/api/limits.gen';
import type {
  BrandingSettings,
  Hotspot,
  HotspotCreateInput,
  TourUpdateInput,
  TourWithScenes,
  Tour,
} from '@/types';
import type { HotspotSuggestion } from '@/api';

const WalkthroughEditor = lazy(() => import('@/components/features/WalkthroughEditor'));

export function TourEditPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const { toast } = useToast();
  const isMobile = useIsMobile();
  const isMac = navigator.platform.includes('Mac') || navigator.userAgent.includes('Mac');

  // Local state
  const [params, setParams] = useSearchParams();
  const viewerId = useAuthStore(s => s.user?.id);
  const walkthrough = params.get('walkthrough') === '1';
  const [protectLayout, setProtectLayout] = useState(false);
  const [showPositions, setShowPositions] = useState(false);
  const [showSettings, setShowSettings] = useState(false);
  const [showDeleteDialog, setShowDeleteDialog] = useState(false);
  const [showBulkUploader, setShowBulkUploader] = useState(false);
  const [showBranding, setShowBranding] = useState(false);
  const [showFloorPlans, setShowFloorPlans] = useState(false);
  const [showSceneAnalysis, setShowSceneAnalysis] = useState(false);
  const [showDescriptions, setShowDescriptions] = useState(false);
  const [showHotspotSuggestions, setShowHotspotSuggestions] = useState(false);
  const [showConnectRooms, setShowConnectRooms] = useState(false);
  const [isPlacingHotspot, setIsPlacingHotspot] = useState(false);
  const [placementPosition, setPlacementPosition] = useState<{ yaw: number; pitch: number } | null>(
    null
  );
  const [showHotspotEditor, setShowHotspotEditor] = useState(false);
  const [editingHotspot, setEditingHotspot] = useState<Hotspot | null>(null);
  const [shareId, setShareId] = useState<string>();
  const showShare = !!id && shareId === id;
  const setShowShare = (open: boolean) => setShareId(open ? id : undefined);
  const [mobilePanel, setMobilePanel] = useState<'scenes' | 'hotspots' | null>(null);
  // True while any settings-style save (settings dialog, branding, floor
  // plans) is in flight; surfaces a saving state on the panel's Save button.
  const [isSavingSettings, setIsSavingSettings] = useState(false);

  const {
    currentTour,
    currentSceneId,
    showHotspotPanel,
    hasUnsavedChanges,
    setCurrentTour,
    setCurrentScene,
    selectHotspot,
    toggleHotspotPanel,
    updateTourDraft,
    markAsSaved,
    reset,
  } = useTourEditorStore();
  const readyScenes = (currentTour?.scenes ?? []).filter(s => s.image_url);
  const currentScene = readyScenes.find(s => s.id === currentSceneId);
  const readyIds = new Set(readyScenes.map(s => s.id));

  // Block navigation if there are unsaved changes
  const layoutLeaving = useRef(false);
  const blocker = useBlocker(
    ({ currentLocation, nextLocation }) =>
      (!layoutLeaving.current &&
        protectLayout &&
        (currentLocation.pathname !== nextLocation.pathname ||
          currentLocation.search !== nextLocation.search)) ||
      (hasUnsavedChanges && currentLocation.pathname !== nextLocation.pathname)
  );

  // Block browser close/refresh if there are unsaved changes
  useEffect(() => {
    if (!hasUnsavedChanges && !protectLayout) return;

    const handleBeforeUnload = (e: BeforeUnloadEvent) => {
      e.preventDefault();
    };

    window.addEventListener('beforeunload', handleBeforeUnload);
    return () => window.removeEventListener('beforeunload', handleBeforeUnload);
  }, [hasUnsavedChanges, protectLayout]);

  // Fetch tour data
  const {
    data: tour,
    isLoading,
    isError: tourError,
  } = useQuery({
    queryKey: [QUERY_KEYS.TOUR, id],
    queryFn: () => toursApi.getTour(id!),
    enabled: !!id,
    refetchOnWindowFocus: 'always',
    refetchInterval: showShare || showSettings ? 60000 : false,
  });

  // Fetch scenes (every page of the cursor list)
  const { data: scenes } = useQuery({
    queryKey: [QUERY_KEYS.SCENES, id],
    queryFn: () => toursApi.getScenes(id!),
    enabled: !!id,
  });

  // Floor plans come from the floor_plans table only (every page of the cursor list)
  const floorPlanOwner = accountSignal();
  const { data: floorPlans } = useQuery({
    queryKey: [QUERY_KEYS.FLOOR_PLANS, id, viewerId],
    queryFn: ({ signal }) => toursApi.getFloorPlans(id!, AbortSignal.any([floorPlanOwner, signal])),
    enabled: !!id,
  });

  const processing = useSceneProcessing(id, scenes ?? []);

  const shareBlock = tourError ? 'Refresh the tour to check sharing.' : ownerShareBlock(tour);
  const review = moderationBlock(tour);
  if (shareId && (shareId !== id || shareBlock)) setShareId(undefined);

  // Keep owner projection URLs and scene data intact when applying a mutation receipt.
  const refreshPublication = useCallback(
    (saved: Tour) => {
      if (saved.id !== id) return;
      queryClient.setQueryData<TourWithScenes>([QUERY_KEYS.TOUR, id], old =>
        old?.id === saved.id && old.user_id === saved.user_id
          ? {
              ...old,
              status: saved.status,
              visibility: saved.visibility,
              is_public: saved.is_public,
              moderation_status: saved.moderation_status,
            }
          : old
      );
      invalidateTourPublication(queryClient, id);
    },
    [id, queryClient]
  );

  // Update tour mutation
  const updateMutation = useMutation({
    mutationFn: () => {
      if (!currentTour) throw new Error('No tour to update');
      // `status` is not a writable field: publish and unpublish change it.
      // A cleared description goes as an explicit null (an omitted key keeps the old text).
      return toursApi.updateTour(currentTour.id, {
        title: currentTour.title,
        description: currentTour.description ?? null,
        visibility: currentTour.visibility,
        settings: currentTour.settings ?? undefined,
      });
    },
    onSuccess: saved => {
      markAsSaved();
      refreshPublication(saved);
      toast('success', 'Your changes have been saved successfully.', { title: 'Tour saved' });
    },
    onError: error => {
      toast('error', errorText(error, 'Something went wrong. Please try again.'), {
        title: 'Failed to save',
      });
    },
  });

  // Keyboard shortcuts
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      if (walkthrough) {
        if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') e.preventDefault();
        return;
      }
      // Save should work even inside input fields.
      // Ctrl/Cmd + S to save
      if ((e.ctrlKey || e.metaKey) && e.key === 's') {
        e.preventDefault();
        if (hasUnsavedChanges) {
          updateMutation.mutate();
        }
        return;
      }

      // Ignore remaining shortcuts if user is typing in an input field
      const target = e.target as HTMLElement;
      if (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.isContentEditable) {
        return;
      }

      // Escape to deselect scene or exit hotspot placement mode
      if (e.key === 'Escape') {
        if (isPlacingHotspot) {
          setIsPlacingHotspot(false);
        } else if (currentSceneId) {
          setCurrentScene(null);
        }
      }
      // 'H' to toggle hotspot placement mode
      if (e.key === 'h' || e.key === 'H') {
        if (currentSceneId) {
          setIsPlacingHotspot(prev => !prev);
        }
      }
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [
    walkthrough,
    currentSceneId,
    hasUnsavedChanges,
    isPlacingHotspot,
    setCurrentScene,
    updateMutation,
  ]);

  // Publish tour mutation
  const publishMutation = useMutation({
    mutationFn: () => toursApi.publishTour(id!),
    onSuccess: saved => {
      refreshPublication(saved);
      // Sync the toolbar immediately instead of waiting for the refetch:
      // publish only succeeds from a clean state (blocked while unsaved
      // changes exist), so patch the store's status without dirtying the
      // draft, then mark as saved so the badge stays accurate.
      const editorState = useTourEditorStore.getState();
      if (editorState.currentTour?.id === id && !editorState.hasUnsavedChanges) {
        editorState.updateTourDraft({ status: saved.status, visibility: saved.visibility });
        editorState.markAsSaved();
      }
      const blocked = ownerShareBlock(saved);
      if (blocked) toast('warning', blocked);
      else {
        toast('success', 'Your tour is now live and can be shared.', { title: 'Tour published' });
        setShowShare(true);
      }
    },
    onError: error => {
      // A 409 can also mean the review moved the draft into moderation.
      invalidateTourPublication(queryClient, id);
      toast('error', errorText(error, 'Something went wrong. Please try again.'), {
        title: 'Failed to publish',
      });
    },
  });

  // Unpublish tour mutation
  const unpublishMutation = useMutation({
    mutationFn: () => toursApi.unpublishTour(id!),
    onSuccess: saved => {
      refreshPublication(saved);
      // Same immediate toolbar sync as publish; skipped when the user has
      // local draft edits so the save flow stays authoritative.
      const editorState = useTourEditorStore.getState();
      if (editorState.currentTour?.id === id && !editorState.hasUnsavedChanges) {
        editorState.updateTourDraft({ status: 'draft' });
        editorState.markAsSaved();
      }
      queryClient.removeQueries({ queryKey: ['public-tour', id] });
      setShowShare(false);
      toast('success', 'Your tour has been set to draft.', { title: 'Tour unpublished' });
    },
    onError: error => {
      toast('error', errorText(error, 'Something went wrong. Please try again.'), {
        title: 'Failed to unpublish',
      });
    },
  });

  // Duplicate tour mutation
  const duplicateMutation = useMutation({
    mutationFn: () => toursApi.duplicateTour(id!),
    onSuccess: duplicatedTour => {
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
      toast('success', 'A copy of your tour has been created.', { title: 'Tour duplicated' });
      navigate(`${ROUTES.TOURS}/${duplicatedTour.id}/edit`);
    },
    onError: error => {
      toast('error', errorText(error, 'Could not duplicate the tour. Please try again.'), {
        title: 'Duplicate failed',
      });
    },
  });

  // Delete tour mutation
  const deleteMutation = useMutation({
    mutationFn: () => toursApi.deleteTour(id!),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
      toast('success', 'Your tour has been permanently deleted.', { title: 'Tour deleted' });
      navigate(ROUTES.TOURS);
    },
    onError: error => {
      toast('error', errorText(error, 'Could not delete the tour. Please try again.'), {
        title: 'Delete failed',
      });
    },
  });

  // Persist tour fields (PATCH) and mirror the server's answer into the editor
  // store. The server deep-merges `settings` (an omitted key keeps its stored
  // value, a null key is removed), so its response is the truth for the store.
  // Throws on failure and leaves the store untouched: the caller keeps its
  // dialog open so the user can retry.
  const persistTourFields = useCallback(
    async (patch: TourUpdateInput) => {
      if (!currentTour) return;
      setIsSavingSettings(true);
      try {
        const saved = await toursApi.updateTour(currentTour.id, patch);
        if (useTourEditorStore.getState().currentTour?.id !== saved.id) return;
        updateTourDraft({
          title: saved.title,
          description: saved.description,
          visibility: saved.visibility,
          settings: saved.settings,
          property_id: saved.property_id,
        });
        markAsSaved();
        refreshPublication(saved);
      } finally {
        setIsSavingSettings(false);
      }
    },
    [currentTour, refreshPublication, updateTourDraft, markAsSaved]
  );

  // After a partial save, a retry must not overwrite newer settings on another device.
  const appliedSettings = useRef<string | null>(null);
  useEffect(() => {
    if (!showSettings) appliedSettings.current = null;
  }, [showSettings]);
  const handleSettingsSave = async (save: TourSettingsSave) => {
    if (!currentTour || currentTour.id !== id) return;
    const owner = accountSignal();
    const { property_id, propertyChanged, ...fields } = save;
    const signature = JSON.stringify([id, fields]);
    try {
      const previous = resolveTourSettings(currentTour.settings);
      const settings = Object.fromEntries(
        Object.entries(save.settings).filter(
          ([name, value]) => value !== (previous[name as keyof typeof previous] ?? null)
        )
      );
      const patch: TourUpdateInput = {
        ...(save.title !== currentTour.title ? { title: save.title } : {}),
        ...(save.description !== (currentTour.description || null)
          ? { description: save.description }
          : {}),
        ...(save.visibility !== currentTour.visibility ? { visibility: save.visibility } : {}),
        ...(Object.keys(settings).length ? { settings } : {}),
      };
      if (Object.keys(patch).length && appliedSettings.current !== signature) {
        await persistTourFields(patch);
        appliedSettings.current = signature;
      }
      if (owner.aborted || useTourEditorStore.getState().currentTour?.id !== id) return;
      if (propertyChanged && property_id !== (currentTour.property_id ?? null)) {
        setIsSavingSettings(true);
        const linked = await toursApi.setTourProperty(id, property_id);
        if (owner.aborted || useTourEditorStore.getState().currentTour?.id !== id) return;
        await queryClient.cancelQueries({ queryKey: [QUERY_KEYS.TOUR, id] });
        if (owner.aborted || useTourEditorStore.getState().currentTour?.id !== id) return;
        queryClient.setQueryData<typeof currentTour>([QUERY_KEYS.TOUR, id], old =>
          old ? { ...old, property_id: linked.property_id } : old
        );
        useTourEditorStore.setState(state => ({
          currentTour: state.currentTour
            ? { ...state.currentTour, property_id: linked.property_id }
            : null,
        }));
        void queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
      }
      toast('success', 'Tour settings have been updated.', { title: 'Settings saved' });
      setShowSettings(false);
    } catch (error) {
      if (owner.aborted) return;
      const code = parseApiError(error).code;
      toast(
        'error',
        code === 'PROPERTY_NOT_FOUND'
          ? 'That property was not found.'
          : code === 'PROPERTY_OWNERSHIP_REQUIRED'
            ? 'You can link a tour only to a property that you own.'
            : errorText(error, 'Could not save settings. Please try again.'),
        { title: 'Failed to save settings' }
      );
    } finally {
      setIsSavingSettings(false);
    }
  };

  // Owner preview uses the authenticated tour view so drafts still play.
  // `/view/:id` is public-only and rejects unpublished tours.
  const handlePreview = useCallback(() => {
    if (!id) return;
    window.open(`/tours/${id}`, '_blank');
  }, [id]);

  // Handle position click for hotspot placement
  const handlePositionClick = useCallback(
    (position: { yaw: number; pitch: number }) => {
      if (isPlacingHotspot && currentSceneId) {
        setEditingHotspot(null);
        setPlacementPosition(position);
        setShowHotspotEditor(true);
        setIsPlacingHotspot(false);
      }
    },
    [isPlacingHotspot, currentSceneId]
  );

  const handleEditorHotspotClick = useCallback(
    (hotspot: Hotspot) => {
      selectHotspot(hotspot.id);
      if (!useTourEditorStore.getState().showHotspotPanel) {
        useTourEditorStore.getState().toggleHotspotPanel();
      }
      setPlacementPosition(null);
      setEditingHotspot(hotspot);
      setShowHotspotEditor(true);
    },
    [selectHotspot]
  );

  // Handle hotspot editor close
  const handleHotspotEditorClose = useCallback((open: boolean) => {
    setShowHotspotEditor(open);
    if (!open) {
      setPlacementPosition(null);
      setEditingHotspot(null);
    }
  }, []);

  // Marker listeners remount when their query updates. Serialize saves in
  // the editor so a slow earlier response cannot overwrite a later drag.
  const markerMoves = useRef(new globalThis.Map<string, Promise<void>>());
  const handleHotspotDrag = useCallback(
    async (hotspotId: string, position: { yaw: number; pitch: number }) => {
      if (!id) return;
      const owner = accountSignal();
      const pending = markerMoves.current;
      const save = async () => {
        if (owner.aborted) return;
        try {
          const saved = await toursApi.updateHotspotPosition(hotspotId, position);
          if (owner.aborted) return;
          await replaceHotspot(queryClient, id, saved);
          if (!owner.aborted)
            toast('success', 'Position updated successfully.', { title: 'Hotspot moved' });
        } catch (error) {
          if (!owner.aborted)
            toast('error', errorText(error, 'Could not update hotspot position.'), {
              title: 'Failed to move hotspot',
            });
        }
      };
      const next = (pending.get(hotspotId) ?? Promise.resolve()).then(save);
      pending.set(hotspotId, next);
      await next;
      if (pending.get(hotspotId) === next) pending.delete(hotspotId);
    },
    [id, queryClient, toast]
  );

  const handleBrandingSave = useCallback(
    (branding: BrandingSettings) => {
      persistTourFields({ settings: { branding } })
        .then(() => {
          toast('success', 'Branding has been applied to this tour.', { title: 'Branding saved' });
        })
        .catch(error => {
          toast(
            'error',
            error instanceof Error ? error.message : 'Could not save branding. Please try again.',
            { title: 'Failed to save branding' }
          );
        });
    },
    [persistTourFields, toast]
  );

  // Floor plans are rows of the floor_plans table: write them through the
  // floor-plan routes, never through `settings`.
  const handleFloorPlansSave = useCallback(
    async (drafts: FloorPlanDraft[], signal: AbortSignal) => {
      if (!id || signal.aborted) return;
      try {
        await syncFloorPlans(id, floorPlans ?? [], drafts, signal);
        if (signal.aborted) return;
        toast('success', 'Floor plan navigation has been updated.', { title: 'Floor plans saved' });
      } finally {
        // Reload partial writes only for the account that initiated the save.
        if (!signal.aborted) {
          void queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.FLOOR_PLANS, id, viewerId] });
          invalidateTourPublication(queryClient, id);
        }
      }
    },
    [id, floorPlans, viewerId, queryClient, toast]
  );

  const handleApplySceneAnalysis = useCallback(
    async (updates: Array<{ scene_id: string; title?: string; description?: string }>) => {
      if (updates.length === 0) return;

      const results = await Promise.allSettled(
        updates.map(update =>
          toursApi.updateScene(update.scene_id, {
            title: update.title?.slice(0, API_LIMITS.scene.titleMax),
            description: update.description?.slice(0, API_LIMITS.scene.descriptionMax),
          })
        )
      );

      // Always refresh the scenes query so the successful updates are
      // reflected in the UI even when some updates failed.
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, id] });

      const succeeded = results.filter(r => r.status === 'fulfilled').length;
      const failed = results.length - succeeded;

      if (failed === 0) {
        toast('success', `${updates.length} scene${updates.length === 1 ? '' : 's'} updated.`, {
          title: 'AI suggestions applied',
        });
      } else if (succeeded === 0) {
        toast('error', 'Could not apply AI scene suggestions.', {
          title: 'Failed to update scenes',
        });
      } else {
        toast('warning', `${succeeded} of ${updates.length} scenes updated, ${failed} failed.`, {
          title: 'Partially applied',
        });
      }
    },
    [id, queryClient, toast]
  );

  // Draws a plan from the tour's analyzed rooms and doorway links. The server
  // owns the layout, so refetch rather than guessing at the new row.
  const handleGenerateFloorPlan = useCallback(
    async (signal: AbortSignal) => {
      if (!id || signal.aborted) return;
      await toursApi.generateFloorPlan(id, signal);
      if (signal.aborted) return;
      await queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.FLOOR_PLANS, id, viewerId] });
      if (signal.aborted) return;
      toast('success', 'An estimated floor plan was added. Move the markers to fine-tune it.', {
        title: 'Floor plan generated',
      });
    },
    [id, viewerId, queryClient, toast]
  );
  // AI doorway linking rewrites the tour's navigation hotspots, which the
  // editor reads through the scenes query, so refresh that and the tour itself.
  const handleRoomsConnected = useCallback(() => {
    queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, id] });
    queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.TOUR, id] });
  }, [id, queryClient]);

  const handleApplyDescriptions = useCallback(
    async (descriptions: Record<string, string>) => {
      const entries = Object.entries(descriptions);
      if (entries.length === 0) return;

      const results = await Promise.allSettled(
        entries.map(([sceneId, description]) =>
          toursApi.updateScene(sceneId, {
            description: description.slice(0, API_LIMITS.scene.descriptionMax),
          })
        )
      );

      // Always refresh the scenes query so successful descriptions persist in
      // the UI even when some updates failed.
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, id] });

      const succeeded = results.filter(r => r.status === 'fulfilled').length;
      const failed = results.length - succeeded;

      if (failed === 0) {
        toast(
          'success',
          `${entries.length} description${entries.length === 1 ? '' : 's'} applied.`,
          {
            title: 'Descriptions updated',
          }
        );
      } else if (succeeded === 0) {
        toast('error', 'Could not apply AI descriptions.', {
          title: 'Failed to update descriptions',
        });
      } else {
        toast(
          'warning',
          `${succeeded} of ${entries.length} descriptions applied, ${failed} failed.`,
          {
            title: 'Partially applied',
          }
        );
      }
    },
    [id, queryClient, toast]
  );

  const handleApplyHotspotSuggestions = useCallback(
    async (sceneId: string, suggestions: HotspotSuggestion[]) => {
      if (!sceneId) return;
      if (suggestions.length === 0) return;

      // The server only returns valid suggestions; this guard keeps one stale or
      // malformed row (a target scene deleted since, a position out of range) from
      // failing the whole apply.
      const sceneIds = new Set((currentTour?.scenes ?? []).map(scene => scene.id));
      const applicable = suggestions.filter(
        suggestion =>
          suggestion.type !== 'navigation' ||
          (!!suggestion.target_scene_id &&
            suggestion.target_scene_id !== sceneId &&
            sceneIds.has(suggestion.target_scene_id))
      );

      const results = await Promise.allSettled(
        applicable.map(suggestion => {
          const title = suggestion.suggested_title?.slice(0, API_LIMITS.hotspot.titleMax);
          const text = suggestion.reasoning.slice(0, API_LIMITS.hotspot.descriptionMax);
          const payload: HotspotCreateInput = {
            type: suggestion.type,
            position: {
              yaw: Math.max(-180, Math.min(180, suggestion.position.yaw)),
              pitch: Math.max(-90, Math.min(90, suggestion.position.pitch)),
            },
            ...(suggestion.type === 'navigation' && suggestion.target_scene_id
              ? { target_scene_id: suggestion.target_scene_id }
              : {}),
            ...(title ? { title } : {}),
            icon_name: suggestion.type === 'navigation' ? 'arrow-right' : 'info',
            icon_color: suggestion.type === 'navigation' ? '#FF5733' : '#10b981',
            icon_size: 32,
            // Navigation content is empty (its label is the title). Info content holds the text.
            ...(suggestion.type === 'info' && text ? { content: { text } } : {}),
          };

          return toursApi.createHotspot(sceneId, payload);
        })
      );

      // Always refresh the scenes query so successfully added hotspots appear
      // in the viewer and panels even when some suggestions failed.
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, id] });

      const succeeded = results.filter(r => r.status === 'fulfilled').length;
      const failed = results.length - succeeded;

      if (failed === 0) {
        toast(
          'success',
          `${applicable.length} hotspot${applicable.length === 1 ? '' : 's'} added.`,
          {
            title: 'AI hotspots applied',
          }
        );
      } else if (succeeded === 0) {
        toast('error', 'Could not add AI hotspot suggestions.', {
          title: 'Failed to add hotspots',
        });
      } else {
        toast('warning', `${succeeded} of ${applicable.length} hotspots added, ${failed} failed.`, {
          title: 'Partially applied',
        });
      }
    },
    [id, currentTour?.scenes, queryClient, toast]
  );

  // Reset the editor only when leaving this editor instance or switching tour IDs.
  useEffect(() => {
    return () => reset();
  }, [id, reset]);

  // Initialize tour in store — but only when the store doesn't already hold
  // this tour, so that query refetches don't clobber local optimistic edits.
  useEffect(() => {
    if (tour && scenes && tour.id === id) {
      const currentTour = useTourEditorStore.getState().currentTour;
      if (!currentTour || currentTour.id !== tour.id) {
        setCurrentTour({ ...tour, scenes });
      }
    }
  }, [id, tour, scenes, setCurrentTour]);

  // Keep the store's scenes array in sync with the [SCENES, tourId] query.
  // Scene/hotspot mutations (create/update/delete/reorder, drag, AI applies)
  // persist through toursApi and only invalidate this query, so without this
  // merge the editor UI (viewer markers, ScenePanel, HotspotPanel, scene-delete
  // recovery) would stay stale until a full reload. Scenes are a separate
  // array from tour-level draft edits, so a plain replacement is safe even
  // while unsaved tour changes exist.
  useEffect(() => {
    if (!scenes) return;
    const editorState = useTourEditorStore.getState();
    if (!editorState.currentTour || editorState.currentTour.id !== id) return;
    editorState.mergeScenes(scenes);
  }, [id, scenes]);

  // Sync server-confirmed tour fields (publish/unpublish/settings saves) into
  // the store once no draft edits are in flight, so the toolbar status badge
  // and Publish/Unpublish button never go stale — including the edge case of
  // unpublishing while dirty and saving afterwards. Draft edits and the scene
  // selection are never clobbered (the guard above plus scene-scoped merges).
  useEffect(() => {
    if (!tour || hasUnsavedChanges) return;
    const editorState = useTourEditorStore.getState();
    const storeTour = editorState.currentTour;
    if (!storeTour || storeTour.id !== tour.id) return;
    const changed =
      storeTour.status !== tour.status ||
      storeTour.property_id !== tour.property_id ||
      storeTour.visibility !== tour.visibility ||
      storeTour.title !== tour.title ||
      storeTour.description !== tour.description ||
      storeTour.settings !== tour.settings;
    if (!changed) return;
    editorState.updateTourDraft({
      status: tour.status,
      property_id: tour.property_id,
      visibility: tour.visibility,
      title: tour.title,
      description: tour.description,
      settings: tour.settings,
    });
    editorState.markAsSaved();
  }, [tour, hasUnsavedChanges]);

  // Preserve an explicit Escape deselection. Select the first ready scene
  // when uploads finish or the previously selected scene disappears.
  const firstReady = readyScenes[0]?.id;
  const previouslyReady = useRef<string | undefined>(undefined);
  useEffect(() => {
    if (
      (currentSceneId && !currentScene) ||
      (!currentSceneId && firstReady && !previouslyReady.current)
    ) {
      setCurrentScene(firstReady ?? null);
    }
    previouslyReady.current = firstReady;
  }, [currentSceneId, currentScene, firstReady, setCurrentScene]);

  const publishDisabledReason =
    review ??
    (hasUnsavedChanges
      ? 'Save changes before publishing.'
      : !readyScenes.length && !tour?.worlds?.some(w => w.status === 'ready')
        ? 'Add a ready scene or a ready 3D world before publishing.'
        : null);

  if (isLoading) {
    return <PageLoader message="Loading tour..." />;
  }

  if (!tour) {
    return (
      <div className="flex flex-col items-center justify-center py-16">
        <h2 className="text-xl font-semibold">Tour not found</h2>
        <Button variant="outline" className="mt-4" onClick={() => navigate(ROUTES.TOURS)}>
          Back to Tours
        </Button>
      </div>
    );
  }

  return (
    <TooltipProvider>
      <div className="flex h-[calc(100vh-4rem)] flex-col">
        {/* Editor Header */}
        <div
          className="flex flex-col gap-2 border-b border-[var(--color-border)] bg-[var(--color-background)] px-4 py-3"
          data-testid="toolbar"
        >
          {/* On a phone the tour name has its own line. The buttons follow the status and drop
              below it when it is long. */}
          <div className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-x-2 gap-y-1 sm:gap-x-4">
            <Tooltip>
              <TooltipTrigger asChild>
                <Button
                  variant="ghost"
                  size="icon-sm"
                  className="sm:row-span-2"
                  onClick={() => navigate(ROUTES.TOURS)}
                  aria-label="Back to tours"
                >
                  <ArrowLeft className="h-5 w-5" />
                </Button>
              </TooltipTrigger>
              <TooltipContent>Back to Tours</TooltipContent>
            </Tooltip>
            <div className="max-sm:col-span-2">
              <h1 className="line-clamp-2 font-semibold text-[var(--color-text-primary)]">
                {currentTour?.title || tour.title}
              </h1>
              {shareBlock && (tour.status === 'published' || review) && (
                <p role="status">{shareBlock}</p>
              )}
            </div>
            <div className="col-span-3 flex flex-wrap items-center gap-2 sm:contents">
              <div className="flex flex-wrap items-center gap-2 text-sm text-[var(--color-text-muted)] sm:col-start-2">
                <Badge variant={currentTour?.status === 'published' ? 'success' : 'secondary'}>
                  {currentTour?.status || tour.status}
                </Badge>
                {hasUnsavedChanges && <Badge variant="warning">Unsaved changes</Badge>}
                <span className="whitespace-nowrap">{currentTour?.scenes?.length || 0} scenes</span>
                <span className="hidden text-xs sm:inline">{isMac ? '⌘S' : 'Ctrl+S'} to save</span>
              </div>

              <div className="ml-auto flex items-center gap-2 sm:col-start-3 sm:row-span-2 sm:row-start-1">
                <Button
                  size="sm"
                  isLoading={updateMutation.isPending}
                  onClick={() => updateMutation.mutate()}
                  disabled={!hasUnsavedChanges || updateMutation.isPending}
                  data-testid="save-button"
                >
                  <Save className="h-4 w-4" />
                  <span className="sr-only sm:not-sr-only">Save</span>
                </Button>

                {!shareBlock && currentTour?.status === 'published' && (
                  <Button
                    variant="outline"
                    size="sm"
                    onClick={() => setShowShare(true)}
                    data-testid="share-button"
                  >
                    <Share2 className="h-4 w-4" />
                    <span className="sr-only sm:not-sr-only">Share</span>
                  </Button>
                )}

                {currentTour?.status !== 'published' && (
                  <Tooltip>
                    <TooltipTrigger asChild>
                      <span
                        className="inline-flex"
                        tabIndex={publishDisabledReason ? 0 : undefined}
                      >
                        <Button
                          variant="success"
                          size="sm"
                          isLoading={publishMutation.isPending}
                          onClick={() => publishMutation.mutate()}
                          disabled={
                            !!publishDisabledReason ||
                            publishMutation.isPending ||
                            updateMutation.isPending
                          }
                          data-testid="publish-button"
                        >
                          Publish
                        </Button>
                      </span>
                    </TooltipTrigger>
                    <TooltipContent>{publishDisabledReason || 'Publish tour'}</TooltipContent>
                  </Tooltip>
                )}

                {/* Let the selected dialog own the pointer lock. Two overlapping
                  modal locks can leave the editor inert after the dialog closes. */}
                <DropdownMenu modal={false}>
                  <DropdownMenuTrigger asChild>
                    <Button variant="ghost" size="icon-sm" aria-label="More tour actions">
                      <MoreVertical className="h-4 w-4" />
                    </Button>
                  </DropdownMenuTrigger>
                  <DropdownMenuContent align="end">
                    <DropdownMenuItem onClick={() => setShowBranding(true)}>
                      <Palette className="h-4 w-4" />
                      Branding
                    </DropdownMenuItem>
                    <DropdownMenuItem onClick={() => setShowFloorPlans(true)}>
                      <Map className="h-4 w-4" />
                      Floor Plans
                    </DropdownMenuItem>
                    <DropdownMenuSeparator />
                    <DropdownMenuItem onClick={() => setShowSceneAnalysis(true)}>
                      <Sparkles className="h-4 w-4" />
                      AI Scene Analysis
                    </DropdownMenuItem>
                    <DropdownMenuItem onClick={() => setShowDescriptions(true)}>
                      <Wand2 className="h-4 w-4" />
                      AI Descriptions
                    </DropdownMenuItem>
                    <DropdownMenuItem
                      onClick={() => setShowHotspotSuggestions(true)}
                      disabled={!currentScene}
                    >
                      <Lightbulb className="h-4 w-4" />
                      AI Hotspots
                    </DropdownMenuItem>
                    <DropdownMenuItem
                      onClick={() => setShowConnectRooms(true)}
                      disabled={!currentTour || readyScenes.length < 2}
                    >
                      <Route className="h-4 w-4" />
                      Connect Rooms with AI
                    </DropdownMenuItem>
                    <DropdownMenuSeparator />
                    <DropdownMenuItem
                      onClick={() => duplicateMutation.mutate()}
                      disabled={duplicateMutation.isPending}
                    >
                      <Copy className="h-4 w-4" />
                      Duplicate Tour
                    </DropdownMenuItem>
                    <DropdownMenuItem onClick={() => navigate(`${ROUTES.TOURS}/${id}/analytics`)}>
                      <Archive className="h-4 w-4" />
                      View Analytics
                    </DropdownMenuItem>
                    <DropdownMenuSeparator />
                    <DropdownMenuItem
                      className="text-[var(--color-error-500)]"
                      onClick={() => setShowDeleteDialog(true)}
                    >
                      <Trash2 className="h-4 w-4" />
                      Delete Tour
                    </DropdownMenuItem>
                  </DropdownMenuContent>
                </DropdownMenu>
              </div>
            </div>
          </div>

          <div className="-mx-2 flex items-center gap-1 overflow-x-auto">
            <Tooltip>
              <TooltipTrigger asChild>
                <Button variant="ghost" size="sm" onClick={() => setShowBulkUploader(true)}>
                  <Upload className="h-4 w-4" />
                  Upload
                </Button>
              </TooltipTrigger>
              <TooltipContent>Bulk upload 360° images</TooltipContent>
            </Tooltip>

            <Tooltip>
              <TooltipTrigger asChild>
                <Button
                  variant={showHotspotPanel ? 'secondary' : 'ghost'}
                  size="sm"
                  onClick={toggleHotspotPanel}
                  disabled={!currentScene}
                  aria-pressed={showHotspotPanel}
                  data-testid="hotspots-panel-toggle"
                >
                  <Crosshair className="h-4 w-4" />
                  Hotspots
                </Button>
              </TooltipTrigger>
              <TooltipContent>Show or hide the hotspot list</TooltipContent>
            </Tooltip>

            <Tooltip>
              <TooltipTrigger asChild>
                <Button variant="ghost" size="sm" onClick={handlePreview}>
                  <Eye className="h-4 w-4" />
                  Preview
                </Button>
              </TooltipTrigger>
              <TooltipContent>Open tour in new tab</TooltipContent>
            </Tooltip>

            <Button
              variant="ghost"
              size="sm"
              disabled={
                viewerId == null ||
                viewerId !== tour.user_id ||
                hasUnsavedChanges ||
                updateMutation.isPending
              }
              onClick={() => {
                const next = new URLSearchParams(params);
                layoutLeaving.current = false;
                next.set('walkthrough', '1');
                setParams(next, { replace: true });
              }}
            >
              Walkthrough
            </Button>
            <Button variant="ghost" size="sm" onClick={() => setShowPositions(true)}>
              <Map className="h-4 w-4" />
              Positions
            </Button>
            <Tooltip>
              <TooltipTrigger asChild>
                <Button variant="ghost" size="sm" onClick={() => setShowSettings(true)}>
                  <Settings className="h-4 w-4" />
                  Settings
                </Button>
              </TooltipTrigger>
              <TooltipContent>Tour settings & embed code</TooltipContent>
            </Tooltip>
            {currentTour?.status === 'published' && (
              <Button
                variant="ghost"
                size="sm"
                isLoading={unpublishMutation.isPending}
                onClick={() => unpublishMutation.mutate()}
                disabled={unpublishMutation.isPending || updateMutation.isPending}
              >
                Unpublish
              </Button>
            )}
          </div>
        </div>

        {/* Editor Content */}
        <div className="flex flex-1 overflow-hidden">
          {/* Scene Panel */}
          {!isMobile && (
            <ScenePanel
              processing={processing}
              tourId={id!}
              scenes={currentTour?.scenes || []}
              currentSceneId={currentSceneId}
              onSceneSelect={setCurrentScene}
            />
          )}

          {/* Viewer */}
          <div className="flex-1 relative">
            {currentScene ? (
              <>
                <PanoramaViewer
                  scene={currentScene}
                  hotspots={currentScene.hotspots.filter(
                    h =>
                      h.type !== 'navigation' ||
                      (!!h.target_scene_id && readyIds.has(h.target_scene_id))
                  )}
                  isEditor
                  onPositionClick={handlePositionClick}
                  onHotspotDrag={handleHotspotDrag}
                  onHotspotSelect={selectHotspot}
                  onHotspotClick={handleEditorHotspotClick}
                  onSceneChange={setCurrentScene}
                />
                {/* Hotspot Placement Mode Indicator & Toggle */}
                <div className="absolute top-4 left-1/2 -translate-x-1/2 z-10 flex items-center gap-2">
                  {isPlacingHotspot && (
                    <Button
                      variant="outline"
                      size="sm"
                      onClick={() => setIsPlacingHotspot(false)}
                      className="shadow-lg"
                    >
                      <X className="h-4 w-4" />
                      Cancel
                    </Button>
                  )}
                  <Tooltip>
                    <TooltipTrigger asChild>
                      <Button
                        variant={isPlacingHotspot ? 'default' : 'secondary'}
                        size="sm"
                        onClick={() => setIsPlacingHotspot(!isPlacingHotspot)}
                        data-testid="place-hotspot-button"
                        className={cn(
                          'shadow-lg',
                          isPlacingHotspot && 'bg-[var(--color-primary-500)] animate-pulse'
                        )}
                      >
                        <Crosshair className="h-4 w-4" />
                        {isPlacingHotspot
                          ? isMobile
                            ? 'Tap to place'
                            : 'Click to place'
                          : 'Add Hotspot'}
                      </Button>
                    </TooltipTrigger>
                    <TooltipContent>
                      {isPlacingHotspot
                        ? isMobile
                          ? 'Tap on the panorama to place a hotspot (Cancel to exit)'
                          : 'Click on the panorama to place a hotspot (Esc to cancel)'
                        : 'Enable hotspot placement mode (H)'}
                    </TooltipContent>
                  </Tooltip>
                </div>
                {/* Mobile hint banner while placing a hotspot */}
                {isPlacingHotspot && isMobile && (
                  <div className="absolute top-16 left-1/2 -translate-x-1/2 z-10 rounded-full bg-[var(--color-primary-500)] px-3 py-1 text-xs font-medium text-white shadow-lg">
                    Tap anywhere on the panorama to drop a hotspot
                  </div>
                )}
              </>
            ) : (
              <div className="flex h-full items-center justify-center bg-[var(--color-surface)]">
                <div className="text-center">
                  <p className="text-[var(--color-text-muted)]">
                    {currentTour?.scenes?.length
                      ? readyScenes.length
                        ? 'Select a scene to view'
                        : 'No scenes are ready yet.'
                      : 'No scenes yet. Upload 360° images to get started.'}
                  </p>
                  {!currentTour?.scenes?.length && (
                    <Button className="mt-4" onClick={() => setShowBulkUploader(true)}>
                      <Upload className="h-4 w-4" />
                      Upload panoramas
                    </Button>
                  )}
                </div>
              </div>
            )}

            {isMobile && (
              <div className="absolute bottom-4 left-1/2 z-10 flex -translate-x-1/2 gap-2 rounded-lg border border-[var(--color-border)] bg-[var(--color-surface-elevated)] p-1 shadow-lg">
                <Button
                  variant="secondary"
                  size="sm"
                  onClick={() => setMobilePanel('scenes')}
                  aria-label="Open scenes panel"
                >
                  Scenes
                </Button>
                <Button
                  variant="secondary"
                  size="sm"
                  onClick={() => setMobilePanel('hotspots')}
                  disabled={!currentScene}
                  aria-label="Open hotspots panel"
                >
                  Hotspots
                </Button>
              </div>
            )}
          </div>

          {/* Hotspot Panel */}
          {!isMobile && showHotspotPanel && currentScene && (
            <HotspotPanel
              sceneId={currentScene.id}
              hotspots={currentScene.hotspots || []}
              scenes={readyScenes}
            />
          )}
        </div>

        {/* Mobile editor panels */}
        {isMobile && (
          <>
            <Sheet
              open={mobilePanel === 'scenes'}
              onOpenChange={open => setMobilePanel(open ? 'scenes' : null)}
            >
              <SheetContent
                side="left"
                className="w-[min(20rem,100vw)] p-0"
                showCloseButton={false}
              >
                <SheetHeader className="sr-only">
                  <SheetTitle>Scenes</SheetTitle>
                  <SheetDescription>
                    Select, upload, delete, and reorder tour scenes.
                  </SheetDescription>
                </SheetHeader>
                <ScenePanel
                  processing={processing}
                  tourId={id!}
                  scenes={currentTour?.scenes || []}
                  currentSceneId={currentSceneId}
                  onSceneSelect={sceneId => {
                    setCurrentScene(sceneId);
                    setMobilePanel(null);
                  }}
                  className="h-full w-full border-r-0"
                  allowCollapse={false}
                  onClose={() => setMobilePanel(null)}
                />
              </SheetContent>
            </Sheet>

            {currentScene && (
              <Sheet
                open={mobilePanel === 'hotspots'}
                onOpenChange={open => setMobilePanel(open ? 'hotspots' : null)}
              >
                <SheetContent
                  side="right"
                  className="w-[min(22rem,100vw)] p-0"
                  showCloseButton={false}
                >
                  <SheetHeader className="sr-only">
                    <SheetTitle>Hotspots</SheetTitle>
                    <SheetDescription>Create, select, edit, and delete hotspots.</SheetDescription>
                  </SheetHeader>
                  <HotspotPanel
                    sceneId={currentScene.id}
                    hotspots={currentScene.hotspots || []}
                    scenes={readyScenes}
                    className="h-full w-full border-l-0"
                    onClose={() => setMobilePanel(null)}
                  />
                </SheetContent>
              </Sheet>
            )}
          </>
        )}

        {walkthrough && viewerId != null && viewerId === tour.user_id && tour.id === id && (
          <Suspense fallback={<PageLoader message="Opening walkthrough…" />}>
            <WalkthroughEditor
              key={tour.id + ':' + tour.user_id}
              tour={tour}
              protect={setProtectLayout}
              close={() => {
                layoutLeaving.current = true;
                setProtectLayout(false);
                const next = new URLSearchParams(params);
                next.delete('walkthrough');
                setParams(next, { replace: true });
              }}
            />
          </Suspense>
        )}
        {currentTour && (
          <ScenePositionEditor
            published={tour.status === 'published'}
            open={showPositions}
            onOpenChange={setShowPositions}
            tourId={currentTour.id}
            scenes={currentTour.scenes}
          />
        )}
        {/* Tour Settings Panel */}
        {currentTour && (
          <TourSettingsPanel
            open={showSettings}
            onOpenChange={setShowSettings}
            tour={currentTour}
            shareBlock={shareBlock}
            scenes={readyScenes}
            onSave={handleSettingsSave}
            isLoading={isSavingSettings}
          />
        )}

        {/* Bulk Uploader */}
        <BulkUploader tourId={id!} open={showBulkUploader} onOpenChange={setShowBulkUploader} />

        <BrandingPanel
          open={showBranding}
          onOpenChange={setShowBranding}
          settings={currentTour?.settings?.branding}
          onSave={handleBrandingSave}
          isLoading={isSavingSettings}
        />

        <FloorPlanEditor
          tourId={id ?? ''}
          open={showFloorPlans}
          onOpenChange={setShowFloorPlans}
          floorPlans={floorPlans ?? []}
          scenes={currentTour?.scenes ?? []}
          onSave={handleFloorPlansSave}
          onGenerate={handleGenerateFloorPlan}
          isLoading={isSavingSettings}
        />

        {currentTour && (
          <>
            <SceneAnalysis
              open={showSceneAnalysis}
              onOpenChange={setShowSceneAnalysis}
              tourId={currentTour.id}
              scenes={readyScenes}
              onApply={handleApplySceneAnalysis}
            />

            <DescriptionGenerator
              open={showDescriptions}
              onOpenChange={setShowDescriptions}
              tourId={currentTour.id}
              scenes={readyScenes}
              onApply={handleApplyDescriptions}
            />

            <ConnectRoomsDialog
              open={showConnectRooms}
              onOpenChange={setShowConnectRooms}
              tourId={currentTour.id}
              sceneCount={readyScenes.length}
              onApplied={handleRoomsConnected}
            />
          </>
        )}

        {currentScene && currentTour && (
          <HotspotSuggestions
            open={showHotspotSuggestions}
            onOpenChange={setShowHotspotSuggestions}
            sceneId={currentScene.id}
            scene={currentScene}
            allScenes={readyScenes}
            onApply={handleApplyHotspotSuggestions}
          />
        )}

        {/* Hotspot Editor Modal for click-to-place */}
        {currentScene && (
          <HotspotEditorModal
            open={showHotspotEditor}
            onOpenChange={handleHotspotEditorClose}
            hotspot={editingHotspot}
            sceneId={currentScene.id}
            scenes={readyScenes}
            mode={editingHotspot ? 'edit' : 'create'}
            initialPosition={placementPosition || editingHotspot?.position || { yaw: 0, pitch: 0 }}
          />
        )}

        {id && (
          <ShareModal
            owner
            propertyId={tour.visibility === 'public' ? tour.property_id : null}
            open={showShare && !shareBlock}
            onOpenChange={setShowShare}
            tourId={id}
            tourTitle={currentTour?.title || tour.title}
            tourDescription={currentTour?.description || undefined}
          />
        )}

        {/* Delete Confirmation Dialog */}
        <AlertDialog
          open={showDeleteDialog}
          onOpenChange={open => {
            if (deleteMutation.isPending && !open) return;
            setShowDeleteDialog(open);
          }}
        >
          <AlertDialogContent
            onEscapeKeyDown={e => {
              if (deleteMutation.isPending) e.preventDefault();
            }}
          >
            <AlertDialogHeader>
              <AlertDialogTitle>Delete Tour</AlertDialogTitle>
              <AlertDialogDescription>
                Are you sure you want to delete "{currentTour?.title || tour.title}"? This action
                cannot be undone. All scenes, hotspots, and analytics data will be permanently
                deleted.
              </AlertDialogDescription>
            </AlertDialogHeader>
            <AlertDialogFooter>
              <AlertDialogCancel disabled={deleteMutation.isPending}>Cancel</AlertDialogCancel>
              <AlertDialogAction
                onClick={e => {
                  e.preventDefault();
                  deleteMutation.mutate();
                }}
                disabled={deleteMutation.isPending}
                className="bg-[var(--color-error-600)] hover:bg-[var(--color-error-500)]"
              >
                {deleteMutation.isPending ? 'Deleting...' : 'Delete'}
              </AlertDialogAction>
            </AlertDialogFooter>
          </AlertDialogContent>
        </AlertDialog>

        {/* Unsaved Changes Blocker Dialog */}
        {blocker.state === 'blocked' && (
          <AlertDialog open={true} onOpenChange={() => blocker.reset()}>
            <AlertDialogContent>
              <AlertDialogHeader>
                <AlertDialogTitle>Unsaved Changes</AlertDialogTitle>
                <AlertDialogDescription>
                  You have unsaved changes. Do you want to leave without saving?
                </AlertDialogDescription>
              </AlertDialogHeader>
              <AlertDialogFooter>
                <AlertDialogCancel onClick={() => blocker.reset()}>Stay</AlertDialogCancel>
                <AlertDialogAction onClick={() => blocker.proceed()}>Leave</AlertDialogAction>
              </AlertDialogFooter>
            </AlertDialogContent>
          </AlertDialog>
        )}
      </div>
    </TooltipProvider>
  );
}
