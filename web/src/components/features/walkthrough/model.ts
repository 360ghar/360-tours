import { buildCurtains, exteriorSide } from './curtain';
import { staging } from './staging';
import { contactPass } from './contact';
import * as THREE from 'three';
import { type Furniture, type Layout, radians } from './layout';
import { buildArchitecture } from './architecture';
import { buildFurniture } from './furniture';
import { createFinishes } from './finishes';
import { illuminate } from './illumination';

function contactMap() {
  const floor = document.createElement('canvas');
  floor.width = floor.height = 128;
  const ctx = floor.getContext('2d')!;
  const pixels = ctx.createImageData(128, 128);
  for (let i = 0; i < 128 * 128; i++) {
    const x = Math.max(0, Math.abs((i % 128) - 63.5) - 27);
    const y = Math.max(0, Math.abs(Math.floor(i / 128) - 63.5) - 27);
    const d = x * x + y * y;
    pixels.data.set([24, 13, 6, Math.round(146 * Math.exp(-d / 308))], i * 4);
  }
  ctx.putImageData(pixels, 0, 0);
  const map = new THREE.CanvasTexture(floor);
  map.colorSpace = THREE.SRGBColorSpace;
  return map;
}

export function makeModel(
  scene: THREE.Scene,
  layout: Layout,
  renderer: THREE.WebGLRenderer,
  invalidate: () => void
) {
  const finishes = createFinishes(invalidate);
  const lighting = illuminate(scene, layout, renderer);
  const geometries = new Set<THREE.BufferGeometry>();
  const catalog = new Map<string, THREE.Group>();
  const painted = new Set<THREE.Material>();
  const glass = new THREE.MeshBasicMaterial({
    color: new THREE.Color(1.4, 1.4, 1.5),
    map: layout.gaps.some(g => exteriorSide(layout, g)) ? finishes.glazing() : null,
  });
  const partition = new THREE.MeshStandardMaterial({
    color: 0xc5dadc,
    roughness: 0.42,
    transparent: true,
    opacity: 0.32,
    depthWrite: false,
  });
  function paint(key: string) {
    if (key === 'partition') return partition;
    if (key === 'glass') return glass;
    const m = finishes.paint(key);
    if (!painted.has(m)) {
      lighting.finish(m);
      painted.add(m);
    }
    return m;
  }
  const decor = staging(layout, paint, lighting.finish);
  const overhead = new THREE.Group();
  scene.add(overhead);
  overhead.add(decor.accents);
  scene.background = new THREE.Color(0xd5e5f0);
  for (const room of layout.rooms) {
    const geo = new THREE.ShapeGeometry(
      new THREE.Shape(room.polygon.map(([x, z]) => new THREE.Vector2(x, z)))
    );
    const pos = geo.getAttribute('position');
    const uv = geo.getAttribute('uv');
    for (let i = 0; i < uv.count; i++) uv.setXY(i, pos.getX(i) / 2.4, pos.getY(i) / 2.4);
    const floor = new THREE.Mesh(
      geo,
      paint(/bath|kitchen|balcony/.test(room.room_type ?? '') ? 'stone' : 'boards')
    );
    floor.rotation.x = -Math.PI / 2;
    scene.add(floor);
    const ceiling = new THREE.Mesh(geo, paint('#fffaf3'));
    ceiling.rotation.x = -Math.PI / 2;
    ceiling.material.side = THREE.DoubleSide;
    ceiling.position.y = layout.ceiling;
    overhead.add(ceiling);
  }
  // Two instanced rings per set of ceiling spots, even on a floor with many rooms.
  const glow = new THREE.MeshBasicMaterial({ color: new THREE.Color(10, 8, 5) });
  for (const [radius, material] of [
    [0.064, paint('bronze')],
    [0.052, glow],
  ] as const) {
    const spots = new THREE.InstancedMesh(
      new THREE.CylinderGeometry(radius, radius, 0.012, 24),
      material,
      lighting.lamps.length
    );
    lighting.lamps.forEach(({ x, z }, i) =>
      spots.setMatrixAt(
        i,
        new THREE.Matrix4().makeTranslation(
          x,
          layout.ceiling - (material === glow ? 0.011 : 0.007),
          -z
        )
      )
    );
    overhead.add(spots);
  }
  const doors = buildArchitecture(scene, layout, overhead, paint);
  const curtains = buildCurtains(overhead, layout, paint);
  const wall = layout.panels.length ? paint('wall') : null;
  const hinges = new Set<THREE.Object3D>(doors);
  scene.traverse(o => {
    if (o instanceof THREE.Mesh) {
      geometries.add(o.geometry);
      o.receiveShadow = true;
      o.castShadow = lighting.daylight
        ? o.material !== glass && o.material !== glow && !o.material.transparent
        : !!o.parent && hinges.has(o.parent);
      if (o.material === wall) o.renderOrder = -2;
    }
  });
  const map = contactMap();
  const shade = new THREE.MeshBasicMaterial({ map, transparent: true, depthWrite: false });
  const plane = new THREE.PlaneGeometry();
  geometries.add(plane);
  function furnish(f: Furniture) {
    const node = new THREE.Group();
    node.rotation.y = -f.yaw_deg * radians;
    node.position.set(f.x, 0, -f.z);
    node.scale.set(f.width_m, f.height_m, f.depth_m);
    const shadow = new THREE.Mesh(plane, shade);
    shadow.scale.set(1.8, 1.8, 1);
    shadow.position.y = 0.01 / f.height_m;
    shadow.rotation.x = -Math.PI / 2;
    shadow.raycast = () => {};
    node.add(shadow);
    buildFurniture(node, f, paint, catalog, layout.ceiling);
    decor.decorate(f);
    scene.add(node);
    return node;
  }
  const contact = lighting.hdr ? contactPass(renderer, scene) : undefined;
  return {
    doors,
    overhead,
    furnish,
    resetStaging(items: Furniture[]) {
      decor.reset();
      curtains?.update(items);
    },
    render(camera: THREE.PerspectiveCamera | THREE.OrthographicCamera, scale = 1) {
      if (contact && camera instanceof THREE.PerspectiveCamera) contact.render(camera, scale);
      else renderer.render(scene, camera);
    },
    dispose() {
      for (const group of catalog.values())
        group.traverse(o => {
          if (o instanceof THREE.Mesh) geometries.add(o.geometry);
        });
      overhead.traverse(o => {
        if (o instanceof THREE.InstancedMesh) o.dispose();
      });
      geometries.forEach(g => g.dispose());
      shade.dispose();
      decor.dispose();
      contact?.dispose();
      map.dispose();
      glow.dispose();
      glass.dispose();
      curtains?.dispose();
      partition.dispose();
      finishes.dispose();
      lighting.dispose();
      scene.clear();
    },
  };
}
