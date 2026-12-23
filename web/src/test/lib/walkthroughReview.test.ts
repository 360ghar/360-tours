import { describe, expect, it } from 'vitest';
import { Box3, PerspectiveCamera, Vector3 } from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { exportLayout, readLayout } from '@/lib/walkthroughFile';
import { addDoor, projection, type Wall } from '@/lib/walkthroughDoors';
import { scanEntry, scanControls, startPoint } from '@/components/features/viewer/scanControls';
import type { World } from '@/components/features/viewer/WorldLayer';
import type { PlanModelResponse, PublicScene } from '@/types';

const wall: Wall = { id: 'south', a: [0, 0], b: [4, 0], thickness_m: 0.12 };
const model: PlanModelResponse = {
  id: 'record',
  tour_id: 'secret-tour',
  floor_index: 0,
  source: 'video',
  verified: false,
  updated_at: '2026-12-01T00:00:00Z',
  created_at: '2026-11-20T00:00:00Z',
  plan: {
    schema: 'tours360.plan-model/1',
    units: 'm',
    rooms: [
      {
        id: 'r',
        name: 'Personal note',
        polygon: [
          [0, 0],
          [4, 0],
          [4, 4],
          [0, 4],
          [0, 0],
        ],
      },
    ],
    walls: [wall],
    furniture: [
      {
        id: 'seat',
        room_id: 'r',
        x: 1,
        z: 1,
        kind: 'chair',
        height_m: 0.8,
        width_m: 0.5,
        depth_m: 0.5,
      },
    ],
  },
};
describe('layout exchange', () => {
  const base = exportLayout(model);
  const seat = base.furniture[0];
  const read = (changes: Record<string, unknown>) =>
    readLayout(model, JSON.stringify({ ...base, ...changes }));
  it('keeps owner fields out, accepts reordered keys and previews a new valid rotation', () => {
    expect(JSON.stringify(base)).not.toMatch(/secret-tour|Personal note/);
    const next = { ...seat, yaw_deg: 45 };
    expect(
      read({
        geometry: Object.fromEntries(Object.entries(base.geometry).reverse()),
        furniture: [next],
      })
    ).toEqual([next]);
    expect(seat.yaw_deg).toBe(0);
  });
  it.each([
    { schema: 'unknown' },
    { revision: 'old' },
    { floor_index: 2 },
    { geometry: {} },
    { script: 'untrusted' },
    { furniture: [seat, seat] },
    { furniture: [{ ...seat, asset_url: 'https://example.com' }] },
    { furniture: [{ ...seat, x: 4 }] },
    { furniture: [{ ...seat, yaw_deg: 360 }] },
    { furniture: [{ ...seat, room_id: 'other' }] },
    { furniture: [seat, { ...seat, id: 'next' }] },
  ])('refuses changed geometry, unknown keys or impossible furniture %#', change => {
    expect(() => read(change)).toThrow();
  });
});
describe('door placement', () => {
  it('projects along the selected wall and preserves the rough layout', () => {
    const next = addDoor(model.plan, wall, projection(wall, [2, 0.2]));
    expect(next.openings?.[0]).toMatchObject({
      wall_id: 'south',
      kind: 'door',
      width_m: 0.9,
      offset_m: 1.55,
    });
    expect(model.plan.openings).toBeUndefined();
    expect(() => addDoor(next, wall, 0.4)).toThrow(/space/);
  });
  it('only partitions the inside of one room and keeps a gap clear', () => {
    const divider: Wall = { ...wall, id: 'p', a: [2, 0], b: [2, 4] };
    const next = addDoor(model.plan, divider, 0.5, true);
    expect(next.walls).toHaveLength(2);
    expect(next.openings?.[0].wall_id).toBe('p');
    for (const pair of [
      [
        [1, 2],
        [3, 2],
      ],
      [
        [2, 0],
        [2, 5],
      ],
      [
        [0, 0],
        [0.6, 0],
      ],
      [
        [1, 0],
        [3, 0],
      ],
    ]) {
      const [a, b] = pair as [Wall['a'], Wall['b']];
      expect(() => addDoor(next, { ...wall, a, b }, 0.5, true)).toThrow();
    }
  });
});
describe('recorded scan camera', () => {
  const bounds = new Box3(new Vector3(-3, -1, -5), new Vector3(3, 3, 1));
  const scan = { kind: 'splat', provenance: 'video_capture' } as World;
  const first = {
    room_key: 'frame-0',
    provenance: 'ai_generated',
    position_m: { x: 1, y: 1.5, z: 3, estimated: true },
  } as PublicScene;
  it('reflects plan Z exactly once and avoids guessing between multiple reconstructions', () => {
    const entry = scanEntry([scan], [first]);
    expect(startPoint(bounds, entry).toArray()).toEqual([1, 1.5, -3]);
    expect(scanEntry([scan, scan], [first])).toBeUndefined();
    expect(scanEntry([scan], [first, first])).toBeUndefined();
    expect(scanEntry([{ ...scan, transform_4x4: [1] }], [first])).toBeUndefined();
    expect(startPoint(bounds, { position_m: { x: 99, y: 0, z: 1 } })).toEqual(
      bounds.getCenter(new Vector3())
    );
  });
  it('supports WASD and touch, cancels held movement on blur and restores orbit', () => {
    const canvas = document.createElement('canvas');
    const camera = new PerspectiveCamera();
    camera.position.set(4, 6, 4);
    const orbit = new OrbitControls(camera, canvas);
    // Router tests install Node's AbortController globally. DOM listener options
    // require a signal from jsdom, available in an unmodified child window.
    const frame = document.createElement('iframe');
    document.body.append(frame);
    const stop = new (frame.contentWindow as Window & typeof globalThis).AbortController();
    frame.remove();
    const control = scanControls(canvas, camera, orbit, bounds, stop.signal, first);
    control.switchMode(true);
    window.dispatchEvent(new KeyboardEvent('keydown', { code: 'KeyW' }));
    control.step(1);
    control.step(81);
    expect(camera.position.z).toBeLessThan(-3);
    control.hold(1, 'KeyD');
    control.step(121);
    expect(camera.position.x).toBeGreaterThan(1);
    window.dispatchEvent(new Event('blur'));
    const last = camera.position.clone();
    control.step(191);
    expect(camera.position).toEqual(last);
    control.switchMode(false);
    expect(camera.position.y).toBeCloseTo(6);
    expect(orbit.enabled).toBe(true);
    stop.abort();
    orbit.dispose();
  });
});

it('rejects a partition through a narrow recess between sample points', () => {
  const plan: PlanModelResponse['plan'] = {
    ...model.plan, walls: [], openings: [],
    rooms: [{ id: 'notch', polygon: [
      [0, 0], [8, 0], [8, 4], [4.04, 4], [4.04, 1], [4.01, 1], [4.01, 4], [0, 4],
    ] }],
  };
  expect(() => addDoor(plan, { ...wall, a: [0, 2], b: [8, 2] }, 0.5, true)).toThrow(/inside/);
  expect(() => addDoor(plan, { ...wall, a: [0, 1], b: [8, 1] }, 0.5, true)).not.toThrow();
});
