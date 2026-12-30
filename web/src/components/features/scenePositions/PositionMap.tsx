import { at, length } from '@/lib/walkthroughDoors';
import type { Scene } from '@/types';
import type { components } from '@/lib/api/schema.gen';
import type { PlanPoint } from '@/lib/planGeometry';
import { isEstimatedPosition } from '@/utils/aiGeometry';

interface Props {
  scenes: Scene[];
  plan?: components['schemas']['PlanModelData'];
  rooms: components['schemas']['PlanRoom'][];
  view: string;
  scale: number;
  locked: boolean;
  point: (s: Scene) => PlanPoint | null;
  move: (id: string, point: PlanPoint) => void;
}
export function PositionMap({ scenes, rooms, plan, view, scale, locked, point, move }: Props) {
  const walls = new Map(plan?.walls?.map(w => [w.id, w]));
  return (
    <svg
      viewBox={view}
      className="w-full h-80 rounded-lg bg-[var(--color-bg-secondary)] border border-[var(--color-border)]"
      aria-label="Room positions in metres"
    >
      {rooms.map(r => {
        const center = r.polygon.reduce(
          ([a, b], [x, z]) => [a + x / r.polygon.length, b - z / r.polygon.length],
          [0, 0]
        );
        const name = r.name ?? r.room_type ?? '';
        const area = r.area_m2 != null ? r.area_m2 + ' m²' : '';
        const xs = r.polygon.map(([x]) => x);
        // Shrink the label to its room: a letter is about 0.6 of the font size wide.
        const fontSize = Math.min(
          scale * 0.65,
          (Math.max(...xs) - Math.min(...xs)) / (0.6 * Math.max(name.length, area.length))
        );
        return (
          <g key={r.id}>
            <polygon
              points={r.polygon.map(([x, z]) => x + ',' + -z).join(' ')}
              stroke="currentColor"
              fill="currentColor"
              fillOpacity=".06"
              strokeWidth={scale * 0.04}
            />
            <text
              x={center[0]}
              y={center[1]}
              fontSize={fontSize}
              textAnchor="middle"
              fill="currentColor"
            >
              <tspan>{name}</tspan>
              {area && (
                <tspan x={center[0]} dy="1.2em">
                  {area}
                </tspan>
              )}
            </text>
          </g>
        );
      })}
      <g pointerEvents="none">
        {plan?.walls?.map(w => (
          <line
            key={w.id}
            x1={w.a[0]}
            y1={-w.a[1]}
            x2={w.b[0]}
            y2={-w.b[1]}
            stroke="currentColor"
            strokeWidth={w.thickness_m}
          />
        ))}
        {plan?.openings?.map(o => {
          const w = walls.get(o.wall_id);
          if (!w || !length(w)) return null;
          const a = at(w, o.offset_m / length(w)),
            b = at(w, (o.offset_m + o.width_m) / length(w));
          return (
            <line
              key={o.id}
              x1={a[0]}
              y1={-a[1]}
              x2={b[0]}
              y2={-b[1]}
              stroke={o.kind === 'window' ? '#2563eb' : '#0d9488'}
              strokeWidth={Math.max(0.15, w.thickness_m)}
            />
          );
        })}
        {plan?.furniture?.map(f => (
          <rect
            key={f.id}
            fill="#c2410c"
            opacity=".65"
            x={-f.width_m / 2}
            y={-f.depth_m / 2}
            width={f.width_m}
            height={f.depth_m}
            transform={'translate(' + f.x + ' ' + -f.z + ') rotate(' + (f.yaw_deg ?? 0) + ')'}
          >
            <title>{f.kind}</title>
          </rect>
        ))}
      </g>
      {scenes.map(s => {
        const value = point(s);
        if (!value) return null;
        const { x, z } = value;
        return (
          <g
            key={s.id}
            role="button"
            tabIndex={0}
            aria-label={`${s.title}, x ${x} m, z ${z} m, ${isEstimatedPosition(s) ? 'estimated' : 'confirmed'}`}
            className="touch-none cursor-grab"
            transform={`translate(${x} ${-z}) scale(${scale})`}
            onPointerDown={e => {
              if (!locked) e.currentTarget.setPointerCapture(e.pointerId);
            }}
            onPointerMove={e => {
              if (!e.currentTarget.hasPointerCapture(e.pointerId)) return;
              const transform = e.currentTarget.ownerSVGElement?.getScreenCTM();
              if (!transform) return;
              const point = new DOMPoint(e.clientX, e.clientY).matrixTransform(transform.inverse());
              move(s.id, { x: point.x, z: -point.y });
            }}
            onKeyDown={e => {
              const step = e.shiftKey ? 0.5 : 0.1;
              const delta: Record<string, number[]> = {
                ArrowLeft: [-step, 0],
                ArrowRight: [step, 0],
                ArrowUp: [0, step],
                ArrowDown: [0, -step],
              };
              if (!delta[e.key]) return;
              e.preventDefault();
              const [dx, dz] = delta[e.key];
              move(s.id, { x: x + dx, z: z + dz });
            }}
          >
            {isEstimatedPosition(s) && (
              <circle
                r=".92"
                stroke="currentColor"
                strokeWidth=".08"
                strokeDasharray=".18 .12"
                fill="none"
              />
            )}
            <circle r=".65" fill="var(--color-primary-600)" />
            <path
              d="M0 -.52 L.34 .34 L0 .18 L-.34 .34Z"
              fill="white"
              transform={`rotate(${s.heading_deg ?? 0})`}
            />
            <text y="1.7" fontSize=".7" fill="currentColor" textAnchor="middle">
              {s.title}
            </text>
          </g>
        );
      })}
    </svg>
  );
}
