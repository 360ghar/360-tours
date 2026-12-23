import { useImperativeHandle, useMemo, useRef, type Ref } from 'react';
import { Map as MapIcon, X } from 'lucide-react';
import {
  hinge,
  prepare,
  radians,
  type Box,
  type Point,
  type WalkPlan,
  type Furniture,
  type Room,
} from './layout';
import { planViewBox } from '@/lib/planGeometry';

export type PaintMap = (at: Point, yaw: number, doorAngles: number[]) => void;
type MapProps = {
  ref: Ref<PaintMap>;
  plan: WalkPlan;
  items: Furniture[];
  current: string;
  open: boolean;
  visible: boolean;
  toggle: () => void;
  choose: (id: string) => void;
  label: (room: Room, index: number) => string;
};
function segment(b: Box, key: number, color: string) {
  return (
    <rect
      key={key}
      transform={'translate(' + b.x + ' ' + -b.z + ') rotate(' + -b.angle / radians + ')'}
      x={-b.width / 2}
      y={-b.depth / 2}
      width={b.width}
      height={b.depth}
      fill={color}
    />
  );
}
export function FloorMap({
  ref,
  plan,
  items,
  current,
  open,
  visible,
  toggle,
  choose,
  label,
}: MapProps) {
  const frame = useMemo(() => prepare(plan), [plan]);
  const view = useMemo(
    () =>
      planViewBox(
        frame.rooms.flatMap(r => r.polygon.map(([x, z]) => ({ x, z }))),
        0.4,
        2
      ),
    [frame]
  );
  const scale = Math.max(...view.split(' ').slice(2).map(Number)) / 23;
  const viewer = useRef<SVGGElement>(null);
  const leaves = useRef<(SVGGElement | null)[]>([]);
  // Update only SVG transforms on camera frames. No React rerenders during a walk.
  useImperativeHandle(
    ref,
    () => (at, yaw, angles) => {
      viewer.current?.setAttribute(
        'transform',
        'translate(' + at.x + ' ' + -at.z + ') rotate(' + yaw / radians + ') scale(' + scale + ')'
      );
      angles.forEach((angle, i) =>
        leaves.current[i]?.setAttribute('transform', 'rotate(' + -angle / radians + ')')
      );
    },
    [scale]
  );
  return (
    <div className="walk-map" hidden={!visible}>
      <button
        type="button"
        aria-expanded={open}
        aria-label="Floor plan"
        className="walk-chip"
        onClick={toggle}
      >
        {open ? <X size={17} /> : <MapIcon size={17} />}Floor plan
      </button>
      <div className="walk-chart" hidden={!open}>
        <svg viewBox={view} role="group" aria-label="Floor plan rooms">
          {frame.rooms.map((r, i) => (
            <polygon
              key={r.id}
              role="button"
              tabIndex={0}
              aria-label={'Go to ' + label(r, i)}
              aria-pressed={current === r.id}
              points={r.polygon.map(([x, z]) => x + ',' + -z).join(' ')}
              fill={current === r.id ? '#ffdeab' : '#e1e7e5'}
              stroke="#738487"
              strokeWidth={scale * 0.04}
              onClick={() => choose(r.id)}
              onKeyDown={event => {
                if (event.key === 'Enter' || event.key === ' ') {
                  event.preventDefault();
                  choose(r.id);
                }
              }}
            >
              <title>{label(r, i)}</title>
            </polygon>
          ))}
          <g pointerEvents="none">
            {frame.panels.filter(p => p.base === 0).map((p, i) => segment(p, i, '#344951'))}
            {frame.gaps
              .filter(g => g.opening.kind === 'window')
              .map((p, i) => segment(p, i, '#599eb7'))}
            {items.map(f => (
              <rect
                key={f.id}
                transform={'translate(' + f.x + ' ' + -f.z + ') rotate(' + f.yaw_deg + ')'}
                x={-f.width_m / 2}
                y={-f.depth_m / 2}
                width={f.width_m}
                height={f.depth_m}
                rx={0.06}
                fill="#84968d"
                stroke="#3c6058"
                strokeWidth={scale * 0.065}
              />
            ))}
            {frame.doors.map((d, i) => {
              const pivot = hinge(d);
              return (
                <g key={d.opening.id} transform={'translate(' + pivot.x + ' ' + -pivot.z + ')'}>
                  <g
                    ref={node => {
                      leaves.current[i] = node;
                    }}
                  >
                    <path
                      d={'M0 0H' + d.width}
                      stroke="#ad410b"
                      strokeWidth={Math.max(d.depth, scale * 0.25)}
                      strokeLinecap="round"
                    />
                  </g>
                </g>
              );
            })}
            <g ref={viewer} data-testid="walk-position">
              <path d="M0 0L-1.08 -1.94Q0 -2.54 1.08 -1.94Z" fill="#d44c13" fillOpacity=".45" />
              <path
                d="M0 -1.25L.87 .86L0 .59L-.87 .86Z"
                fill="#b53808"
                stroke="white"
                strokeWidth=".2"
                strokeLinejoin="round"
              />
            </g>
          </g>
        </svg>
        <span>Choose a room</span>
      </div>
    </div>
  );
}
