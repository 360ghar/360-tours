import { MediaImage } from '@/components/features/viewer/MediaImage';
import { useState } from 'react';
import { AlertCircle, Check, Map, Route } from 'lucide-react';
import { Badge, Button, Label, ScrollArea } from '@/components/ui';
import { toursApi, type GeneratedTourSummary } from '@/api';
import { useToast } from '@/hooks';

export function AssemblyReview({
  result,
  owner,
}: {
  result: GeneratedTourSummary;
  owner: AbortSignal;
}) {
  const { error: toastError } = useToast();
  const [isSketchingPlan, setIsSketchingPlan] = useState(false);
  const [hasSketch, setHasSketch] = useState(false);
  const report = result.assembly;
  const handleSketchFloorPlan = async () => {
    if (!result || owner.aborted) return;
    setIsSketchingPlan(true);
    try {
      await toursApi.generateFloorPlan(result.tour_id, owner);
      if (!owner.aborted) setHasSketch(true);
    } catch (err) {
      if (owner.aborted) return;
      toastError(err instanceof Error ? err.message : 'Could not sketch a floor plan.', {
        title: 'Floor plan failed',
      });
    } finally {
      if (!owner.aborted) setIsSketchingPlan(false);
    }
  };

  return (
    <div className="space-y-4">
      <div className="p-4 rounded-lg bg-[var(--color-success-50)] text-[var(--color-success-600)] flex items-start gap-3">
        <Check className="h-5 w-5 shrink-0 mt-0.5" />
        <div>
          <p className="font-medium">Tour Generated Successfully!</p>
          <p className="text-sm mt-1">
            Created {result.scenes.length} scenes with AI-generated content.
          </p>
        </div>
      </div>

      {report && (
        <div className="space-y-1 rounded-lg border border-[var(--color-border)] p-3 text-sm">
          <p>{report.scenes} rooms used</p>
          <p>
            {report.estimated
              ? 'Estimated positions. Check the positions in the editor.'
              : 'Positions were not estimated.'}
          </p>
          <p>
            {report.hotspots} hotspots from {report.source}
          </p>
          <p>
            {report.plan === 'written'
              ? 'Estimated floor plan. Check it in the editor.'
              : report.plan === 'not_run'
                ? 'No floor plan generated.'
                : 'Existing floor plan kept.'}
          </p>
          {report.skipped.map(row => (
            <p key={row.id}>
              Skipped {row.id} · {row.reason.replaceAll('_', ' ')}
            </p>
          ))}
        </div>
      )}
      {result.title && (
        <div className="space-y-2">
          <Label>Tour Title</Label>
          <p className="font-medium">{result.title}</p>
        </div>
      )}

      {result.scenes.length > 0 && (
        <div>
          <Label className="mb-2 block">Generated Scenes</Label>
          <ScrollArea className="h-[200px]">
            <div className="space-y-2">
              {result.scenes.map((scene, index) => (
                <div
                  key={scene.id}
                  className="flex items-center gap-3 p-2 rounded-lg bg-[var(--color-surface-elevated)]"
                >
                  <div className="w-16 h-12 rounded overflow-hidden bg-[var(--color-surface)]">
                    <MediaImage
                      src={scene.thumbnail_url || scene.image_url}
                      alt={scene.title || `Scene ${index + 1}`}
                      className="w-full h-full object-cover"
                    />
                  </div>
                  <div className="flex-1 min-w-0">
                    <p className="font-medium text-sm truncate">
                      {scene.title || `Scene ${index + 1}`}
                    </p>
                    {scene.description && (
                      <p className="text-xs text-[var(--color-text-muted)] truncate">
                        {scene.description}
                      </p>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </ScrollArea>
        </div>
      )}

      {result.spatial_summary && (
        <div className="p-3 rounded-lg border border-[var(--color-border)] space-y-2">
          <div className="flex items-center gap-2">
            <Route className="h-4 w-4 text-[var(--color-primary-500)]" />
            <Label>Room Connections</Label>
            <Badge variant="secondary" className="text-xs">
              {result.spatial_summary.linkCount} link
              {result.spatial_summary.linkCount !== 1 ? 's' : ''} across{' '}
              {result.spatial_summary.sceneCount} room
              {result.spatial_summary.sceneCount !== 1 ? 's' : ''}
            </Badge>
          </div>
          {result.spatial_summary.warnings.length > 0 ? (
            <ul className="space-y-1" role="status">
              {result.spatial_summary.warnings.map(warning => (
                <li
                  key={warning}
                  className="flex items-start gap-2 text-sm text-[var(--color-warning-500)]"
                >
                  <AlertCircle className="h-4 w-4 shrink-0 mt-0.5" />
                  <span>{warning}</span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm text-[var(--color-text-muted)]">
              Every room is reachable and every link has a way back. You can adjust the links in the
              editor after saving.
            </p>
          )}
        </div>
      )}

      {!report && (
        <div className="p-3 rounded-lg border border-[var(--color-border)] flex items-start justify-between gap-3">
          <div>
            <p className="text-sm font-medium">Floor plan</p>
            <p className="text-xs text-[var(--color-text-muted)] mt-1">
              {hasSketch
                ? 'Sketch added. Open Floor Plans in the editor to adjust it.'
                : 'Sketch a schematic plan from these rooms and doorways. Optional, and you can adjust it later.'}
            </p>
          </div>
          {hasSketch ? (
            <Badge variant="secondary" className="shrink-0 gap-1">
              <Check className="h-3 w-3" />
              Added
            </Badge>
          ) : (
            <Button
              variant="outline"
              size="sm"
              className="shrink-0"
              onClick={handleSketchFloorPlan}
              isLoading={isSketchingPlan}
            >
              <Map className="h-4 w-4" />
              Sketch plan
            </Button>
          )}
        </div>
      )}
    </div>
  );
}
