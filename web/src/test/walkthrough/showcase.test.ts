import { describe, expect, it } from 'vitest';
import godrej from '@/content/showcase/114';
import escala from '@/content/showcase/96';
import {
  canSwing,
  distance,
  doorSlab,
  free,
  itemBox,
  move,
  offset,
  placementError,
  prepare,
  roomAt,
  spawn,
  type Box,
  type Point,
} from '@/components/features/walkthrough/layout';

describe.each([
  { id: 114, plan: godrej },
  { id: 96, plan: escala },
])('Showcase $id', ({ plan }) => {
  const layout = prepare(plan);
  const items = (plan.furniture ?? []).map(item => ({ ...item, yaw_deg: item.yaw_deg ?? 0 }));
  const furniture = items.map(itemBox);
  const closed = layout.doors.map(door => doorSlab(door, 0));

  it('keeps furniture clear of doorways and provides a safe entry in each room', () => {
    expect(layout.gaps).toHaveLength(plan.openings!.length);
    expect(items.length).toBeGreaterThan(0);
    for (const item of items) expect(placementError(plan, item, items), item.id).toBeNull();
    for (const room of layout.rooms) {
      const start = spawn(layout, room, [...furniture, ...closed]);
      expect(start && roomAt(layout, start)?.id, room.id).toBe(room.id);
    }
  });

  it('allows two-way travel through every passage after opening the doors', () => {
    const opened = [...closed];
    expect(layout.doors.length).toBeGreaterThan(0);
    for (const [i, door] of layout.doors.entries()) {
      const obstacles = [
        ...layout.barriers,
        ...furniture,
        ...opened.filter((_, index) => index !== i),
      ];
      const angle = [-Math.PI / 2, Math.PI / 2].find(end =>
        canSwing(door, 0, end, undefined, obstacles)
      );
      expect(angle, door.opening.id).toBeDefined();
      opened[i] = doorSlab(door, angle!);
    }

    function reaches(start: Point, end: Point, solids: Box[]) {
      const delta = { x: end.x - start.x, z: end.z - start.z };
      return (
        free(layout, start, solids) && distance(move(layout, start, delta, solids), end) < 0.001
      );
    }

    const solids = [...furniture, ...opened];
    for (const gap of layout.gaps.filter(gap => gap.passable)) {
      for (const side of [-1, 1]) {
        const from = offset(gap, gap.angle, 0, side * 0.4);
        const to = offset(gap, gap.angle, 0, -side * 0.4);
        if (gap.opening.kind === 'door') {
          expect(reaches(from, to, [...furniture, ...closed]), gap.opening.id).toBe(false);
        }
        expect(reaches(from, to, solids), gap.opening.id).toBe(true);
      }
    }

    // Follow actual WASD strides from the initial room without using teleport controls.
    const first = spawn(layout, layout.rooms[0], [...furniture, ...closed])!;
    const pending: Point[] = [first];
    const visited = new Set<string>();
    const remaining = new Set(layout.rooms.map(room => room.id));
    for (const p of pending) {
      const room = roomAt(layout, p);
      if (room) remaining.delete(room.id);
      if (!remaining.size) break;
      for (const [dx, dz] of [
        [0.2, 0],
        [-0.2, 0],
        [0, 0.2],
        [0, -0.2],
      ]) {
        const next = { x: p.x + dx, z: p.z + dz };
        const key = next.x.toFixed(2) + ',' + next.z.toFixed(2);
        if (visited.has(key) || !reaches(p, next, solids)) continue;
        visited.add(key);
        pending.push(next);
      }
    }
    expect([...remaining]).toEqual([]);
  });
});
