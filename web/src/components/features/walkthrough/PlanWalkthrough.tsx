import { FloorMap, type PaintMap } from './FloorMap';
import { useEffect, useRef, useState, useLayoutEffect, useMemo, useCallback } from 'react';
import {
  ArrowUp,
  ArrowLeft,
  ArrowDown,
  ArrowRight,
  DoorOpen,
  Armchair,
  Footprints,
  MapPin,
  Plus,
  RotateCcw,
  RotateCw,
  Trash2,
  ChevronDown,
} from 'lucide-react';
import { createEngine, type DoorHint } from './engine';
import {
  bounds,
  candidates,
  placementError,
  prepare,
  sizes,
  roomAt,
  type WalkPlan,
  type StoredItem,
  type Furniture,
  type Room,
} from './layout';
import './walkthrough.css';
export type { Furniture, WalkPlan } from './layout';
export interface PlanWalkthroughProps {
  plan: WalkPlan;
  furniture?: StoredItem[] | null;
  editable?: boolean;
  onFurnitureChange?: (items: Furniture[]) => void;
  className?: string;
}
function label(room: Room, index: number) {
  const kind = room.room_type?.replaceAll('_', ' ');
  return (
    room.name?.trim() ||
    (kind ? kind[0].toUpperCase() + kind.slice(1) + ' ' + (index + 1) : 'Room ' + (index + 1))
  );
}
const kinds = Object.keys(sizes) as Furniture['kind'][];
const title = (f: Furniture) => f.kind[0].toUpperCase() + f.kind.slice(1);
const directions = [
  ['KeyW', 'Move forward', ArrowUp, 0, 0.1, 'ArrowUp'],
  ['KeyA', 'Move left', ArrowLeft, -0.1, 0, 'ArrowLeft'],
  ['KeyD', 'Move right', ArrowRight, 0.1, 0, 'ArrowRight'],
  ['KeyS', 'Move backward', ArrowDown, 0, -0.1, 'ArrowDown'],
] as const;
function fallbackMap(
  room: Room,
  items: Furniture[],
  choose: (id: string) => void,
  selected: string
) {
  const b = bounds(room);
  return (
    <svg
      role="img"
      aria-label="Room plan"
      className="walk-fallback"
      viewBox={[
        b.x - b.width / 2 - 0.4,
        -b.z - b.depth / 2 - 0.4,
        b.width + 0.8,
        b.depth + 0.8,
      ].join(' ')}
    >
      <polygon
        points={room.polygon.map(([x, z]) => x + ',' + -z).join(' ')}
        fill="#f7eddc"
        stroke="#be9872"
        strokeWidth=".06"
      />
      {items
        .filter(f => f.room_id === room.id)
        .map(f => (
          <rect
            key={f.id}
            transform={'translate(' + f.x + ' ' + -f.z + ') rotate(' + f.yaw_deg + ')'}
            x={-f.width_m / 2}
            y={-f.depth_m / 2}
            width={f.width_m}
            height={f.depth_m}
            rx=".05"
            onClick={() => choose(f.id)}
            fill={selected === f.id ? '#ea5917' : '#507672'}
          >
            <title>{title(f)}</title>
          </rect>
        ))}
    </svg>
  );
}
export function PlanWalkthrough({
  plan,
  furniture,
  editable = false,
  onFurnitureChange,
  className,
}: PlanWalkthroughProps) {
  // A new object identity from a query or furniture edit must not reset the camera.
  const shape = JSON.stringify({
    rooms: plan.rooms,
    walls: plan.walls,
    openings: plan.openings,
    ceiling_height_m: plan.ceiling_height_m,
  });
  const geometry = useMemo(() => JSON.parse(shape) as WalkPlan, [shape]);
  const rooms = useMemo(() => prepare(geometry).rooms, [geometry]);
  const stored = furniture ?? plan.furniture ?? [];
  const items = stored.map(f => ({ ...f, yaw_deg: f.yaw_deg ?? 0 }));
  return (
    <div className={'walk-stage ' + (className ?? '')} data-testid="plan-walkthrough">
      {rooms.length ? (
        <Session
          key={shape}
          plan={geometry}
          rooms={rooms}
          items={items}
          change={editable ? onFurnitureChange : undefined}
        />
      ) : (
        <p className="walk-empty" role="status">
          A floor plan with room outlines is required for a walkthrough.
        </p>
      )}
    </div>
  );
}
function Session({
  plan,
  rooms,
  items,
  change,
}: {
  plan: WalkPlan;
  rooms: Room[];
  items: Furniture[];
  change?: PlanWalkthroughProps['onFurnitureChange'];
}) {
  const session = useRef<HTMLDivElement>(null);
  useEffect(() => {
    // Some touch browsers suppress the compatibility click after a multi-touch
    // camera gesture. Activate a completed button tap exactly once in that case.
    const root = session.current!;
    function tap(e: TouchEvent) {
      if (
        !e.cancelable ||
        e.touches.length ||
        e.changedTouches.length !== 1 ||
        !(e.target instanceof Element)
      )
        return;
      const target = e.target.closest('button,polygon[role=button]');
      if (!target || target.closest('.walk-pad')) return;
      const finger = e.changedTouches[0];
      if (
        document
          .elementFromPoint(finger.clientX, finger.clientY)
          ?.closest('button,polygon[role=button]') !== target
      )
        return;
      e.preventDefault();
      if (target instanceof HTMLButtonElement) target.click();
      else target.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
    root.addEventListener('touchend', tap, { passive: false });
    return () => root.removeEventListener('touchend', tap);
  }, []);
  const host = useRef<HTMLDivElement>(null);
  const engine = useRef<ReturnType<typeof createEngine> | null>(null);
  const paint = useRef<PaintMap>(null);
  const [mapOpen, setMapOpen] = useState(false);
  const [roomId, setRoom] = useState(rooms[0].id);
  const [edit, setEdit] = useState(false);
  const [selected, choose] = useState('');
  const [hint, setHint] = useState<DoorHint>(null);
  const [fallback, fail] = useState(false);
  const [notice, setNotice] = useState('');
  const room = rooms.find(r => r.id === roomId) ?? rooms[0];
  const current = items.find(f => f.id === selected);
  const editing = !!change && (edit || fallback);
  const timer = useRef<number | undefined>(undefined);
  const note = useCallback((text: string) => {
    window.clearTimeout(timer.current);
    setNotice(text);
    timer.current = window.setTimeout(() => setNotice(''), 3100);
  }, []);
  const commit = useRef<((f: Furniture) => void) | null>(null);
  useLayoutEffect(() => {
    commit.current = item => {
      if (!change) return;
      const error = placementError(plan, item, items);
      if (error) {
        note(error);
        return;
      }
      change(items.map(f => (f.id === item.id ? item : f)));
      if (item.room_id !== roomId) jump(item.room_id, false);
    };
  });
  useEffect(() => {
    if (!host.current || fallback) return;
    const root = host.current;
    try {
      engine.current = createEngine(root, plan, {
        room: setRoom,
        paint: (...args) => paint.current?.(...args),
        select: choose,
        change: f => commit.current?.(f),
        hint: setHint,
        note,
        fail: () => fail(true),
      });
    } catch {
      root.replaceChildren();
      queueMicrotask(() => fail(true));
    }
    return () => {
      engine.current?.dispose();
      engine.current = null;
      window.clearTimeout(timer.current);
    };
  }, [plan, fallback, note]);
  useEffect(() => {
    engine.current?.sync(items, selected);
    engine.current?.setEditing(editing);
  }, [items, editing, selected]);
  useEffect(() => {
    function escape(event: KeyboardEvent) {
      if (
        event.key !== 'Escape' ||
        event.defaultPrevented ||
        (event.target instanceof Element && event.target.closest('[role="alertdialog"]'))
      )
        return;
      if (mapOpen && !editing) {
        event.preventDefault();
        event.stopPropagation();
        setMapOpen(false);
        return;
      }
      const dragged = engine.current?.cancelDrag();
      if (dragged || (editing && !fallback)) {
        event.stopPropagation();
        event.preventDefault();
        if (!dragged) {
          choose('');
          setEdit(false);
        }
      }
    }
    window.addEventListener('keydown', escape, true);
    return () => window.removeEventListener('keydown', escape, true);
  }, [editing, fallback, mapOpen]);
  function jump(id: string, clear = true) {
    const next = rooms.find(r => r.id === id);
    if (!next) return;
    if (clear) choose('');
    if (fallback) setRoom(id);
    else engine.current?.enter(next);
  }
  function adjust(dx: number, dz: number, rotation = 0) {
    if (!current || !editing) return;
    const x = Math.round((current.x + dx) * 1000) / 1000,
      z = Math.round((current.z + dz) * 1000) / 1000;
    commit.current?.({
      ...current,
      x,
      z,
      yaw_deg: (current.yaw_deg + rotation + 360) % 360,
      room_id: roomAt(prepare(plan), { x, z })?.id ?? '',
    });
  }
  function add(kind: Furniture['kind']) {
    if (!change || !editing || !kind) return;
    if (items.length >= 200) {
      note('A floor can hold up to 200 items.');
      return;
    }
    const [width_m, depth_m, height_m] = sizes[kind];
    const id =
      crypto.randomUUID?.() ??
      Array.from(crypto.getRandomValues(new Uint8Array(16)), b =>
        b.toString(16).padStart(2, '0')
      ).join('');
    for (const p of candidates(room))
      for (const yaw_deg of [0, 90]) {
        const f = {
          kind,
          id,
          room_id: room.id,
          x: Math.round(p.x * 100) / 100,
          z: Math.round(p.z * 100) / 100,
          width_m,
          depth_m,
          height_m,
          yaw_deg,
        };
        if (!placementError(plan, f, items)) {
          change([...items, f]);
          choose(id);
          return;
        }
      }
    note('No clear space for this item. Try another room or move existing furniture.');
  }
  const selectedName = current
    ? title(current) + ' · ' + current.yaw_deg.toFixed(0) + '°'
    : 'Select item';
  return (
    <div
      ref={session}
      className="walk-session"
      data-mode={fallback ? 'plan' : editing ? 'edit' : 'walk'}
      onKeyDown={e => {
        if (!editing || !current || e.target instanceof HTMLSelectElement) return;
        const direction = directions.find(d => d[5] === e.key);
        if (direction) {
          e.preventDefault();
          adjust(direction[3], direction[4]);
        }
      }}
    >
      <div className="walk-host" ref={host} />
      {fallback && fallbackMap(room, items, choose, selected)}
      <div className="walk-toolbar">
        <label className="walk-chip walk-room">
          <MapPin size={16} />
          <select
            aria-label="Go to room"
            value={room.id}
            onChange={e => {
              jump(e.target.value);
              e.target.blur();
            }}
          >
            {rooms.map((r, i) => (
              <option key={r.id} value={r.id}>
                {label(r, i)}
              </option>
            ))}
          </select>
          <ChevronDown size={14} />
        </label>
        {!fallback && change && (
          <button
            className="walk-chip"
            onClick={() => {
              setMapOpen(false);
              setEdit(!edit);
              choose('');
              setNotice('');
            }}
            type="button"
          >
            {editing ? (
              <>
                <Footprints size={17} />
                Walk
              </>
            ) : (
              <>
                <Armchair size={17} />
                Furnish
              </>
            )}
          </button>
        )}
      </div>
      <FloorMap
        ref={paint}
        plan={plan}
        items={items}
        current={roomId}
        open={mapOpen}
        visible={!editing && !fallback}
        toggle={() => setMapOpen(v => !v)}
        label={label}
        choose={jump}
      />
      <div className="walk-caption">
        {fallback
          ? '3D unavailable · 2D plan'
          : editing
            ? 'Furniture layout'
            : 'Artist’s impression'}
      </div>
      {!editing && !fallback && (
        <>
          <div className="walk-crosshair" />
          <div className="walk-pad" role="group" aria-label="Walk controls">
            {directions.map(([code, name, Icon]) => (
              <button
                key={code}
                type="button"
                aria-label={name}
                onPointerDown={e => {
                  e.currentTarget.setPointerCapture(e.pointerId);
                  engine.current?.hold(code, true);
                }}
                onPointerUp={() => engine.current?.hold(code, false)}
                onPointerCancel={() => engine.current?.hold(code, false)}
                onLostPointerCapture={() => engine.current?.hold(code, false)}
                onClick={e => {
                  if (e.detail === 0) {
                    engine.current?.hold(code, true);
                    window.setTimeout(() => engine.current?.hold(code, false), 175);
                  }
                }}
              >
                <Icon size={20} />
              </button>
            ))}
          </div>
          {hint && (
            <button
              className="walk-door walk-chip"
              aria-label={hint}
              type="button"
              onClick={() => engine.current?.toggle()}
            >
              <DoorOpen size={19} />
              {hint}
              <kbd>E</kbd>
            </button>
          )}
          <div className="walk-help">
            Drag to look<span> · WASD or arrows to move</span>
          </div>
        </>
      )}
      {editing && change && (
        <div className="walk-edit">
          <div className="walk-menu">
            <label className="walk-chip">
              <Plus size={18} />
              <select
                aria-label="Add furniture"
                value=""
                onChange={e => {
                  add(e.target.value as Furniture['kind']);
                  host.current?.querySelector('canvas')?.focus({ preventScroll: true });
                }}
              >
                <option value="" disabled>
                  Add item
                </option>
                {kinds.map(k => (
                  <option key={k} value={k}>
                    {k[0].toUpperCase() + k.slice(1)}
                  </option>
                ))}
              </select>
            </label>
            {items.length > 0 && (
              <label className="walk-chip walk-item">
                {selectedName}
                <select
                  aria-label="Select furniture"
                  value={current?.id ?? ''}
                  onChange={e => {
                    const f = items.find(item => item.id === e.target.value);
                    choose(e.target.value);
                    if (f && f.room_id !== roomId) jump(f.room_id, false);
                    host.current?.querySelector('canvas')?.focus({ preventScroll: true });
                  }}
                >
                  <option value="">Select item</option>
                  {items.map((f, i) => (
                    <option value={f.id} key={f.id}>
                      {i + 1}. {title(f)} ·{' '}
                      {label(
                        rooms.find(r => r.id === f.room_id) ?? room,
                        rooms.findIndex(r => r.id === f.room_id)
                      )}
                    </option>
                  ))}
                </select>
                <ChevronDown size={14} />
              </label>
            )}
          </div>
          {current ? (
            <div className="walk-row">
              {fallback &&
                directions.map(([code, name, Icon, x, z]) => (
                  <button type="button" key={code} aria-label={name} onClick={() => adjust(x, z)}>
                    <Icon size={16} />
                  </button>
                ))}
              {!fallback && (
                <span>
                  {current.width_m} × {current.depth_m} m
                </span>
              )}
              <button
                type="button"
                aria-label="Rotate left 15 degrees"
                onClick={() => adjust(0, 0, -15)}
              >
                <RotateCcw size={19} />
              </button>
              <button
                type="button"
                aria-label="Rotate right 15 degrees"
                onClick={() => adjust(0, 0, 15)}
              >
                <RotateCw size={19} />
              </button>
              <button
                type="button"
                aria-label="Remove furniture"
                onClick={() => {
                  change(items.filter(f => f.id !== current.id));
                  choose('');
                }}
              >
                <Trash2 size={18} />
              </button>
            </div>
          ) : (
            <span className="walk-tip">
              {fallback
                ? 'Select an item to adjust its position'
                : 'Drag items to move · Arrows adjust by 10 cm'}
            </span>
          )}
        </div>
      )}
      {notice && (
        <div className="walk-notice" role="status">
          {notice}
        </div>
      )}
    </div>
  );
}
