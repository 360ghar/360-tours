import { expect, it } from 'vitest';
import * as THREE from 'three';
import { buildArchitecture } from '@/components/features/walkthrough/architecture';
import { buildCurtains, exteriorSide } from '@/components/features/walkthrough/curtain';
import { prepare, type Room, type WalkPlan } from '@/components/features/walkthrough/layout';

function room(x: number): Room {
  return {
    id: String(x),
    polygon: [
      [x, 0],
      [x + 4, 0],
      [x + 4, 4],
      [x, 4],
    ],
  };
}
const plan: WalkPlan = {
  rooms: [room(0), room(4)],
  walls: [{ id: 'partition', a: [4, 0], b: [4, 4], thickness_m: 0.12 }],
  openings: [
    { id: 'door', wall_id: 'partition', kind: 'door', offset_m: 1, width_m: 1 },
    { id: 'pane', wall_id: 'partition', kind: 'window', offset_m: 2.4, width_m: 1.2 },
  ],
};
const paint = (name: string) => new THREE.MeshStandardMaterial({ name });

it('picks the leaf and brass lever from either room, with a clear path after either swing', () => {
  const layout = prepare(plan);
  const scene = new THREE.Scene(),
    overhead = new THREE.Group();
  scene.add(overhead);
  const [pivot] = buildArchitecture(scene, layout, overhead, paint);
  function hit(side: number, y: number, z: number) {
    scene.updateMatrixWorld();
    const ray = new THREE.Raycaster(
      new THREE.Vector3(4 + side * 0.55, y, -z),
      new THREE.Vector3(-side, 0, 0)
    );
    return ray.intersectObjects(scene.children, true)[0]?.object;
  }
  for (const side of [-1, 1]) {
    expect(hit(side, 1.55, 1.5)?.parent).toBe(pivot);
    const lever = hit(side, 1.014, 1.83);
    expect(lever?.parent).toBe(pivot);
    expect(lever).toMatchObject({ material: { name: 'brass' } });
    expect(hit(side, 1.5, 2.72)).toMatchObject({ material: { name: 'partition' } });
    pivot.rotation.y = layout.doors[0].angle + (side * Math.PI) / 2;
    expect(hit(side, 1.55, 1.5)).toBeUndefined();
    pivot.rotation.y = layout.doors[0].angle;
  }
  scene.updateMatrixWorld();
  const down = new THREE.Raycaster(new THREE.Vector3(4, 4, -1.5), new THREE.Vector3(0, -1, 0));
  expect(down.intersectObject(overhead, true)[0].point.y).toBeCloseTo(layout.ceiling);
  scene.remove(overhead);
  expect(down.intersectObject(scene, true)[0].point.y).toBeLessThan(layout.doors[0].top);
});

it('keeps sheers inside exterior windows and excludes internal, clipped or unglazed openings', () => {
  const inside = prepare(plan),
    overhead = new THREE.Group();
  expect(exteriorSide(inside, inside.gaps[1])).toBeUndefined();
  expect(buildCurtains(overhead, inside, paint)).toBeUndefined();
  expect(overhead.children).toHaveLength(0);
  for (const side of [-1, 1]) {
    const outer = prepare({ ...plan, rooms: [room(side === 1 ? 0 : 4)] });
    const [door, pane] = outer.gaps;
    expect(exteriorSide(outer, door)).toBeUndefined();
    expect(exteriorSide(outer, { ...pane, sill: pane.top })).toBeUndefined();
    expect(exteriorSide(outer, pane)).toBe(side);
    const curtains = buildCurtains(overhead, outer, paint);
    const bounds = new THREE.Box3().setFromObject(overhead);
    for (const x of [bounds.min.x, bounds.max.x]) {
      expect((4 - x) * side).toBeGreaterThan(0.12);
      expect((4 - x) * side).toBeLessThan(0.25);
    }
    expect(bounds.min.y).toBeGreaterThan(0);
    expect(bounds.max.y).toBeLessThanOrEqual(outer.ceiling);
    curtains?.dispose();
    overhead.clear();
  }
});

it('only removes the obstructed window treatment and restores it without rebuilding the meshes', () => {
  const layout = prepare({
    ...plan,
    rooms: [room(0)],
    openings: [
      { id: 'a', wall_id: 'partition', kind: 'window', offset_m: 0.1, width_m: 1.6 },
      { id: 'b', wall_id: 'partition', kind: 'window', offset_m: 2.1, width_m: 1.6 },
    ],
  });
  const overhead = new THREE.Group();
  const curtains = buildCurtains(overhead, layout, paint)!;
  const meshes = overhead.children.filter(o => o instanceof THREE.Mesh);
  expect(meshes).toHaveLength(2);
  const cabinet = {
    id: 'cab',
    kind: 'cabinet' as const,
    x: 3.64,
    z: 0.45,
    width_m: 0.78,
    depth_m: 0.56,
    height_m: 1.94,
    yaw_deg: 90,
    room_id: '0',
  };
  curtains.update([cabinet]);
  for (const mesh of meshes)
    expect(mesh.geometry.drawRange.count).toBe(mesh.geometry.index!.count / 2);
  curtains.update([cabinet, { ...cabinet, id: 'second', z: 2.45 }]);
  for (const mesh of meshes) expect(mesh.visible).toBe(false);
  curtains.update([]);
  for (const mesh of meshes) {
    expect(mesh.parent).toBe(overhead);
    expect(mesh.visible).toBe(true);
    expect(mesh.geometry.drawRange.count).toBe(mesh.geometry.index!.count);
  }
  curtains.dispose();
});
