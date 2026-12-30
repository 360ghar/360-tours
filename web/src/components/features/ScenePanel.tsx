import { invalidateTourPublication } from '@/lib/tourMediaCache';
import { MediaImage } from '@/components/features/viewer/MediaImage';
import { parseApiError } from '@/api/errors';
import type { useSceneProcessing } from '@/hooks/useSceneProcessing';
import { describeSceneFailure, sceneProcessingState } from '@/lib/sceneState';
import { EstimatedBadge } from './EstimatedBadge';
import { isEstimatedPosition } from '@/utils/aiGeometry';
import { useState, useCallback } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import {
  DndContext,
  closestCenter,
  KeyboardSensor,
  PointerSensor,
  useSensor,
  useSensors,
  type DragEndEvent,
} from '@dnd-kit/core';
import {
  arrayMove,
  SortableContext,
  sortableKeyboardCoordinates,
  useSortable,
  verticalListSortingStrategy,
} from '@dnd-kit/sortable';
import { CSS } from '@dnd-kit/utilities';
import {
  Plus,
  Trash2,
  GripVertical,
  Image,
  ChevronLeft,
  ChevronRight,
  Upload,
  X,
} from 'lucide-react';
import { Button } from '@/components/ui';
import { toursApi } from '@/api';
import { errorText } from '@/api/errors';
import { QUERY_KEYS } from '@/constants';
import { cn } from '@/utils';
import { useToast } from '@/hooks/useToast';
import { confirm } from '@/stores';
import { BulkUploader } from './BulkUploader';
import type { Scene } from '@/types';

type Processing = ReturnType<typeof useSceneProcessing>;
interface ScenePanelProps {
  processing?: Processing;
  tourId: string;
  scenes: Scene[];
  currentSceneId: string | null;
  onSceneSelect: (sceneId: string | null) => void;
  className?: string;
  allowCollapse?: boolean;
  onClose?: () => void;
}

interface SortableSceneItemProps {
  processing?: Processing;
  scene: Scene;
  index: number;
  isSelected: boolean;
  onSelect: () => void;
  onDelete: (e: React.MouseEvent) => void;
}

function SortableSceneItem({
  scene,
  processing,
  index,
  isSelected,
  onSelect,
  onDelete,
}: SortableSceneItemProps) {
  const retry = useMutation({ mutationFn: async () => processing?.retry(scene.id) });
  const state = processing?.stateOf(scene.id) ?? sceneProcessingState(scene, []);
  const ready = state === 'ready';
  const checking = retry.isPending || processing?.isChecking;
  const message =
    retry.error && parseApiError(retry.error).code === 'SCENE_HAS_NO_ORIGINAL'
      ? 'This scene has no original photo. Delete it and upload the photo again.'
      : errorText(retry.error, 'Could not start processing. Try again.');
  const privacy = (
    scene.capture_meta?.preprocess as
      | {
          privacy?: {
            detector?: string;
            faces?: { status?: string };
            plates?: { status?: string };
          };
        }
      | undefined
  )?.privacy;
  const unchecked =
    privacy?.detector === 'none' ||
    privacy?.faces?.status === 'not_run' ||
    privacy?.plates?.status === 'not_run';
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({
    id: scene.id,
  });

  const style = {
    transform: CSS.Transform.toString(transform),
    transition,
    opacity: isDragging ? 0.5 : 1,
    zIndex: isDragging ? 1000 : 1,
  };

  return (
    <div
      ref={setNodeRef}
      style={style}
      role={ready ? 'button' : 'group'}
      tabIndex={ready ? 0 : undefined}
      aria-pressed={ready ? isSelected : undefined}
      aria-label={`Select ${scene.title || `Scene ${index + 1}`}`}
      data-testid="scene-card"
      onClick={ready ? onSelect : undefined}
      onKeyDown={e => {
        if (!ready || e.target !== e.currentTarget) return;
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          onSelect();
        }
      }}
      className={cn(
        'group relative cursor-pointer rounded-lg border transition-all',
        isSelected
          ? 'border-[var(--color-primary-500)] ring-2 ring-[var(--color-primary-500)]/20'
          : 'border-[var(--color-border)] hover:border-[var(--color-primary-300)]',
        isDragging && 'shadow-lg'
      )}
    >
      {/* Thumbnail */}
      <div className="aspect-video overflow-hidden rounded-t-lg bg-[var(--color-surface)]">
        {ready && scene.image_url ? (
          <MediaImage
            src={scene.thumbnail_url || scene.image_url}
            alt={scene.title || `Scene ${index + 1}`}
            loading="lazy"
            className="h-full w-full object-cover"
            draggable={false}
          />
        ) : (
          <div className="flex h-full w-full items-center justify-center">
            <Image className="h-8 w-8 text-[var(--color-text-muted)]" />
          </div>
        )}
      </div>

      {/* Info */}
      <div className="p-2">
        <p className="truncate text-sm font-medium text-[var(--color-text-primary)]">
          {scene.title || `Scene ${index + 1}`}
        </p>
        <p className="text-xs text-[var(--color-text-muted)]">
          {scene.hotspots?.length || 0} {scene.hotspots?.length === 1 ? 'hotspot' : 'hotspots'}
        </p>
        {!ready &&
          (checking || state === 'processing' ? (
            <p role="status">{checking ? 'Checking processing status…' : 'Processing'}</p>
          ) : processing?.isError ? (
            <p role="status">Could not check processing. Retrying…</p>
          ) : (
            <>
              <p>{state === 'failed' ? 'Failed' : 'Not processed'}</p>
              {state === 'failed' && (
                <p className="text-sm">{describeSceneFailure(scene.processing_error).text}</p>
              )}
              {processing && (
                <Button size="sm" variant="outline" onClick={() => retry.mutate()}>
                  Retry processing
                </Button>
              )}
              {retry.isError && <p role="alert">{message}</p>}
            </>
          ))}
        {unchecked && (
          <p role="alert" className="text-sm">
            Privacy detection did not run. Check faces and licence plates before sharing.
          </p>
        )}
        {isEstimatedPosition(scene) && <EstimatedBadge aria-label="Position estimated" />}
      </div>

      {/* Actions (shown on hover) */}
      <div className="absolute right-1 top-1 flex gap-1 opacity-0 transition-opacity group-hover:opacity-100 group-focus-within:opacity-100">
        <Button
          variant="secondary"
          size="icon-sm"
          className="h-6 w-6"
          aria-label={`Delete ${scene.title || `Scene ${index + 1}`}`}
          onClick={onDelete}
        >
          <Trash2 className="h-3 w-3" />
        </Button>
      </div>

      {/* Drag Handle */}
      <div
        {...attributes}
        {...listeners}
        aria-label={`Reorder ${scene.title || `Scene ${index + 1}`}`}
        className="absolute left-1 top-1/2 flex h-8 w-8 -translate-y-1/2 cursor-grab items-center justify-center opacity-0 transition-opacity group-hover:opacity-100 group-focus-within:opacity-100 active:cursor-grabbing"
        onClick={e => e.stopPropagation()}
      >
        <GripVertical className="h-4 w-4 text-[var(--color-text-muted)]" />
      </div>
    </div>
  );
}

export function ScenePanel({
  processing,
  tourId,
  scenes,
  currentSceneId,
  onSceneSelect,
  className,
  allowCollapse = true,
  onClose,
}: ScenePanelProps) {
  const queryClient = useQueryClient();
  const { toast } = useToast();
  const [showUpload, setShowUpload] = useState(false);
  const [collapsed, setCollapsed] = useState(false);

  // Sort scenes by order_index
  const sortedScenes = [...scenes].sort((a, b) => a.order_index - b.order_index);

  // DnD sensors
  const sensors = useSensors(
    useSensor(PointerSensor, {
      activationConstraint: {
        distance: 8,
      },
    }),
    useSensor(KeyboardSensor, {
      coordinateGetter: sortableKeyboardCoordinates,
    })
  );

  // Delete scene mutation
  const deleteMutation = useMutation({
    mutationFn: (sceneId: string) => toursApi.deleteScene(sceneId),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, tourId] });
      invalidateTourPublication(queryClient, tourId);
      toast('success', 'The scene has been removed from the tour.', { title: 'Scene deleted' });
    },
    onError: error => {
      toast('error', errorText(error, 'Something went wrong. Please try again.'), {
        title: 'Failed to delete scene',
      });
    },
  });

  // Reorder scenes mutation
  const reorderMutation = useMutation({
    mutationFn: (sceneIds: string[]) => toursApi.reorderScenes(tourId, sceneIds),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, tourId] });
    },
    onError: error => {
      toast('error', errorText(error, 'Something went wrong. Please try again.'), {
        title: 'Failed to reorder scenes',
      });
      // Refetch to restore correct order
      queryClient.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, tourId] });
    },
  });

  // Handle drag end
  const handleDragEnd = useCallback(
    (event: DragEndEvent) => {
      const { active, over } = event;

      if (over && active.id !== over.id) {
        const oldIndex = sortedScenes.findIndex(s => s.id === active.id);
        const newIndex = sortedScenes.findIndex(s => s.id === over.id);

        const newOrder = arrayMove(sortedScenes, oldIndex, newIndex);
        const sceneIds = newOrder.map(s => s.id);

        // Optimistic update
        queryClient.setQueryData(
          [QUERY_KEYS.SCENES, tourId],
          newOrder.map((s, i) => ({ ...s, order_index: i }))
        );

        // Persist to server
        reorderMutation.mutate(sceneIds);
      }
    },
    [sortedScenes, tourId, queryClient, reorderMutation]
  );

  const handleDelete = async (sceneId: string, e: React.MouseEvent) => {
    e.stopPropagation();
    if (
      await confirm({
        title: 'Delete scene',
        message: 'Delete this scene? This cannot be undone.',
        confirmLabel: 'Delete',
        destructive: true,
      })
    ) {
      await deleteMutation.mutateAsync(sceneId);
      if (currentSceneId === sceneId) {
        const remainingScenes = sortedScenes.filter(s => s.id !== sceneId);
        onSceneSelect(remainingScenes[0]?.id || null);
      }
    }
  };

  if (collapsed && allowCollapse) {
    return (
      <div className="flex w-10 flex-col items-center border-r border-[var(--color-border)] bg-[var(--color-surface-elevated)] py-4">
        <Button
          variant="ghost"
          size="icon-sm"
          onClick={() => setCollapsed(false)}
          aria-label="Expand scenes panel"
        >
          <ChevronRight className="h-4 w-4" />
        </Button>
        <div className="mt-4 flex flex-col items-center gap-2">
          <span className="text-xs text-[var(--color-text-muted)] [writing-mode:vertical-rl]">
            {scenes.length} scenes
          </span>
        </div>
      </div>
    );
  }

  return (
    <div
      className={cn(
        'flex w-64 flex-col border-r border-[var(--color-border)] bg-[var(--color-surface-elevated)]',
        className
      )}
      data-testid="scene-panel"
    >
      {/* Header */}
      <div className="flex items-center justify-between border-b border-[var(--color-border)] p-3">
        <h3 className="font-semibold text-[var(--color-text-primary)]">Scenes</h3>
        <div className="flex items-center gap-1">
          <Button
            variant="ghost"
            size="icon-sm"
            onClick={() => setShowUpload(true)}

            aria-label="Upload scene images"
            data-testid="add-scene"
          >
            <Plus className="h-4 w-4" />
          </Button>
          {allowCollapse && (
            <Button
              variant="ghost"
              size="icon-sm"
              onClick={() => setCollapsed(true)}
              aria-label="Collapse scenes panel"
            >
              <ChevronLeft className="h-4 w-4" />
            </Button>
          )}
          {!allowCollapse && onClose && (
            <Button
              variant="ghost"
              size="icon-sm"
              onClick={onClose}
              aria-label="Close scenes panel"
            >
              <X className="h-4 w-4" />
            </Button>
          )}
        </div>
      </div>

      <BulkUploader tourId={tourId} open={showUpload} onOpenChange={setShowUpload} />
      {/* Scene List */}
      <div className="flex-1 overflow-y-auto p-2" data-testid="scene-list">
        {sortedScenes.length === 0 ? (
          <div className="flex flex-col items-center py-8 text-center">
            <Image className="h-10 w-10 text-[var(--color-text-muted)]" />
            <p className="mt-2 text-sm text-[var(--color-text-muted)]">No scenes yet</p>
            <Button
              variant="outline"
              size="sm"
              className="mt-4"
              onClick={() => setShowUpload(true)}
            >
              <Upload className="h-4 w-4" />
              Upload Images
            </Button>
          </div>
        ) : (
          <DndContext
            sensors={sensors}
            collisionDetection={closestCenter}
            onDragEnd={handleDragEnd}
          >
            <SortableContext
              items={sortedScenes.map(s => s.id)}
              strategy={verticalListSortingStrategy}
            >
              <div className="space-y-2">
                {sortedScenes.map((scene, index) => (
                  <SortableSceneItem
                    processing={processing}
                    key={scene.id}
                    scene={scene}
                    index={index}
                    isSelected={currentSceneId === scene.id}
                    onSelect={() => onSceneSelect(scene.id)}
                    onDelete={e => handleDelete(scene.id, e)}
                  />
                ))}
              </div>
            </SortableContext>
          </DndContext>
        )}
      </div>

      {/* Drag hint */}
      {sortedScenes.length > 1 && (
        <div className="border-t border-[var(--color-border)] p-2 text-center">
          <p className="text-xs text-[var(--color-text-muted)]">Drag scenes to reorder</p>
        </div>
      )}
    </div>
  );
}
