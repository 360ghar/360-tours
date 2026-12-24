import { describe, it, expect } from 'vitest';
import {
  prepare,
  doorSlab,
  move,
  placementError,
  spawn,
  canSwing,
  type WalkPlan,
  type Furniture,
  inside,
} from '@/components/features/walkthrough/layout';

const plan: WalkPlan = {
  rooms: [
    {
      id: 'a',
      polygon: [
        [0, 0],
        [4, 0],
        [4, 4],
        [0, 4],
        [0, 0],
      ],
    },
    {
      id: 'b',
      polygon: [
        [4, 0],
        [8, 0],
        [8, 4],
        [4, 4],
      ],
    },
  ],
  walls: [{ id: 'w', a: [4, 0], b: [4, 4], thickness_m: 0.16 }],
  openings: [
    { id: 'door', wall_id: 'w', kind: 'door', offset_m: 1.5, width_m: 1 },
    { id: 'glass', wall_id: 'w', kind: 'window', offset_m: 0.1, width_m: 1.2, sill_m: 0.9 },
  ],
};
const table: Furniture = {
  kind: 'table',
  id: 't',
  room_id: 'a',
  x: 2,
  z: 2,
  width_m: 1.4,
  depth_m: 0.7,
  height_m: 0.8,
  yaw_deg: 0,
};
const base = prepare(plan);
describe('metric walkthrough', () => {
  it('stops a long stride at walls, glazing and closed doors; an open leaf permits passage', () => {
    const walk = (z: number, angle: number) =>
      move(base, { x: 2, z }, { x: 4, z: 0 }, [doorSlab(base.doors[0], angle)]);
    for (const z of [0.65, 2, 3.4]) expect(walk(z, 0).x).toBeLessThan(4);
    expect(walk(2, -Math.PI / 2).x).toBeCloseTo(6);
    expect(walk(0.65, -Math.PI / 2).x).toBeLessThan(4);
    expect(walk(3.4, -Math.PI / 2).x).toBeLessThan(4);
  });
  it('allows an unhinged opening and keeps the camera inside the plan', () => {
    const open = prepare({ ...plan, openings: [{ ...plan.openings![0], kind: 'opening' }] });
    expect(move(open, { x: 2, z: 2 }, { x: 8, z: 0 }, []).x).toBeCloseTo(8, 0);
  });
  it('blocks a swinging door from clipping the viewer', () => {
    expect(canSwing(base.doors[0], 0, Math.PI / 2, { x: 3.6, z: 1.9 }, [])).toBe(false);
    expect(canSwing(base.doors[0], 0, -Math.PI / 2, { x: 3.6, z: 1.9 }, [])).toBe(true);
  });
  it('uses a safe spawn inside a concave room away from a central table', () => {
    const concave = prepare({
      rooms: [
        {
          id: 'l',
          polygon: [
            [0, 0],
            [5, 0],
            [5, 1.5],
            [1, 1.5],
            [1, 6],
            [0, 6],
          ],
        },
      ],
    });
    const point = spawn(concave, concave.rooms[0], [])!;
    expect(inside(point, concave.rooms[0].polygon)).toBe(true);
    expect(point.x < 1 || point.z < 1.5).toBe(true);
  });
  it('checks rotated furniture against its own room, walls, thresholds and other items', () => {
    expect(placementError(plan, table, [table])).toBeNull();
    expect(placementError(plan, { ...table, x: 0.45, yaw_deg: 90 }, [])).toBeNull();
    expect(placementError(plan, { ...table, x: 0.45, yaw_deg: 45 }, [])).toBeTruthy();
    expect(placementError(plan, { ...table, x: 6 }, [])).toBeTruthy();
    expect(placementError(plan, { ...table, x: 6, room_id: 'b' }, [])).toBeNull();
    expect(placementError(plan, { ...table, x: 3.3 }, [])).toBeTruthy();
    expect(placementError(plan, { ...table, id: 't2', x: 2.6, yaw_deg: 90 }, [table])).toBeTruthy();
  });
  it('rejects a footprint across a notch even when all four corners are inside', () => {
    const notch: WalkPlan = {
      rooms: [
        {
          id: 'a',
          polygon: [
            [0, 0],
            [4, 0],
            [4, 4],
            [2.2, 4],
            [2.2, 1.8],
            [2, 1.8],
            [2, 4],
            [0, 4],
          ],
        },
      ],
    };
    expect(placementError(notch, table, [])).toBeTruthy();
  });
});
it('rejects invalid metric data, invalid yaw, low ceilings and oversized layouts', () => {
  expect(placementError(plan, { ...table, x: NaN }, [])).toBeTruthy();
  expect(placementError(plan, { ...table, yaw_deg: 360 }, [])).toBeTruthy();
  expect(placementError(plan, { ...table, height_m: 3.1 }, [])).toBeTruthy();
  expect(placementError(plan, { ...table, width_m: 0 }, [])).toBeTruthy();
  expect(
    placementError(
      plan,
      { ...table, id: 'next' },
      Array.from({ length: 200 }, (_, i) => ({ ...table, id: String(i) }))
    )
  ).toMatch(/200/);
});
it('applies the wall offset from the first end even when the segment runs south', () => {
  const layout = prepare({
    ...plan,
    walls: [{ id: 'w', a: [4, 4], b: [4, 0] }],
    openings: [{ ...plan.openings![0], offset_m: 0.5 }],
  });
  expect(layout.doors[0]).toMatchObject({ x: 4, z: 3, width: 1, depth: 0.1 });
});
it('keeps floor-to-ceiling windows and very low holes solid', () => {
  for (const op of [
    { ...plan.openings![0], kind: 'window' as const, sill_m: 0 },
    { ...plan.openings![0], kind: 'opening' as const, height_m: 1.1 },
  ]) {
    expect(
      move(prepare({ ...plan, openings: [op] }), { x: 2, z: 2 }, { x: 4, z: 0 }, []).x
    ).toBeLessThan(4);
  }
});
it('keeps the opposite swing available when furniture blocks one side', () => {
  const obstacle = { x: 3.6, z: 1.95, width: 0.25, depth: 0.25, angle: 0 };
  const origin = { x: 2, z: 2 };
  expect(canSwing(base.doors[0], 0, Math.PI / 2, origin, [obstacle, ...base.barriers])).toBe(false);
  expect(canSwing(base.doors[0], 0, -Math.PI / 2, origin, [obstacle, ...base.barriers])).toBe(true);
});
