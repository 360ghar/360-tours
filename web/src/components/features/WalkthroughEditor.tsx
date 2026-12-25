import { Suspense, useState, useEffect, useRef } from 'react';
import { Link } from 'react-router-dom';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Button, Dialog, DialogContent, DialogTitle, DialogDescription } from '@/components/ui';
import { toursApi } from '@/api/tours';
import { parseApiError } from '@/api/errors';
import { QUERY_KEYS } from '@/constants';
import { confirm } from '@/stores/confirmStore';
import { accountSignal } from '@/lib/accountStorage';
import { planRequestKey } from '@/lib/planRequest';
import { invalidateTourPublication } from '@/lib/tourMediaCache';
import { exportLayout, readLayout } from '@/lib/walkthroughFile';
import type { PlanModelResponse, TourWithScenes } from '@/types';
import { Walkthrough } from './Walkthrough';
import { WalkthroughDoors } from './WalkthroughDoors';

type Props = { tour: TourWithScenes; close: () => void; protect: (active: boolean) => void };
type Plan = PlanModelResponse['plan'];
const tabs = ['Walk', 'Doors', 'Layout file'] as const;
const warning = 'Unsaved layout changes will be lost. Discard them?';

function download(model: PlanModelResponse) {
  const url = URL.createObjectURL(
    new Blob([JSON.stringify(exportLayout(model), null, 2)], { type: 'application/json' })
  );
  const link = document.createElement('a');
  link.href = url;
  link.download = 'walkthrough-floor-' + model.floor_index + '.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export default function WalkthroughEditor(props: Props) {
  const [floor, setFloor] = useState(0);
  return <Floor key={floor} {...props} floor={floor} switchFloor={setFloor} />;
}
function Floor({
  tour,
  close,
  protect,
  floor,
  switchFloor,
}: Props & { floor: number; switchFloor: (floor: number) => void }) {
  const queryClient = useQueryClient();
  const key = [QUERY_KEYS.PLAN_MODEL, tour.id, floor];
  const query = useQuery({
    queryKey: key,
    queryFn: () => toursApi.getPlanModel(tour.id, floor),
    refetchOnMount: 'always',
    refetchOnWindowFocus: false,
  });
  // Keep the base version with each edit. Never rebase local geometry on a background response.
  const [draft, setDraft] = useState<PlanModelResponse>();
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [tab, setTab] = useState<(typeof tabs)[number]>('Walk');
  const [stale, setStale] = useState(false);
  const controller = useRef<AbortController | null>(null);
  const model = draft ?? query.data;
  const floors = [
    ...new Set([
      0,
      floor,
      ...tour.scenes.map(s => s.floor_index ?? 0),
      ...tour.floor_plans.map(p => p.floor_number),
    ]),
  ].sort((a, b) => a - b);
  const canEdit = !!model?.plan.rooms?.length && !!model.plan.walls?.length;
  useEffect(() => {
    const lifetime = new AbortController();
    controller.current = lifetime;
    return () => {
      lifetime.abort();
      protect(false);
    };
  }, [protect]);
  useEffect(() => protect(!!draft || busy), [protect, draft, busy]);
  async function leave(next: () => void) {
    const lifetime = controller.current?.signal;
    if (busy || !lifetime) return;
    if (
      draft &&
      !(await confirm({
        title: 'Discard layout changes?',
        message: warning,
        confirmLabel: 'Discard',
        cancelLabel: 'Keep editing',
        destructive: true,
      }))
    )
      return;
    if (!lifetime.aborted) next();
  }
  function change(plan: Plan) {
    if (!model || busy) return;
    setDraft({ ...model, plan });
    setMessage('');
  }
  function reset() {
    void leave(() => {
      setDraft(undefined);
      setMessage('');
      setStale(false);
      void query.refetch();
    });
  }
  async function run(action: 'save' | 'confirm' | 'import', file?: File) {
    if (
      !model ||
      busy ||
      !controller.current ||
      model.tour_id !== tour.id ||
      model.floor_index !== floor
    )
      return;
    const signal = AbortSignal.any([controller.current.signal, accountSignal()]);
    if (
      action === 'save' &&
      tour.status === 'published' &&
      !(await confirm({
        title: 'Take this tour offline?',
        message:
          'Saving removes the tour from public view. Confirm the new layout and publish again to restore access.',
        confirmLabel: 'Save and withdraw',
        destructive: true,
      }))
    )
      return;
    if (
      action === 'confirm' &&
      !(await confirm({
        title: 'Confirm this floor?',
        message:
          'Check the dimensions, openings and furniture against the property. Confirm only if this floor is accurate.' +
          (tour.status === 'published'
            ? ' Confirming withdraws the live tour until you publish again.'
            : ''),
        confirmLabel: 'Confirm layout',
      }))
    )
      return;
    if (signal.aborted) return;
    setBusy(true);
    setMessage('');
    try {
      signal.throwIfAborted();
      if (action === 'import') {
        if (!file || file.size > 1048576) throw Error('Choose a JSON file up to 1 MB.');
        const text = await file.text();
        signal.throwIfAborted();
        const furniture = readLayout(model, text);
        setDraft({ ...model, plan: { ...model.plan, furniture } });
        setTab('Walk');
        setMessage('Imported ' + furniture.length + ' items. Review them before saving.');
        return;
      }
      const revision = { floor_index: floor, expected_updated_at: model.updated_at };
      const result =
        action === 'save'
          ? await toursApi.putPlanModel(
              tour.id,
              {
                ...revision,
                source: model.source,
                floor_plan_id: model.floor_plan_id,
                plan: model.plan,
              },
              signal
            )
          : await toursApi.confirmPlanModel(
              tour.id,
              floor,
              model.updated_at,
              planRequestKey(tour.user_id, tour.id, revision),
              signal
            );
      signal.throwIfAborted();
      if (
        result.tour_id !== tour.id ||
        result.id !== model.id ||
        result.floor_index !== floor ||
        result.verified !== (action === 'confirm')
      )
        throw Error('Unexpected plan revision');
      await queryClient.cancelQueries({ queryKey: key });
      signal.throwIfAborted();
      queryClient.setQueryData(key, result);
      invalidateTourPublication(queryClient, tour.id);
      setDraft(undefined);
      setMessage(
        action === 'confirm'
          ? 'Layout confirmed. Check publication in the tour editor.'
          : 'Layout saved. Review the new estimate and confirm it before publishing.'
      );
    } catch (error) {
      if (signal.aborted) return;
      if (action === 'import') {
        setMessage(error instanceof Error ? error.message : 'Could not read this file.');
        return;
      }
      if (parseApiError(error).code === 'PLAN_MODEL_CHANGED') {
        setStale(true);
        setMessage(
          'This floor changed in another session. Download your edits for reference, then reload the latest layout.'
        );
      } else
        setMessage('Could not verify the change. Retry or reload to check the current layout.');
    } finally {
      if (!signal.aborted) setBusy(false);
    }
  }
  return (
    <Dialog
      open
      onOpenChange={open => {
        if (!open) void leave(close);
      }}
    >
      <DialogContent
        showCloseButton={false}
        onInteractOutside={e => e.preventDefault()}
        className="flex h-dvh max-h-dvh max-w-none flex-col overflow-hidden rounded-none border-0 p-0"
      >
        <div className="flex flex-wrap items-center gap-2 border-b px-3 py-2">
          <DialogTitle className="text-base">Walkthrough</DialogTitle>
          {floors.length > 1 && (
            <select
              disabled={busy}
              aria-label="Floor"
              className="rounded border bg-transparent p-1 text-sm"
              value={floor}
              onChange={e => {
                const next = Number(e.target.value);
                void leave(() => switchFloor(next));
              }}
            >
              {floors.map(f => (
                <option key={f} value={f}>
                  Floor {f}
                </option>
              ))}
            </select>
          )}
          {canEdit && (
            <span className="text-sm">
              {draft ? 'Estimated · unsaved' : model?.verified ? 'Confirmed' : 'Estimated'}
            </span>
          )}
          <Button
            className="ml-auto"
            size="sm"
            variant="outline"
            disabled={busy}
            onClick={() => {
              void leave(close);
            }}
          >
            Done
          </Button>
        </div>
        <DialogDescription className="sr-only">
          Check the 3D layout, place doors and furniture, save and confirm each floor.
        </DialogDescription>
        {model && canEdit ? (
          <>
            <div className="flex flex-wrap items-center gap-1 px-2 py-1">
              {tabs.map(t => (
                <Button
                  key={t}
                  size="sm"
                  variant={tab === t ? 'secondary' : 'ghost'}
                  aria-pressed={t === tab}
                  disabled={busy}
                  onClick={() => setTab(t)}
                >
                  {t}
                </Button>
              ))}
              {(draft || stale) && (
                <Button size="sm" variant="outline" disabled={busy} onClick={reset}>
                  {stale ? 'Reload' : 'Discard'}
                </Button>
              )}
              <Button
                className="ml-auto"
                size="sm"
                disabled={!draft || busy || stale || query.isFetching}
                onClick={() => void run('save')}
              >
                Save layout
              </Button>
              {!model.verified && !draft && (
                <Button
                  size="sm"
                  disabled={busy || stale || query.isFetching || query.isError}
                  onClick={() => void run('confirm')}
                >
                  Confirm floor
                </Button>
              )}
            </div>
            <p role="status" className="px-3 pb-1 text-xs">
              {busy
                ? 'Working…'
                : message ||
                  (draft && tour.status === 'published'
                    ? 'Saving will take this tour offline until you confirm and publish again.'
                    : 'Artist’s impression · Edits change this model only. The original scan and photos stay intact.')}
            </p>
            <div className="relative min-h-0 flex-1" inert={busy}>
              {tab === 'Walk' ? (
                <Suspense fallback={<p>Opening walkthrough…</p>}>
                  <Walkthrough
                    plan={model.plan}
                    editable
                    onFurnitureChange={furniture => change({ ...model.plan, furniture })}
                  />
                </Suspense>
              ) : tab === 'Doors' ? (
                <WalkthroughDoors plan={model.plan} change={change} />
              ) : (
                <section className="mx-auto h-full max-w-lg space-y-4 overflow-auto p-5 text-sm">
                  <h3 className="text-lg font-semibold">Edit furniture with Claude Code</h3>
                  <p>
                    Download a copy of the layout. It contains dimensions, object IDs and furniture.
                    Check that you have permission to share the floor plan before using any external
                    service.
                  </p>
                  <Button onClick={() => download(model)}>Download layout</Button>
                  <p>
                    In the 360 Tours repository, ask your coding agent to follow
                    .agents/skills/walkthrough-layout with the file path and your changes. You can
                    also use this instruction.
                  </p>
                  <blockquote className="border-l-2 px-3">
                    Edit only the furniture array. Keep IDs unique. Use metres for x, z, width_m,
                    depth_m and height_m. Use yaw_deg from 0 to less than 360, clockwise from +Z.
                    Keep each item inside its room_id and clear of doors, walls and other items. Use
                    bed, sofa, chair, table, cabinet or counter as kind. Return JSON only.
                  </blockquote>
                  <label className="block font-medium">
                    Preview edited layout
                    <input
                      className="mt-2 block max-w-full rounded border p-2"
                      type="file"
                      accept=".json,application/json"
                      onChange={e => {
                        const f = e.target.files?.[0];
                        e.target.value = '';
                        if (f) void run('import', f);
                      }}
                    />
                  </label>
                  <p>
                    Import replaces the furniture in the preview. Choose Save layout to apply it.
                    This tool does not contact Claude.
                  </p>
                </section>
              )}
            </div>
          </>
        ) : (
          <div className="m-auto max-w-sm space-y-3 p-5">
            {query.isError ? (
              <Button onClick={reset}>Retry loading layout</Button>
            ) : query.isFetching ? (
              <p>Checking for a layout…</p>
            ) : (
              <>
                <h3 className="font-semibold">
                  {model?.plan.rooms?.length
                    ? 'This estimate has room outlines only'
                    : 'No room outlines on this floor'}
                </h3>
                <p>
                  A 3D walkthrough needs rooms and walls. A video needs enough tracked positions and
                  depth to estimate them. Let the build finish or supply a measured floor plan or
                  RoomPlan scan.
                </p>
                <Button asChild>
                  <Link to={'/tours/' + tour.id + '?review=plan'}>Review floor plan</Link>
                </Button>
                <Button variant="outline" onClick={reset}>
                  Check again
                </Button>
              </>
            )}
          </div>
        )}
      </DialogContent>
    </Dialog>
  );
}
