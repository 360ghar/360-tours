import { confirm as confirmChange } from '@/stores/confirmStore';
import { planRequestKey } from '@/lib/planRequest';
import { PositionMap } from './scenePositions/PositionMap';
import { useRef, useState } from 'react';
import { useQuery, useQueryClient, useMutation } from '@tanstack/react-query';
import { aiApi, toursApi } from '@/api';
import { parseApiError, errorText } from '@/api/errors';
import { readTourGenerationResult } from '@/api/aiResults';
import {
  Button,
  Dialog,
  DialogContent,
  DialogTitle,
  DialogHeader,
  DialogDescription,
  Input,
} from '@/components/ui';
import { QUERY_KEYS } from '@/constants';
import { planViewBox, northPlanBearing, normalizeDeg, type PlanPoint } from '@/lib/planGeometry';
import {
  accountSignal,
  readAccountItem,
  writeAccountItem,
  removeAccountItem,
} from '@/lib/accountStorage';
import { useAuthStore } from '@/stores';
import { isEstimatedPosition } from '@/utils/aiGeometry';
import type { Scene } from '@/types';
import { AIJobStatus } from './ai/AIJobStatus';
import { EstimatedBadge } from './EstimatedBadge';

export interface ScenePositionEditorProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  tourId: string;
  published?: boolean;
  scenes: Scene[];
}
export function ScenePositionEditor({
  open,
  onOpenChange,
  tourId,
  published,
  scenes,
}: ScenePositionEditorProps) {
  const owner = useAuthStore(s => s.user?.id);
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[92dvh] overflow-y-auto sm:max-w-4xl">
        <DialogHeader>
          <DialogTitle>Scene positions</DialogTitle>
          <DialogDescription>
            Drag a room or use the arrow keys. Hold Shift to move half a metre.
          </DialogDescription>
        </DialogHeader>
        {open && (
          <Positions
            key={JSON.stringify([owner, tourId])}
            owner={owner}
            published={published}
            tourId={tourId}
            scenes={scenes}
          />
        )}
      </DialogContent>
    </Dialog>
  );
}
const snap = (value: number) => Math.round(value * 20) / 20;
const bounded = (v: string, max: number) =>
  v.trim() !== '' && Number.isFinite(Number(v)) && Math.abs(Number(v)) <= max;
type Draft = { x: string; z: string };
function Positions({
  owner,
  tourId,
  published,
  scenes: initialScenes,
}: {
  owner?: number;
  tourId: string;
  published?: boolean;
  scenes: Scene[];
}) {
  const client = useQueryClient();
  const sceneList = useQuery({
    queryKey: [QUERY_KEYS.SCENES, tourId],
    queryFn: () => toursApi.getScenes(tourId),
  });
  const scenes = (sceneList.data ?? initialScenes).filter(s => !!s.image_url);
  const planKey = [QUERY_KEYS.PLAN_MODEL, tourId, 0];
  const locationKey = [QUERY_KEYS.TOUR_LOCATION, tourId];
  const plan = useQuery({ queryKey: planKey, queryFn: () => toursApi.getPlanModel(tourId, 0) });
  const location = useQuery({
    queryKey: locationKey,
    queryFn: () => toursApi.getTourLocation(tourId),
  });
  const [edits, setEdits] = useState<Record<string, Draft>>({});
  const [heading, setHeading] = useState<string>();
  const [lat, setLat] = useState<string>();
  const [lng, setLng] = useState<string>();
  const [message, setMessage] = useState('');

  const signal = accountSignal();
  const receipt = 'positions:' + tourId;
  const saved = readAccountItem('aiPendingJob', owner, receipt);
  const [skip, setSkip] = useState(saved?.startsWith('skip:') ?? false);
  const [job, setJob] = useState<string | undefined>(
    saved?.startsWith('job:') ? saved.slice(4) : undefined
  );
  const [busy, setBusy] = useState(false);
  const refresh = async () => {
    if (signal.aborted) return;
    await Promise.all(
      [[QUERY_KEYS.SCENES, tourId], [QUERY_KEYS.TOUR, tourId], planKey, [QUERY_KEYS.HOTSPOTS]].map(
        queryKey => client.invalidateQueries({ queryKey })
      )
    );
  };
  const write = useMutation({
    mutationFn: async (operation: () => Promise<void>) => {
      setMessage('');
      signal.throwIfAborted();
      await operation();
    },
  });
  const locked = write.isPending || busy || !!job;
  const rooms = plan.data?.plan.rooms ?? [];
  const points = rooms.flatMap(r => r.polygon.map(([x, z]) => ({ x, z })));
  const view = planViewBox([
    ...points,
    ...scenes.flatMap(s => (s.position_m ? [s.position_m] : [])),
  ]);
  const [left, top, width, height] = view.split(' ').map(Number);
  const scale = Math.max(width, height) / 22;
  const estimated = scenes.filter(isEstimatedPosition);
  const dirty = scenes.filter(s => {
    const draft = edits[s.id];
    return (
      draft &&
      (!bounded(draft.x, 1000) ||
        !bounded(draft.z, 1000) ||
        Number(draft.x) !== s.position_m?.x ||
        Number(draft.z) !== s.position_m?.z)
    );
  });
  const invalid = dirty.some(s => !bounded(edits[s.id].x, 1000) || !bounded(edits[s.id].z, 1000));
  const canConfirm =
    !locked &&
    !dirty.length &&
    plan.isSuccess &&
    plan.fetchStatus === 'idle' &&
    sceneList.isSuccess &&
    sceneList.fetchStatus === 'idle';
  const fields = (s: Scene): Draft | undefined =>
    edits[s.id] ??
    (s.position_m ? { x: String(s.position_m.x), z: String(s.position_m.z) } : undefined);
  function move(id: string, p: PlanPoint) {
    if (!locked)
      setEdits(prev => ({ ...prev, [id]: { x: String(snap(p.x)), z: String(snap(p.z)) } }));
  }
  function save() {
    write.mutate(async () => {
      const items = dirty.map(s => ({
        scene_id: s.id,
        x: Number(edits[s.id].x),
        y: s.position_m?.y ?? 0,
        z: Number(edits[s.id].z),
      }));
      await toursApi.putScenePositions(tourId, { items, recompute_hotspots: true });
      await refresh();
      setEdits({});
    });
  }
  function confirm(ids: string[]) {
    write.mutate(async () => {
      try {
        // A null selection would also confirm estimates added after the owner reviewed this list.
        for (let offset = 0; offset < ids.length; offset += 200) {
          signal.throwIfAborted();
          await toursApi.confirmScenePositions(tourId, ids.slice(offset, offset + 200));
        }
      } finally {
        await refresh();
      }
    });
  }
  const angle = heading ?? String(location.data?.heading_deg ?? '');
  const bearing = bounded(angle, 360) ? northPlanBearing(Number(angle)) : null;
  const latitude = lat ?? String(location.data?.latitude ?? '');
  const longitude = lng ?? String(location.data?.longitude ?? '');
  function saveLocation(north: boolean) {
    write.mutate(async () => {
      await toursApi.updateTourLocation(
        tourId,
        north
          ? { heading_deg: normalizeDeg(Number(angle)) }
          : { latitude: Number(latitude), longitude: Number(longitude) }
      );
      if (signal.aborted) return;
      await client.invalidateQueries({ queryKey: locationKey });
      if (north) setHeading(undefined);
      else {
        setLat(undefined);
        setLng(undefined);
      }
    });
  }
  const [checks, recheck] = useState(0);
  const guard = useRef(false);
  async function estimate() {
    if (guard.current || locked || signal.aborted) return;
    guard.current = true;
    setBusy(true);
    setMessage('');
    const prefix = skip ? 'skip:' : 'all:';
    try {
      const latest = readAccountItem('aiPendingJob', owner, receipt);
      if (latest?.startsWith('job:')) {
        setJob(latest.slice(4));
        return;
      }
      const key = latest?.startsWith(prefix) ? latest.slice(prefix.length) : crypto.randomUUID();
      const request = prefix + key;
      writeAccountItem('aiPendingJob', owner, request, receipt);
      if (owner == null || readAccountItem('aiPendingJob', owner, receipt) !== request)
        throw Error('Sign in and enable browser storage to estimate positions.');
      const response = await aiApi.assembleTour(
        tourId,
        {
          generate_titles: false,
          generate_descriptions: false,
          positions: true,
          hotspots: true,
          plan: true,
          replace_ai_hotspots: true,
          skip_processing_scenes: skip,
        },
        key
      );
      if (signal.aborted) return;
      writeAccountItem('aiPendingJob', owner, 'job:' + response.job.id, receipt);
      setJob(response.job.id);
    } catch (e) {
      if (signal.aborted) return;
      if (parseApiError(e).code === 'SCENES_PROCESSING') {
        setSkip(true);
        setMessage('Some photos are still processing.');
      } else setMessage(errorText(e, 'Could not estimate positions. Retry with the same request.'));
    } finally {
      guard.current = false;
      setBusy(false);
    }
  }
  function finish() {
    if (signal.aborted) return;
    if (readAccountItem('aiPendingJob', owner, receipt) === 'job:' + job)
      removeAccountItem('aiPendingJob', owner, receipt);
    setJob(undefined);
    setSkip(false);
    void refresh();
  }
  return (
    <div className="space-y-4 pt-4">
      {(plan.isError || sceneList.isError || location.isError) && (
        <p role="alert">
          Some layout data could not be loaded.{' '}
          <Button
            variant="outline"
            onClick={() => {
              void sceneList.refetch();
              void plan.refetch();
              void location.refetch();
            }}
          >
            Retry
          </Button>
        </p>
      )}
      {write.isError && (
        <p role="alert">
          {errorText(write.error, 'Could not save. Check the values and try again.')}
        </p>
      )}
      {message && <p role="status">{message}</p>}
      {job && message && (
        <Button
          variant="outline"
          onClick={() => {
            setMessage('');
            recheck(n => n + 1);
          }}
        >
          Check job again
        </Button>
      )}
      {job ? (
        <AIJobStatus
          key={checks}
          jobId={job}
          onComplete={(_, result) => {
            finish();
            if (!readTourGenerationResult(result)?.assembly?.estimated)
              setMessage('Place the scenes by hand.');
          }}
          onError={(failed, text) => {
            if (failed?.status === 'failed' || failed?.status === 'cancelled') finish();
            setMessage(text);
          }}
          onCancel={finish}
        />
      ) : (
        scenes.length > 0 &&
        !scenes.some(s => s.position_m) &&
        !dirty.length && (
          <Button variant="outline" disabled={locked} onClick={() => void estimate()}>
            {skip ? 'Skip them and continue' : 'Estimate with AI (10 credits)'}
          </Button>
        )
      )}
      {!scenes.length && <p>No processed photos yet.</p>}
      {plan.data && !plan.data.verified && (
        <div className="flex items-center gap-2">
          <EstimatedBadge />
          <Button
            variant="outline"
            size="sm"
            disabled={owner == null || !canConfirm || !plan.data.updated_at}
            onClick={() => {
              const version = plan.data?.updated_at;
              if (!version || owner == null) return;
              write.mutate(async () => {
                if (
                  published &&
                  !(await confirmChange({
                    title: 'Confirm and withdraw this tour?',
                    message:
                      'Confirming this floor removes the live release. Publish again to restore access.',
                    confirmLabel: 'Confirm and withdraw',
                    destructive: true,
                  }))
                )
                  return;
                signal.throwIfAborted();
                try {
                  await toursApi.confirmPlanModel(
                    tourId,
                    0,
                    version,
                    planRequestKey(owner, tourId, { floor_index: 0, expected_updated_at: version })
                  );
                } catch (error) {
                  if (!signal.aborted && parseApiError(error).code === 'PLAN_MODEL_CHANGED') {
                    await client.invalidateQueries({ queryKey: planKey });
                  }
                  throw error;
                }
                await refresh();
              });
            }}
          >
            Confirm plan
          </Button>
        </div>
      )}
      <div className="grid gap-4 md:grid-cols-[3fr_2fr]">
        <PositionMap
          plan={plan.data?.plan}
          scenes={scenes}
          rooms={rooms}
          view={view}
          scale={scale}
          locked={locked}
          move={move}
          point={s => {
            const value = fields(s);
            if (!value || !bounded(value.x, 1000) || !bounded(value.z, 1000)) return null;
            return { x: Number(value.x), z: Number(value.z) };
          }}
        />
        <div className="space-y-3 max-h-80 overflow-auto">
          {scenes.map(s => {
            const value = fields(s);
            return (
              <fieldset key={s.id} disabled={locked} className="space-y-1">
                <legend>
                  {s.title} {isEstimatedPosition(s) && <EstimatedBadge />}
                </legend>
                {value ? (
                  <div className="flex gap-2">
                    {(['x', 'z'] as const).map(axis => (
                      <label key={axis}>
                        {axis} (m)
                        <Input
                          type="number"
                          min={-1000}
                          max={1000}
                          step=".05"
                          value={value[axis]}
                          onChange={e =>
                            setEdits({ ...edits, [s.id]: { ...value, [axis]: e.target.value } })
                          }
                        />
                      </label>
                    ))}
                  </div>
                ) : (
                  <Button
                    variant="outline"
                    size="sm"
                    onClick={() => move(s.id, { x: left + width / 2, z: -top - height / 2 })}
                  >
                    Place
                  </Button>
                )}
                {isEstimatedPosition(s) && (
                  <Button
                    variant="outline"
                    size="sm"
                    disabled={!canConfirm}
                    onClick={() => confirm([s.id])}
                  >
                    Confirm
                  </Button>
                )}
              </fieldset>
            );
          })}
        </div>
      </div>
      {(invalid || dirty.length > 200) && (
        <p role="alert">
          Save up to 200 scenes at a time. Use coordinates from −1000 to 1000 metres.
        </p>
      )}
      <div className="flex flex-wrap gap-2">
        <Button disabled={locked || invalid || !dirty.length || dirty.length > 200} onClick={save}>
          Save positions
        </Button>
        {!!dirty.length && (
          <Button variant="outline" disabled={locked} onClick={() => setEdits({})}>
            Discard edits
          </Button>
        )}
        {!!estimated.length && (
          <Button
            variant="outline"
            disabled={!canConfirm}
            onClick={() => confirm(estimated.map(s => s.id))}
          >
            Confirm all
          </Button>
        )}
      </div>
      <fieldset disabled={locked || !location.isSuccess} className="space-y-3">
        <legend className="font-semibold">North and map pin</legend>
        <div className="flex flex-wrap items-end gap-2">
          {bearing === null ? (
            'North not set'
          ) : (
            <span className="text-center">
              N
              <span className="block text-xl" style={{ transform: `rotate(${bearing}deg)` }}>
                ↑
              </span>
            </span>
          )}
          {[-5, -1, 1, 5].map(d => (
            <Button
              key={d}
              variant="outline"
              size="sm"
              aria-label={`Turn north ${d < 0 ? 'left' : 'right'} ${Math.abs(d)}°`}
              onClick={() => setHeading(String(normalizeDeg((Number(angle) || 0) - d)))}
            >
              {d < 0 ? '↶' : '↷'} {Math.abs(d)}°
            </Button>
          ))}
          <label>
            Tour heading (°)
            <Input type="number" value={angle} onChange={e => setHeading(e.target.value)} />
          </label>
          <Button
            variant="outline"
            disabled={bearing === null || heading === undefined}
            onClick={() => saveLocation(true)}
          >
            Save north
          </Button>
        </div>
        <div className="flex flex-wrap items-end gap-2">
          <label>
            Latitude
            <Input
              type="number"
              step="any"
              value={latitude}
              onChange={e => setLat(e.target.value)}
            />
          </label>
          <label>
            Longitude
            <Input
              type="number"
              step="any"
              value={longitude}
              onChange={e => setLng(e.target.value)}
            />
          </label>
          <Button
            variant="outline"
            disabled={
              !bounded(latitude, 90) ||
              !bounded(longitude, 180) ||
              (lat === undefined && lng === undefined)
            }
            onClick={() => saveLocation(false)}
          >
            Save map pin
          </Button>
        </div>
      </fieldset>
    </div>
  );
}
