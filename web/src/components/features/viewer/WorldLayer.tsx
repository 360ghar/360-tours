import { useEffect, lazy, Suspense, useRef, useState } from 'react';
import type { PublicTour } from '@/types';
export type World = NonNullable<PublicTour['worlds']>[number];
const Viewer = lazy(() => import('./WorldViewer'));
export function WorldLayer({
  worlds,
  standalone = false,
  openBuilding = false,
}: {
  worlds: World[];
  standalone?: boolean;
  openBuilding?: boolean;
}) {
  const dialog = useRef<HTMLDialogElement>(null);
  const [selected, setSelected] = useState('');
  const [open, setOpen] = useState(false);
  const building = openBuilding
    ? (worlds.find(w => w.kind === 'massing') ?? worlds.find(w => w.kind === 'exterior'))
    : undefined;
  const world = worlds.find(w => w.id === selected) ?? building ?? worlds[0];
  useEffect(() => {
    if (building?.id && dialog.current?.showModal) {
      dialog.current.showModal();
      setOpen(true);
    }
  }, [building?.id]);
  const timeline = worlds
    .slice()
    .sort((a, b) => Date.parse(a.created_at) - Date.parse(b.created_at));
  if (!world) return null;
  const content = (
    <div className="relative size-full overflow-hidden bg-slate-950 text-white">
      <div className="absolute inset-x-3 top-3 z-10 flex flex-wrap items-center justify-between gap-2">
        <select
          aria-label="3D model"
          className="rounded-lg bg-black/80 p-2"
          value={world.id}
          onChange={e => setSelected(e.target.value)}
        >
          {timeline.map((w, i) => (
            <option key={w.id} value={w.id}>
              {i + 1}. {w.kind} · {new Date(w.created_at).toLocaleDateString()}
            </option>
          ))}
        </select>
        {!standalone && (
          <button
            className="rounded-lg bg-white px-3 py-2 text-black"
            onClick={() => dialog.current?.close()}
          >
            {['massing', 'exterior'].includes(world.kind) ? 'Walk in' : 'Back to 360°'}
          </button>
        )}
      </div>
      <Suspense
        fallback={
          <p role="status" className="p-20">
            Opening 3D…
          </p>
        }
      >
        <Viewer key={world.id + world.updated_at + world.url} world={world} />
      </Suspense>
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
    </div>
  );
  if (standalone) return content;
  return (
    <>
      <button
        className="absolute right-4 top-24 z-20 rounded-full bg-black/80 px-4 py-2 text-white ring-1 ring-white/40"
        onClick={() => {
          setOpen(true);
          dialog.current?.showModal();
        }}
      >
        3D
      </button>
      <dialog
        aria-label="3D tour"
        ref={dialog}
        onClose={() => setOpen(false)}
        className="fixed inset-0 m-0 h-dvh w-screen max-h-none max-w-none bg-black p-0"
      >
        {open && content}
      </dialog>
    </>
  );
}
