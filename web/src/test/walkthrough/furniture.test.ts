import * as THREE from 'three';
import { expect, it } from 'vitest';
import { buildFurniture } from '@/components/features/walkthrough/furniture';
import { sizes, type Furniture } from '@/components/features/walkthrough/layout';

it('keeps every style inside its collision footprint and the available headroom', () => {
  const cache = new Map<string, THREE.Group>();
  const material = new THREE.MeshStandardMaterial({ vertexColors: true });
  const variants: readonly (readonly [Furniture['kind'], number, number, number])[] = [
    ...Object.entries(sizes).map(([kind, size]) => [kind as Furniture['kind'], ...size] as const),
    ['bed', 1.7, 2.08, 0.94],
    ['table', 1.18, 0.42, 0.48],
    ['cabinet', 0.96, 0.41, 1.05],
  ];
  for (const [kind, width_m, depth_m, height_m] of variants) {
    const item = {
      id: 'one',
      room_id: 'one',
      kind,
      x: 0,
      z: 0,
      yaw_deg: 0,
      width_m,
      height_m,
      depth_m,
    };
    for (const ceiling of [height_m, 3]) {
      const node = new THREE.Group();
      node.scale.set(width_m, height_m, depth_m);
      buildFurniture(node, item, () => material, cache, ceiling);
      const box = new THREE.Box3().setFromObject(node, true);
      expect(box.min.y).toBeCloseTo(0, 5);
      expect(box.max.y).toBeLessThanOrEqual(ceiling + 1e-5);
      expect(Math.max(-box.min.x, box.max.x)).toBeLessThanOrEqual(width_m / 2 + 1e-5);
      expect(Math.max(-box.min.z, box.max.z)).toBeLessThanOrEqual(depth_m / 2 + 1e-5);
      expect(node.children.length).toBeLessThanOrEqual(6);

      const moved = new THREE.Group();
      buildFurniture(moved, { ...item, x: 3, yaw_deg: 195 }, () => material, cache, ceiling);
      for (const [index, mesh] of node.children.entries()) {
        expect(mesh).not.toBe(moved.children[index]);
        expect((mesh as THREE.Mesh).geometry).toBe((moved.children[index] as THREE.Mesh).geometry);
      }
    }
  }
});

it('keeps the knitted hem close to the duvet without penetrating it', () => {
  const bed = new THREE.Group();
  bed.scale.set(1.58, 0.94, 2);
  const item: Furniture = {
    id: 'bed',
    room_id: 'bedroom',
    kind: 'bed',
    x: 0,
    z: 0,
    yaw_deg: 0,
    width_m: bed.scale.x,
    height_m: bed.scale.y,
    depth_m: bed.scale.z,
  };
  buildFurniture(bed, item, name => new THREE.MeshStandardMaterial({ name }));
  bed.updateMatrixWorld();
  const mesh = (key: string) =>
    (bed.children as THREE.Mesh<THREE.BufferGeometry, THREE.MeshStandardMaterial>[]).find(m =>
      m.material.name.startsWith('f:' + key + ':')
    )!;
  const knit = mesh('knit'),
    linen = mesh('linen');
  const { position, uv } = knit.geometry.attributes;
  const point = new THREE.Vector3();
  const ray = new THREE.Raycaster(undefined, new THREE.Vector3(0, -1, 0));
  const gaps: number[] = [];
  for (let i = 0; i < position.count; i++) {
    point.fromBufferAttribute(position, i).applyMatrix4(knit.matrixWorld);
    // Sample the two cross-bed hems above the flat section, away from the cushions.
    if (point.z > -0.08 || Math.abs(point.x) > 0.58) continue;
    if (uv.getY(i) > 1e-6 && Math.abs(uv.getY(i) - 0.52) > 1e-6) continue;
    // The rolled seam is also linen with a 3 mm radius. Start just below it.
    ray.ray.origin.set(point.x, point.y - 0.0035, point.z);
    const hit = ray.intersectObject(linen)[0];
    gaps.push(point.y - hit.point.y);
  }
  expect(gaps.length).toBeGreaterThan(40);
  expect(Math.min(...gaps)).toBeGreaterThan(0.003);
  expect(Math.max(...gaps)).toBeLessThan(0.011);
});
