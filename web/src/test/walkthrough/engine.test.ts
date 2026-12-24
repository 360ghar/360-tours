import { afterEach, expect, it, vi } from 'vitest';
import * as THREE from 'three';
import { createEngine } from '@/components/features/walkthrough/engine';
import {
  doorSlab,
  free,
  itemBox,
  overlap,
  placementError,
  prepare,
  type Furniture,
  type Layout,
  type WalkPlan,
} from '@/components/features/walkthrough/layout';

// Keep the real controller, frame timing, placement and collision code in jsdom.
vi.mock('three', async importOriginal => ({
  ...(await importOriginal<typeof import('three')>()),
  WebGLRenderer: class {
    domElement = document.createElement('canvas');
    shadowMap = {};
    setPixelRatio() {}
    setSize() {}
    dispose() {}
  },
}));
vi.mock('@/components/features/walkthrough/model', () => ({
  makeModel: (_scene: THREE.Scene, layout: Layout) => ({
    doors: layout.doors.map(() => new THREE.Group()),
    overhead: new THREE.Group(),
    furnish: () => new THREE.Group(),
    render: vi.fn(),
    resetStaging: vi.fn(),
    dispose: vi.fn(),
  }),
}));

const plan: WalkPlan = {
  rooms: [0, 3].map(z => ({
    id: String(z),
    polygon: [
      [-2, z],
      [2, z],
      [2, z + 3],
      [-2, z + 3],
    ],
  })),
  walls: [{ id: 'w', a: [-2, 3], b: [2, 3], thickness_m: 0.12 }],
  openings: [{ id: 'd', wall_id: 'w', kind: 'door', width_m: 1, offset_m: 1.5 }],
};
const layout = prepare(plan);
function chair(x: number, z: number): Furniture {
  return {
    id: 'c',
    kind: 'chair',
    room_id: z < 3 ? '0' : '3',
    x,
    z,
    width_m: 0.5,
    depth_m: 0.5,
    height_m: 0.93,
    yaw_deg: 0,
  };
}

let engine: ReturnType<typeof createEngine>;
const tick = (ms = 32) => vi.advanceTimersByTime(ms);
function start() {
  vi.useFakeTimers();
  // setup.ts installs Node's signal for router requests. DOM listeners need
  // the browser implementation from an unmodified jsdom window.
  const frame = document.body.appendChild(document.createElement('iframe'));
  vi.stubGlobal(
    'AbortController',
    (frame.contentWindow as Window & typeof globalThis).AbortController
  );
  frame.remove();
  vi.stubGlobal('matchMedia', () => ({ matches: false }));
  vi.stubGlobal(
    'ResizeObserver',
    class {
      observe() {}
      disconnect() {}
    }
  );
  const paint = vi.fn<Parameters<typeof createEngine>[2]['paint']>();
  engine = createEngine(document.createElement('div'), plan, {
    room: vi.fn(),
    select: vi.fn(),
    change: vi.fn(),
    note: vi.fn(),
    hint: vi.fn(),
    paint,
    fail: () => {
      throw Error('Engine frame failed');
    },
  });
  engine.sync([], '');
  tick();
  return () => paint.mock.lastCall!;
}
afterEach(() => {
  engine?.dispose();
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

it('relocates a viewer covered by a furniture update and keeps walking available', () => {
  const frame = start();
  const [{ x, z }] = frame();
  const item = chair(x, z);
  expect(placementError(plan, item, [])).toBeNull();
  engine.sync([item], '');
  tick();
  const [safe] = frame();
  expect(free(layout, safe, [itemBox(item), doorSlab(layout.doors[0], 0)])).toBe(true);
  engine.hold('KeyW', true);
  tick(160);
  engine.hold('KeyW', false);
  expect(frame()[0]).not.toEqual(safe);
});

it('preserves a valid position and heading when unrelated furniture changes', () => {
  const frame = start();
  engine.hold('KeyA', true);
  tick(160);
  engine.hold('KeyA', false);
  const [position, yaw] = frame();
  engine.sync([chair(1.5, 2.4)], '');
  tick();
  expect(frame()[0]).toEqual(position);
  expect(frame()[1]).toEqual(yaw);
});

it('interrupts a swing when a new chair blocks the remaining arc', () => {
  const frame = start();
  const item = chair(-0.475, 3.75),
    door = layout.doors[0];
  expect(placementError(plan, item, [])).toBeNull();
  engine.toggle();
  tick();
  const partial = frame()[2][0];
  expect(partial).toBeGreaterThan(0);
  expect(overlap(doorSlab(door, partial), itemBox(item))).toBe(false);
  expect(overlap(doorSlab(door, Math.PI / 2), itemBox(item))).toBe(true);
  engine.setEditing(true);
  engine.sync([item], '');
  tick(800);
  engine.setEditing(false);
  tick();
  expect(overlap(doorSlab(door, frame()[2][0]), itemBox(item))).toBe(false);
});
