import { useState, type MouseEvent } from 'react';
import { planViewBox } from '@/lib/planGeometry';
import { point, placementError } from './walkthrough/layout';
import {
  addDoor,
  length,
  at,
  projection,
  type Plan,
  type Pair,
  type Wall,
} from '@/lib/walkthroughDoors';
export function WalkthroughDoors({ plan, change }: { plan: Plan; change: (next: Plan) => void }) {
  const [divide, setDivide] = useState(false);
  const [start, setStart] = useState<Pair>();
  const [message, setMessage] = useState('');
  const { walls = [], rooms = [], openings = [] } = plan;
  const view = planViewBox([
    ...rooms.flatMap(r => r.polygon.map(point)),
    ...walls.flatMap(w => [point(w.a), point(w.b)]),
  ]);
  const scale = Math.max(...view.split(' ').slice(2).map(Number)) / 40;
  function apply(next: Plan) {
    const items = (next.furniture ?? []).map(f => ({ ...f, yaw_deg: f.yaw_deg ?? 0 }));
    for (const item of items) {
      const error = placementError(next, item, items);
      if (error) {
        setMessage(error);
        return;
      }
    }
    setMessage('Check the change in 3D before saving.');
    change(next);
  }
  function place(w: Wall, center: number) {
    setMessage('');
    try {
      if (!divide) return apply(addDoor(plan, w, center));
      const end = at(w, center);
      if (!start) {
        setStart(end);
        return;
      }
      setStart(undefined);
      apply(
        addDoor(
          plan,
          { id: 'partition-' + crypto.randomUUID(), a: start, b: end, thickness_m: 0.12 },
          0.5,
          true
        )
      );
    } catch (e) {
      if (e instanceof Error) setMessage(e.message);
    }
  }
  function tap(e: MouseEvent<SVGLineElement>, w: Wall) {
    const m = e.currentTarget.getScreenCTM();
    if (!m) return;
    const p = new DOMPoint(e.clientX, e.clientY).matrixTransform(m.inverse());
    place(w, projection(w, [p.x, -p.y]));
  }
  return (
    <div className="flex h-full min-h-0 flex-col overflow-auto bg-slate-900 p-3 text-white sm:flex-row">
      <section className="shrink-0 space-y-3 text-sm sm:w-64 sm:overflow-auto sm:pr-3">
        <div className="flex gap-2">
          {['Add door', 'Add partition'].map((label, i) => (
            <button
              key={label}
              aria-pressed={divide === !!i}
              className="rounded-lg bg-slate-700 px-3 py-2 aria-pressed:bg-teal-700"
              onClick={() => {
                setDivide(!!i);
                setStart(undefined);
                setMessage('');
              }}
            >
              {label}
            </button>
          ))}
        </div>
        <p>
          {divide
            ? start
              ? 'Select the opposite wall.'
              : 'Pick two walls in one room. The divider includes a central door.'
            : 'Select a wall to place a 90 cm door. Use Enter for the midpoint.'}{' '}
          Only add doors you can verify.
        </p>
        {message && (
          <p role="status" className="text-amber-200">
            {message}
          </p>
        )}
        <div className="flex max-h-24 flex-wrap gap-2 overflow-auto sm:max-h-none">
          {openings.map(
            (o, i) =>
              o.kind !== 'window' && (
                <button
                  className="rounded border border-white/40 px-2 py-1"
                  key={o.id}
                  onClick={() =>
                    apply({
                      ...plan,
                      openings:
                        o.kind === 'door'
                          ? openings.filter(a => a !== o)
                          : openings.map(a => (a === o ? { ...o, kind: 'door' } : a)),
                    })
                  }
                >
                  {o.kind === 'door' ? 'Remove door' : 'Hinge opening'} {i + 1}
                </button>
              )
          )}
          {walls
            .filter(w => w.id.startsWith('partition-'))
            .map((w, i) => (
              <button
                className="rounded border px-2 py-1"
                key={w.id}
                onClick={() =>
                  apply({
                    ...plan,
                    walls: walls.filter(a => a !== w),
                    openings: openings.filter(o => o.wall_id !== w.id),
                  })
                }
              >
                Remove partition {i + 1}
              </button>
            ))}
        </div>
      </section>
      <svg aria-label="Door placement" viewBox={view} className="min-h-60 w-full flex-1">
        {rooms.map(r => (
          <polygon
            key={r.id}
            fill="#233448"
            points={r.polygon.map(([x, z]) => [x, -z].join(',')).join(' ')}
          />
        ))}
        {plan.furniture?.map(f => (
          <rect
            key={f.id}
            x={f.x - f.width_m / 2}
            y={-f.z - f.depth_m / 2}
            transform={'rotate(' + (f.yaw_deg ?? 0) + ' ' + f.x + ' ' + -f.z + ')'}
            width={f.width_m}
            height={f.depth_m}
            fill="#7297ad"
          />
        ))}
        {walls.map(
          (w, i) =>
            length(w) > 0 && (
              <g key={w.id}>
                <line
                  x1={w.a[0]}
                  y1={-w.a[1]}
                  x2={w.b[0]}
                  y2={-w.b[1]}
                  stroke="white"
                  strokeWidth={Math.max(scale * 0.4, w.thickness_m)}
                />
                <line
                  role="button"
                  tabIndex={0}
                  aria-label={'Wall ' + (i + 1)}
                  style={{ outline: 'none' }}
                  className="cursor-pointer stroke-transparent hover:stroke-teal-300/40 focus:stroke-teal-300"
                  x1={w.a[0]}
                  y1={-w.a[1]}
                  x2={w.b[0]}
                  y2={-w.b[1]}
                  strokeWidth={2 * scale}
                  onClick={e => tap(e, w)}
                  onKeyDown={e => {
                    if (e.key === 'Enter') place(w, 0.5);
                  }}
                />
              </g>
            )
        )}
        {openings.map((o, i) => {
          const w = walls.find(a => a.id === o.wall_id);
          if (!w || !length(w)) return null;
          const a = at(w, o.offset_m / length(w)),
            b = at(w, (o.offset_m + o.width_m) / length(w));
          return (
            <g className="pointer-events-none" key={o.id}>
              <line
                x1={a[0]}
                y1={-a[1]}
                x2={b[0]}
                y2={-b[1]}
                stroke={o.kind === 'window' ? '#6caad6' : '#42dac4'}
                strokeWidth={scale * 1.5}
              />
              <text
                x={(a[0] + b[0]) / 2}
                y={-(a[1] + b[1]) / 2}
                dominantBaseline="central"
                textAnchor="middle"
                fontSize={scale * 1.3}
              >
                {i + 1}
              </text>
            </g>
          );
        })}
        {start && <circle cx={start[0]} cy={-start[1]} r={scale * 0.65} fill="#f99d3e" />}
      </svg>
    </div>
  );
}
