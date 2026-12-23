import { useState, useEffect, useRef } from 'react';
import type { Viewer } from '@photo-sphere-viewer/core';
import {
  loadDepth,
  measurementPoint,
  distance,
  sceneLabel,
  type DepthMap,
  type Point3,
} from '@/lib/viewerMedia';
import { planViewBox, normalizeDeg } from '@/lib/planGeometry';
import { viewerPositionToDegrees } from '@/utils/coordinates';
import type { PublicScene } from '@/types';
export interface ViewerPlan {
  floor_index: number;
  verified: boolean;
  north_deg?: number | null;
  rooms?: { id: string; polygon: number[][] }[];
  walls?: { a: number[]; b: number[] }[];
}
function Minimap({
  plan,
  scene,
  viewer,
}: {
  plan: ViewerPlan;
  scene: PublicScene;
  viewer: Viewer;
}) {
  const arrow = useRef<SVGGElement>(null);
  useEffect(() => {
    const rotate = () =>
      arrow.current?.setAttribute(
        'transform',
        'rotate(' +
          normalizeDeg((scene.heading_deg ?? 0) + (viewer.getPosition().yaw * 180) / Math.PI) +
          ')'
      );
    rotate();
    viewer.addEventListener('position-updated', rotate);
    return () => viewer.removeEventListener('position-updated', rotate);
  }, [viewer, scene.heading_deg]);
  const rooms = plan.rooms ?? [],
    walls = plan.walls ?? [];
  const position = scene.position_m;
  const points = [...rooms.flatMap(r => r.polygon), ...walls.flatMap(w => [w.a, w.b])].map(
    ([x, z]) => ({ x, z })
  );
  if (!points.length) return null;
  const view = planViewBox(position ? [...points, position] : points);
  const unit = Math.max(...view.split(' ').slice(2).map(Number)) / 32;
  return (
    <details open className="rounded-lg bg-slate-950/85 p-2 text-xs text-white">
      <summary className="cursor-pointer">
        Floor {plan.floor_index} {(!plan.verified || position?.estimated) && '· Estimated'}
      </summary>
      <svg className="h-28 w-36" viewBox={view} aria-label="Floor layout and viewing direction">
        {rooms.map(r => (
          <polygon
            key={r.id}
            points={r.polygon.map(([x, z]) => x + ',' + -z).join(' ')}
            stroke="white"
            strokeWidth={unit * 0.2}
            fill="#ffffff1a"
          />
        ))}
        {walls.map(({ a, b }, i) => (
          <line
            key={i}
            x1={a[0]}
            y1={-a[1]}
            x2={b[0]}
            y2={-b[1]}
            stroke="white"
            strokeWidth={unit * 0.35}
          />
        ))}
        {position && (
          <g transform={'translate(' + position.x + ' ' + -position.z + ') scale(' + unit + ')'}>
            <g ref={arrow}>
              <path d="M0 0 L-2 -4 Q0 -5 2 -4 Z" fill="#67e8f9" />
            </g>
            <circle r="1" fill="cyan" stroke="white" strokeWidth=".3" />
          </g>
        )}
      </svg>
      {plan.north_deg != null && (
        <span>
          N{' '}
          <span className="inline-block" style={{ transform: 'rotate(' + plan.north_deg + 'deg)' }}>
            ↑
          </span>
        </span>
      )}
    </details>
  );
}
function Measure({ scene, viewer }: { scene: PublicScene; viewer: Viewer }) {
  const [active, setActive] = useState(false);
  const [text, setText] = useState('');
  const url = scene.assets?.depth_url,
    mask = scene.assets?.fill_mask_url,
    crop = scene.assets?.coverage;
  useEffect(() => {
    if (!active || !url) return;
    const controller = new AbortController();
    let map: DepthMap | undefined, first: Point3 | undefined;
    function click(event: import('@photo-sphere-viewer/core').events.ClickEvent) {
      if (!map) return;
      const ray = viewerPositionToDegrees(event.data);
      const point = measurementPoint(map, ray, crop);
      if (!point) {
        setText('No depth here. Choose another point.');
        return;
      }
      if (!first) {
        first = point;
        setText('Choose the second point.');
        return;
      }
      setText('Estimated distance ' + distance(first, point).toFixed(2) + ' m');
      first = undefined;
    }
    loadDepth(url, mask, controller.signal)
      .then(data => {
        if (controller.signal.aborted) return;
        map = data;
        setText('Choose the first point.');
        viewer.addEventListener('click', click);
      })
      .catch(() => {
        if (!controller.signal.aborted) setText('Measurement unavailable.');
      });
    return () => {
      controller.abort();
      viewer.removeEventListener('click', click);
    };
  }, [active, url, mask, viewer, crop]);
  if (!url) return null;
  return (
    <div className="rounded-lg bg-black/80 p-2">
      <button
        aria-pressed={active}
        onClick={() => {
          setText('Loading depth…');
          setActive(!active);
        }}
      >
        {active ? 'Exit measurement' : 'Measure'}
      </button>
      {active && (
        <p role="status" className="max-w-40">
          {text}
        </p>
      )}
    </div>
  );
}
export function RoomTools({
  viewer,
  scene,
  plans,
}: {
  viewer: Viewer;
  scene: PublicScene;
  plans?: ViewerPlan[];
}) {
  const plan = plans?.find(p => p.floor_index === (scene.floor_index ?? 0));
  const label = sceneLabel(scene);
  return (
    <div className="absolute top-20 left-3 z-10 flex flex-col items-start gap-2 text-sm text-white">
      {label && <span className="rounded bg-black/85 px-2 py-1">{label}</span>}
      {plan && <Minimap plan={plan} scene={scene} viewer={viewer} />}
      {scene.assets?.depth_url && <Measure viewer={viewer} scene={scene} />}
    </div>
  );
}
