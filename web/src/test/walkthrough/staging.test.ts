import * as THREE from 'three';
import { expect, it } from 'vitest';
import {
  inside,
  prepare,
  type Furniture,
  type Room,
  type WalkPlan,
} from '@/components/features/walkthrough/layout';
import { lightPlan } from '@/components/features/walkthrough/illumination';
import { printPlacement, staging } from '@/components/features/walkthrough/staging';

const room: Room = {
  id: 'a',
  polygon: [
    [0, 0],
    [6, 0],
    [6, 6],
    [0, 6],
  ],
};
const sofa: Furniture = {
  kind: 'sofa',
  id: 'one',
  room_id: 'a',
  width_m: 2,
  height_m: 0.84,
  depth_m: 0.84,
  yaw_deg: 0,
  x: 3,
  z: 1,
};

function stage(plan: WalkPlan = {}) {
  const material = new THREE.MeshBasicMaterial();
  const result = staging(
    prepare({ rooms: [room], ...plan }),
    () => material,
    () => {}
  );
  result.decorate(sofa);
  return result;
}

it('omits a rug when a short partition or concave notch cuts through its interior', () => {
  // Both leave all four corners of the rug within the room.
  const partition = stage({ walls: [{ a: [3, 1.7], b: [3, 2.1], thickness_m: 0.1 }] });
  const notch = stage({
    rooms: [
      {
        ...room,
        polygon: [
          [0, 0],
          [6, 0],
          [6, 6],
          [3.16, 6],
          [3.16, 1.7],
          [2.84, 1.7],
          [2.84, 6],
          [0, 6],
        ],
      },
    ],
  });
  for (const s of [partition, notch]) {
    expect(s.accents.children.flatMap(group => group.children)).toHaveLength(0);
    s.dispose();
  }
});

it('avoids overlapping rugs and resets their occupied area between edits', () => {
  const s = stage();
  const facing = { ...sofa, id: 'two', z: 3.35, yaw_deg: 180 };
  const count = () => s.accents.children.flatMap(group => group.children).length;
  const one = count();
  expect(one).toBeGreaterThan(0);
  s.decorate(facing);
  expect(count()).toBe(one);
  s.reset();
  expect(count()).toBe(0);
  s.decorate(facing);
  expect(count()).toBe(one);
  s.dispose();
});

it('only hangs a print on uninterrupted plaster behind the sofa', () => {
  const wall: NonNullable<WalkPlan['walls']>[number] = {
    id: 'wall',
    a: [0, 0.4],
    b: [6, 0.4],
    thickness_m: 0.1,
  };
  const plain = { rooms: [room], walls: [wall] };
  expect(printPlacement(prepare(plain), sofa)).toBeDefined();
  expect(printPlacement(prepare(plain), { ...sofa, yaw_deg: 90 })).toBeUndefined();
  const layout = prepare({
    ...plain,
    openings: [{ id: 'window', wall_id: 'wall', kind: 'window', offset_m: 2.4, width_m: 1.2 }],
  });
  expect(printPlacement(layout, sofa)).toBeUndefined();
});

it('keeps a ceiling light inside an L-shaped hall even when its centre falls outside', () => {
  const hall: Room = {
    id: 'a',
    polygon: [
      [0, 0],
      [3.5, 0],
      [3.5, 0.95],
      [0.95, 0.95],
      [0.95, 3.54],
      [0, 3.54],
    ],
  };
  const { lamps } = lightPlan(prepare({ rooms: [hall] }));
  expect(lamps.length).toBeGreaterThan(0);
  expect(lamps.every(p => inside(p, hall.polygon))).toBe(true);
});
