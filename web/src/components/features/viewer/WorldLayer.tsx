import { useEffect, lazy, Suspense, useRef, useState } from 'react';
import { Walkthrough } from '../Walkthrough';
import type { ScanScene } from './scanControls';
import type { PublicTour } from '@/types';
export type World = NonNullable<PublicTour['worlds']>[number];
const Viewer = lazy(() => import('./WorldViewer'));
export function WorldLayer({
  worlds,
  scenes,
  plans,
  standalone = false,
  openBuilding = false,
  dialogRef,
  walkIn,
}: {
  worlds: World[];
  scenes?: ScanScene[];
  plans?: PublicTour['plan_models'];
  standalone?: boolean;
  openBuilding?: boolean;
  dialogRef?: React.RefObject<HTMLDialogElement | null>;
  walkIn?: () => void;
}) {
  const internal = useRef<HTMLDialogElement>(null);
  const dialog = dialogRef ?? internal;
  const [selected, setSelected] = useState('');
  const [manual, setManual] = useState(false);
  const [dismissed, setDismissed] = useState<string>();
  const building = openBuilding
    ? (worlds.find(w => w.kind === 'massing') ?? worlds.find(w => w.kind === 'exterior'))
    : undefined;
  const floors = (plans ?? [])
    .filter(p => p.verified && p.walls.length > 0 && p.rooms.some(r => r.polygon.length >= 3))
    .sort((a, b) => a.floor_index - b.floor_index);
  const floorId = (index: number) => 'plan-' + index;
  const chosen = worlds.find(w => w.id === selected);
  const floor =
    floors.find(p => floorId(p.floor_index) === selected) ??
    (!chosen && (!building || dismissed === building.id) ? floors[0] : undefined);
  const world = floor ? undefined : (chosen ?? building ?? worlds[0]);
  const open = manual || (!!building && building.id !== dismissed);
  useEffect(() => {
    const modal = dialog.current;
    if (open && !modal?.open) modal?.showModal?.();
    else if (!open && modal?.open) modal.close();
  }, [dialog, open]);
  const timeline = worlds
    .slice()
    .sort((a, b) => Date.parse(a.created_at) - Date.parse(b.created_at));
  if (!world && !floor) return null;
  const outside = world?.kind === 'massing' || world?.kind === 'exterior';
  const content = (
    <div className="relative flex flex-col size-full overflow-hidden bg-slate-950 text-white">
      <div className="flex shrink-0 items-center justify-between gap-2 p-2 text-sm">
        <select
          aria-label="3D model"
          className="min-w-0 rounded-lg bg-slate-800 p-2"
          value={floor ? floorId(floor.floor_index) : world?.id}
          onChange={e => setSelected(e.target.value)}
        >
          {floors.map(p => (
            <option key={floorId(p.floor_index)} value={floorId(p.floor_index)}>
              Walk floor {p.floor_index}
            </option>
          ))}
          {timeline.map((w, i) => (
            <option key={w.id} value={w.id}>
              {i + 1}. {w.kind} · {new Date(w.created_at).toLocaleDateString()}
            </option>
          ))}
        </select>
        {floor && (
          <span className="text-xs text-slate-300">AI visualisation — artist’s impression</span>
        )}
        {!standalone && (
          <button
            className="shrink-0 rounded-lg bg-white px-3 py-2 text-black"
            onClick={() => {
              if (outside) walkIn?.();
              dialog.current?.close();
            }}
          >
            {outside ? 'Walk in' : 'Back to 360°'}
          </button>
        )}
      </div>
      <div className="relative min-h-0 flex-1">
        <Suspense
          fallback={
            <p role="status" className="p-20">
              Opening 3D…
            </p>
          }
        >
          {floor && <Walkthrough key={floor.floor_index} plan={floor} />}
          {world && (
            <Viewer
              key={world.id + world.updated_at + world.url}
              world={world}
              scenes={scenes}
              singleScan={
                worlds.filter(w => w.kind === 'splat' && w.provenance === 'video_capture')
                  .length === 1
              }
            />
          )}
        </Suspense>
        {world && (
          <p className="absolute bottom-4 left-4 rounded-lg bg-black/80 px-3 py-1 text-sm">
            {world.kind === 'massing' && (
              <a
                className="underline"
                href="https://www.openstreetmap.org/copyright"
                target="_blank"
                rel="noreferrer"
              >
                © OpenStreetMap contributors ·{' '}
              </a>
            )}
            {world.provenance === 'rendered_from_plan'
              ? 'AI visualisation — artist’s impression'
              : world.provenance === 'ai_generated'
                ? 'AI visualisation'
                : world.provenance.replaceAll('_', ' ')}
          </p>
        )}
      </div>
    </div>
  );
  if (standalone) return content;
  return (
    <>
      <button
        className="absolute right-4 top-24 z-20 rounded-full bg-black/80 px-4 py-2 text-white ring-1 ring-white/40"
        onClick={() => setManual(true)}
      >
        {floors.length ? 'Walk in 3D' : '3D'}
      </button>
      <dialog
        aria-label="3D tour"
        ref={dialog}
        onClose={() => {
          setManual(false);
          setSelected('');
          setDismissed(building?.id);
        }}
        className="fixed inset-0 m-0 h-dvh w-screen max-h-none max-w-none bg-black p-0"
      >
        {open && content}
      </dialog>
    </>
  );
}
