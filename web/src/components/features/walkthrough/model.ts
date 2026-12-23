import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import {
  bounds,
  hinge,
  spawn,
  radians,
  type Furniture,
  type Layout,
  type Gap,
  type Box,
} from './layout';

// Generated locally in sRGB. Each canvas is shared by every matching surface of this floor.
function surface(kind: 'oak' | 'boards' | 'wall' | 'glass' | 'shadow' | 'stone') {
  const canvas = document.createElement('canvas');
  const size = 512;
  canvas.width = canvas.height = size;
  const ctx = canvas.getContext('2d')!;
  let seed = 641;
  const rnd = () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 4294967296;
  const rect = (color: string, x: number, y: number, w: number, h: number) => {
    ctx.fillStyle = color;
    ctx.fillRect(x, y, w, h);
  };
  if (kind === 'oak' || kind === 'boards') {
    const rows = kind === 'oak' ? 1 : 12;
    const tones = ['#af805d', '#aa7955', '#b7855d', '#b3825f', '#b78965'];
    for (let i = 0; i < rows; i++) {
      const y = (i * size) / rows;
      const step = size / rows;
      rect(tones[Math.floor(rnd() * tones.length)], 0, y, size, step + 1);
      for (let j = 0; j < 2300 / rows; j++) {
        const light = rnd() > 0.47;
        rect(
          light ? '#ffecc929' : '#4c301823',
          rnd() * size,
          y + rnd() * step,
          rnd() * 145,
          0.3 + rnd() * 0.7
        );
      }
      if (rows > 1) {
        rect('#43281488', 0, y, size, 1.3);
        rect('#eed0a444', 0, y + 1.4, size, 0.9);
        rect('#41281795', rnd() * size, y, 1.1, step);
      }
    }
  } else if (kind === 'shadow') {
    ctx.setTransform(size, 0, 0, size, 0, 0);
    const g = ctx.createRadialGradient(0.5, 0.5, 0, 0.5, 0.5, 0.5);
    g.addColorStop(0, '#241910b5');
    g.addColorStop(0.55, '#25190673');
    g.addColorStop(1, '#26160900');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, 1, 1);
  } else if (kind === 'glass') {
    const g = ctx.createLinearGradient(0, 0, 0, size);
    g.addColorStop(0, '#94c8e5');
    g.addColorStop(0.62, '#fff6d7');
    g.addColorStop(1, '#c3d6c6');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, size, size);
    for (let i = 0; i < 25; i++) {
      const x = rnd() * size,
        y = 260 + rnd() * 165,
        w = 36 + rnd() * 68;
      rect(i % 2 ? '#b5c6c7' : '#ccdadc', x, y, w, size - y);
      for (let a = x + 6; a < x + w - 5; a += 15)
        for (let b = y + 8; b < size; b += 19) rect('#7593a345', a, b, 6, 12);
    }
    for (let i = 0; i < 135; i++) {
      ctx.fillStyle = ['#687f68', '#7e956b', '#96aa76', '#b6c691'][i % 4];
      ctx.beginPath();
      ctx.arc(rnd() * size, size - rnd() * 76, 8 + rnd() * 39, 0, Math.PI * 2);
      ctx.fill();
    }
  } else {
    const g = ctx.createLinearGradient(0, 0, 0, size);
    g.addColorStop(0, '#bbb6a9');
    g.addColorStop(0.1, '#eee9dd');
    g.addColorStop(0.52, '#f8f3eb');
    g.addColorStop(0.93, '#e4dcd0');
    g.addColorStop(1, '#b1a899');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, size, size);
    if (kind === 'stone') {
      rect('#c7c0b6', 0, 0, size, size);
      for (let i = 0; i < size; i += 128) {
        rect('#ada497', i, 0, 1.3, size);
        rect('#ada497', 0, i, size, 1.3);
      }
    }
    for (let i = 0; i < 16000; i++) rect('#57483412', rnd() * size, rnd() * size, 1, 1);
  }
  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  map.wrapS = map.wrapT = THREE.RepeatWrapping;
  map.anisotropy = 1;
  return map;
}

export function makeModel(scene: THREE.Scene, layout: Layout) {
  const materials = new Map<string, THREE.Material>();
  const geometries = new Set<THREE.BufferGeometry>();
  const textures = new Set<THREE.Texture>();
  function shape<T extends THREE.BufferGeometry>(g: T) {
    geometries.add(g);
    return g;
  }
  const cube = shape(new THREE.BoxGeometry());
  const cushion = shape(new RoundedBoxGeometry(1, 1, 1, 2, 0.12));
  const plane = shape(new THREE.PlaneGeometry());
  const circle = shape(new THREE.CylinderGeometry(0.5, 0.5, 1, 24));
  for (const kind of ['oak', 'boards', 'stone', 'wall', 'glass', 'shadow'] as const) {
    const map = surface(kind);
    textures.add(map);
    materials.set(
      kind,
      kind === 'shadow' || kind === 'glass'
        ? new THREE.MeshBasicMaterial({
            map,
            transparent: kind === 'shadow',
            depthWrite: kind !== 'shadow',
          })
        : new THREE.MeshLambertMaterial({ map })
    );
  }
  function paint(color: string) {
    if (!materials.has(color)) materials.set(color, new THREE.MeshLambertMaterial({ color }));
    return materials.get(color)!;
  }
  function part(
    parent: THREE.Object3D,
    material: string,
    w: number,
    h: number,
    d: number,
    x: number,
    y: number,
    z: number,
    geo: THREE.BufferGeometry = cube
  ) {
    const mesh = new THREE.Mesh(geo, paint(material));
    mesh.scale.set(w, h, d);
    mesh.position.set(x, y, z);
    parent.add(mesh);
    return mesh;
  }
  function group(parent: THREE.Object3D, x: number, z: number, angle = 0) {
    const node = new THREE.Group();
    node.position.set(x, 0, -z);
    node.rotation.y = angle;
    parent.add(node);
    return node;
  }
  const shell = new THREE.Group(),
    overhead = new THREE.Group();
  scene.add(shell, overhead);
  const trim = '#e6ddcf',
    edge = '#6f513a',
    metal = '#383e40',
    brass = '#d9af6a',
    paper = '#fff7ec';
  scene.add(new THREE.HemisphereLight(0xfff9ed, 0xffe9d3, 1.93));
  const sun = new THREE.DirectionalLight(0xfff4df, 1.37);
  sun.position.set(4, 7, 3);
  scene.add(sun);
  const fill = new THREE.DirectionalLight(0xd9eeff, 0.87);
  fill.position.set(-3, 4, -5);
  scene.add(fill);
  scene.background = new THREE.Color(0xd5e5f0);
  for (const room of layout.rooms) {
    const geo = shape(
      new THREE.ShapeGeometry(
        new THREE.Shape(room.polygon.map(([x, z]) => new THREE.Vector2(x, z)))
      )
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
    const ceiling = new THREE.Mesh(geo, paint('#f4eadc'));
    ceiling.rotation.x = -Math.PI / 2;
    ceiling.scale.z = -1;
    ceiling.material.side = THREE.DoubleSide;
    ceiling.position.y = layout.ceiling;
    overhead.add(ceiling);
    const center = spawn(layout, room, []) ?? bounds(room);
    const lamp = group(overhead, center.x, center.z);
    part(lamp, brass, 0.36, 0.055, 0.36, 0, layout.ceiling - 0.03, 0, circle);
    if (!materials.has('glow'))
      materials.set('glow', new THREE.MeshBasicMaterial({ color: 0xfff8e0 }));
    part(lamp, 'glow', 0.31, 0.04, 0.31, 0, layout.ceiling - 0.06, 0, circle);
  }
  function section(s: Box) {
    return group(shell, s.x, s.z, s.angle);
  }
  for (const wall of layout.panels) {
    // Hide lintels in the plan editor so doorways remain visible from above.
    const parent = wall.base > 0 ? group(overhead, wall.x, wall.z, wall.angle) : section(wall);
    const height = wall.top - wall.base;
    // Keep the plaster shading continuous across lintels and windowsills.
    let plaster = cube;
    if (wall.base > 0 || wall.top < layout.ceiling) {
      plaster = shape(cube.clone());
      const uv = plaster.getAttribute('uv');
      for (let i = 0; i < uv.count; i++)
        uv.setY(i, (wall.base + height * uv.getY(i)) / layout.ceiling);
    }
    part(parent, 'wall', wall.width, height, wall.depth, 0, wall.base + height / 2, 0, plaster);
    if (wall.base === 0) {
      part(parent, trim, wall.width, 0.113, wall.depth + 0.035, 0, 0.057, 0);
      part(parent, edge, wall.width, 0.018, wall.depth + 0.038, 0, 0.01, 0);
    }
    if (wall.top === layout.ceiling) {
      const cornice = group(overhead, wall.x, wall.z, wall.angle);
      part(cornice, trim, wall.width, 0.086, wall.depth + 0.072, 0, wall.top - 0.043, 0);
    }
  }
  function frame(g: Gap) {
    const node = section(g),
      d = g.depth + 0.073,
      w = g.width,
      h = g.top - g.sill,
      y = g.sill + h / 2;
    const lintel = group(overhead, g.x, g.z, g.angle);
    for (const dir of [-1, 1]) part(node, edge, 0.075, h + 0.02, d, (dir * w) / 2, y, 0);
    part(lintel, edge, w + 0.075, 0.08, d, 0, g.top + 0.021, 0);
    if (g.opening.kind === 'window') {
      part(node, 'glass', w, h, 0.008, 0, y, 0);
      part(node, trim, w + 0.16, 0.07, d + 0.1, 0, g.sill, 0);
      part(node, metal, 0.035, h, 0.075, 0, y, 0);
      part(node, metal, w, 0.032, 0.075, 0, y + 0.24 * h, 0);
      for (const dir of [-1, 1]) part(node, metal, 0.035, h, 0.075, dir * (w / 2 - 0.05), y, 0);
    } else {
      part(node, 'oak', w, 0.014, d, 0, 0, 0);
    }
  }
  layout.gaps.forEach(frame);
  function leaf(g: Gap) {
    const pivot = hinge(g),
      root = group(scene, pivot.x, pivot.z, g.angle);
    const w = g.width - 0.05,
      h = g.top - g.sill - 0.04;
    root.position.y = g.sill + 0.018;
    part(root, 'oak', w, h, 0.045, w / 2, h / 2, 0);
    for (const sign of [-1, 1]) {
      for (const [low, high] of [
        [0.1, 0.38],
        [0.48, 0.91],
      ]) {
        for (const x of [0.12, 0.88])
          part(
            root,
            edge,
            0.019,
            h * (high - low),
            0.013,
            w * x,
            (h * (low + high)) / 2,
            sign * 0.024
          );
        for (const y of [low, high])
          part(root, edge, 0.77 * w, 0.02, 0.013, w / 2, h * y, sign * 0.024);
      }
      part(root, metal, 0.052, 0.18, 0.012, w - 0.105, 0.96, sign * 0.031);
      part(root, brass, 0.033, 0.034, 0.075, w - 0.105, 1, sign * 0.062);
      part(root, brass, 0.16, 0.032, 0.032, w - 0.167, 1, sign * 0.097);
      for (const y of [0.21, h - 0.24])
        part(root, brass, 0.023, 0.11, 0.022, 0.008, y, sign * 0.028);
    }
    return root;
  }
  const doors = layout.doors.map(leaf);

  // Furniture parts are built in a unit box. The root supplies the exact metric footprint.
  function furnish(f: Furniture) {
    const node = group(scene, f.x, f.z, -f.yaw_deg * radians);
    node.scale.set(f.width_m, f.height_m, f.depth_m);
    const shadow = part(node, 'shadow', 1.65, 1.52, 1, 0, 0.003, 0, plane);
    shadow.rotation.x = -Math.PI / 2;
    shadow.raycast = () => {};
    const wood = 'oak',
      fabric = '#436765',
      linen = '#f1dbc0';
    const add = (
      color: string,
      w: number,
      h: number,
      d: number,
      x: number,
      y: number,
      z: number,
      soft = false
    ) => part(node, color, w, h, d, x, y, z, soft ? cushion : cube);
    const legs = (h: number) => {
      for (const x of [-1, 1])
        for (const z of [-1, 1]) add(edge, 0.065, h, 0.07, 0.41 * x, h / 2, 0.4 * z);
    };
    switch (f.kind) {
      case 'bed':
        legs(0.26);
        add(wood, 1, 0.24, 1, 0, 0.28, 0);
        add(fabric, 1, 0.9, 0.06, 0, 0.55, 0.47, true);
        add(paper, 0.98, 0.25, 0.91, 0, 0.5, -0.035, true);
        add('#b6b29a', 1, 0.12, 0.59, 0, 0.65, -0.19, true);
        add(fabric, 1, 0.04, 0.17, 0, 0.716, -0.31, true);
        for (const x of [-0.236, 0.236]) add(paper, 0.44, 0.125, 0.22, x, 0.7, 0.28, true);
        break;
      case 'sofa':
      case 'chair': {
        const sofa = f.kind === 'sofa',
          n = sofa ? 3 : 1;
        legs(sofa ? 0.2 : 0.48);
        add(sofa ? fabric : wood, 1, 0.15, 1, 0, sofa ? 0.24 : 0.5, 0);
        if (sofa) for (const x of [-0.45, 0.45]) add(fabric, 0.1, 0.48, 0.94, x, 0.435, 0, true);
        for (let i = 0; i < n; i++) {
          const x = ((i - (n - 1) / 2) * 0.79) / n;
          add(sofa ? '#507874' : linen, 0.78 / n, 0.16, 0.78, x, sofa ? 0.39 : 0.61, -0.1, true);
          add(sofa ? fabric : wood, 0.79 / n, 0.54, 0.19, x, 0.73, 0.4, true);
        }
        if (sofa)
          for (const x of [-0.31, 0.31])
            add(x > 0 ? linen : '#c98b55', 0.15, 0.37, 0.19, x, 0.655, 0.185, true);
        break;
      }
      case 'table':
        legs(0.94);
        add(wood, 1, 0.09, 1, 0, 0.955, 0);
        add(edge, 0.91, 0.09, 0.86, 0, 0.87, 0);
        break;
      case 'counter':
      case 'cabinet': {
        const counter = f.kind === 'counter';
        add(edge, 0.94, 0.1, 0.9, 0, 0.05, 0);
        add(wood, 0.98, 0.84, 0.96, 0, 0.52, 0.018);
        add(counter ? paper : edge, 1, 0.06, 1, 0, 0.97, 0);
        const n = counter ? 4 : 2;
        for (let i = 0; i < n; i++) {
          const x = ((i - (n - 1) / 2) * 0.98) / n;
          add(counter ? fabric : 'oak', 0.965 / n, 0.808, 0.045, x, 0.522, -0.474);
          add(brass, 0.09, 0.015, 0.026, x, 0.81, -0.5);
        }
        break;
      }
    }
    return node;
  }
  return {
    doors,
    overhead,
    furnish,
    dispose() {
      geometries.forEach(g => g.dispose());
      materials.forEach(m => m.dispose());
      textures.forEach(t => t.dispose());
      scene.clear();
    },
  };
}
