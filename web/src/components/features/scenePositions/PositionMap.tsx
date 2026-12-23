import type { Scene } from '@/types';
import type { components } from '@/lib/api/schema.gen';
import type { PlanPoint } from '@/lib/planGeometry';
import { isEstimatedPosition } from '@/utils/aiGeometry';

interface Props {
  scenes: Scene[];
  rooms: components['schemas']['PlanRoom'][];
  view: string;
  scale: number;
  locked: boolean;
  point: (s: Scene) => PlanPoint | null;
  move: (id: string, point: PlanPoint) => void;
}
export function PositionMap({ scenes, rooms, view, scale, locked, point, move }: Props) {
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
              fontSize={scale * 0.65}
              textAnchor="middle"
              fill="currentColor"
            >
              {r.name ?? r.room_type} {r.area_m2 != null && r.area_m2 + ' m²'}
            </text>
          </g>
        );
      })}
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
