import * as T from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import plan from '@/content/showcase/114';

export function apartment(scene: T.Scene, renderer: T.WebGLRenderer) {
  const base = new T.Group(),
    wood = 0xb87b52,
    wall = 0xfffdf8,
    greens = 0x347457;
  const materials = new Map<number, T.MeshStandardMaterial>(),
    shapes = new Map<string, T.BufferGeometry>();
  const mat = (color: number) => {
    if (!materials.has(color))
      materials.set(color, new T.MeshStandardMaterial({ color, roughness: 0.84 }));
    return materials.get(color)!;
  };
  // Cache the geometry shared by boards, windows and furniture.
  function box(
    parent: T.Group,
    x: number,
    y: number,
    z: number,
    w: number,
    h: number,
    d: number,
    col: number,
    r = 0
  ) {
    const key = [w, h, d, r].join(':');
    if (!shapes.has(key))
      shapes.set(key, r ? new RoundedBoxGeometry(w, h, d, 2, r) : new T.BoxGeometry(w, h, d));
    const m = new T.Mesh(shapes.get(key), mat(col));
    m.position.set(x, y, z);
    m.castShadow = true;
    m.receiveShadow = true;
    parent.add(m);
    return m;
  }
  function orb(
    parent: T.Group,
    x: number,
    y: number,
    z: number,
    w: number,
    h: number,
    d: number,
    col: number
  ) {
    if (!shapes.has('sphere')) shapes.set('sphere', new T.SphereGeometry(1, 14, 10));
    const m = new T.Mesh(shapes.get('sphere'), mat(col));
    m.position.set(x, y, z);
    m.scale.set(w, h, d);
    m.castShadow = true;
    m.receiveShadow = true;
    parent.add(m);
    return m;
  }
  // Match the walkthrough's convention: plan (x, y) maps to scene (x, -z).
  const line = (points: [number, number][]) =>
    new T.Shape(points.map(([x, z]) => new T.Vector2(x, z)));
  for (const room of plan.rooms ?? []) {
    const geo = new T.ExtrudeGeometry(line(room.polygon), { depth: 0.34, bevelEnabled: false });
    geo.rotateX(-Math.PI / 2);
    const slab = new T.Mesh(geo, [
      mat(/bath|suite|kitchen|utility/.test(room.id) ? 0xd5d4c6 : 0xefdcc1),
      mat(0xb2a99b),
    ]);
    slab.position.y = -0.34;
    slab.receiveShadow = true;
    slab.castShadow = true;
    base.add(slab);
    const inside = (x: number, z: number) => {
      let yes = false;
      const p = room.polygon;
      for (let i = 0; i < p.length; i++) {
        const [a, b] = p[i],
          [c, d] = p[(i + 1) % p.length];
        if (z > b !== z > d && x < ((c - a) * (z - b)) / (d - b) + a) yes = !yes;
      }
      return yes;
    };
    if (!/bath|suite|kitchen|utility/.test(room.id))
      for (let z = 0.12; z <= 11.3; z += 0.23) {
        let min = 11,
          max = -1;
        for (let x = 0; x < 9.65; x += 0.05) {
          if (inside(x, z)) {
            min = Math.min(min, x);
            max = Math.max(max, x);
          }
        }
        if (max > min) box(base, (min + max) / 2, 0.004, -z, max - min, 0.007, 0.012, 0xc8b79f);
      }
  }
  for (const w of plan.walls ?? []) {
    const dx = w.b[0] - w.a[0],
      dz = w.b[1] - w.a[1],
      len = Math.hypot(dx, dz);
    const pivot = new T.Group();
    pivot.position.set(w.a[0], 0, -w.a[1]);
    pivot.rotation.y = Math.atan2(dz, dx);
    base.add(pivot);
    const h = w.a[1] === 0 && w.b[1] === 0 ? 0.5 : 1.23;
    const draw = (a: number, b: number, height = h) => {
      if (b > a + 0.001) {
        box(
          pivot,
          (a + b) / 2,
          height / 2,
          0,
          b - a,
          height,
          (w.thickness_m ?? 0.11) + 0.042,
          wall
        );
        box(
          pivot,
          (a + b) / 2,
          height + 0.012,
          0,
          b - a,
          0.026,
          (w.thickness_m ?? 0.11) + 0.043,
          0xfffef7
        );
      }
    };
    let start = 0;
    for (const gap of (plan.openings ?? [])
      .filter(g => g.wall_id === w.id)
      .sort((a, b) => a.offset_m - b.offset_m)) {
      // Plan openings start at their offset along wall A → B.
      const s = gap.offset_m,
        e = s + gap.width_m;
      draw(start, s);
      if (gap.kind === 'window') {
        draw(s, e, 0.29);
        for (let i = 0; i < 3; i++)
          box(pivot, s + (i * (e - s)) / 2, 0.7, 0, 0.042, 0.95, 0.066, greens);
        box(pivot, (s + e) / 2, 1.18, 0, e - s, 0.06, 0.09, greens);
      }
      if (gap.kind === 'door') {
        const m = box(
          pivot,
          s + gap.width_m * 0.25,
          0.51,
          0.433 * gap.width_m,
          gap.width_m,
          1.02,
          0.045,
          wood
        );
        m.rotation.y = -Math.PI / 3;
      }
      start = e;
    }
    draw(start, len);
  }
  const rug = (x: number, z: number, w: number, d: number, col: number) => {
    box(base, x, 0.025, -z, w, 0.045, d, col, 0.018);
    for (const i of [-1, 1])
      box(base, x, 0.05, -z + i * (d / 2 - 0.13), w - 0.12, 0.006, 0.023, 0xf7f1e8);
  };
  rug(5.98, 2.98, 2.77, 2.48, 0xb7bca4);
  rug(1.95, 2.7, 2.87, 2.5, 0xccb192);
  rug(2.22, 7.7, 2.6, 2.14, 0xcb9474);
  for (const item of plan.furniture ?? []) {
    const { x, z, width_m: w, depth_m: d, kind: k, yaw_deg } = item;
    const g = new T.Group();
    g.position.set(x, 0.05, -z);
    g.rotation.y = ((yaw_deg ?? 0) * Math.PI) / 180;
    base.add(g);
    const add = box.bind(null, g);
    if (k === 'bed') {
      add(0, 0.21, 0, w, 0.36, d, wood, 0.055);
      add(0, 0.43, 0, w - 0.03, 0.25, d - 0.03, wall, 0.09);
      add(0, 0.54, d * 0.11, w + 0.03, 0.18, d * 0.73, x < 2 ? 0x87a6a2 : greens, 0.075);
      add(0, 0.62, d * 0.31, w + 0.06, 0.09, d * 0.18, 0x47665a, 0.038);
      for (const a of [-1, 1]) add(a * w * 0.23, 0.6, -0.35 * d, w * 0.42, 0.18, 0.46, wall, 0.09);
      add(0, 0.46, -d * 0.5, w + 0.05, 0.86, 0.1, wood, 0.044);
    } else if (k === 'sofa' || k === 'chair') {
      const col = k === 'sofa' ? 0xd97c4b : 0x588275;
      add(0, 0.27, 0, w, 0.36, d, col, 0.12);
      add(0, 0.57, -d / 2 + 0.108, w, 0.58, 0.22, col, 0.099);
      if (k === 'sofa') {
        for (const a of [-1, 1]) {
          add(a * (w * 0.5 - 0.08), 0.46, 0, 0.15, 0.33, d, col, 0.065);
          add(
            a * 0.44,
            0.68,
            -0.15,
            0.34,
            0.36,
            0.2,
            a < 0 ? 0xf6cba3 : 0xf8ead4,
            0.072
          ).rotation.x = -0.28;
        }
      }
    } else if (k === 'table') {
      add(0, 0.57, 0, w, 0.1, d, 0xab7041, 0.04);
      for (const a of [-1, 1])
        for (const b of [-1, 1])
          add(a * w * 0.36, 0.29, b * d * 0.32, 0.066, 0.51, 0.066, 0x74573c);
      orb(g, 0, 0.68, 0, 0.12, 0.093, 0.12, 0x739165);
      if (w > 1.3) for (const i of [-1, 1]) orb(g, i * 0.44, 0.636, 0, 0.144, 0.023, 0.144, wall);
    } else {
      const h = k === 'counter' ? 0.69 : 0.81;
      add(0, h / 2, 0, w, h, d, wood, 0.026);
      add(0, h, 0, w + 0.02, 0.066, d + 0.02, k === 'counter' ? 0xe0ded0 : 0xc5966c, 0.02);
      for (let i = 0; i < Math.floor(w / 0.58); i++)
        add(-w * 0.5 + 0.53 + i * 0.55, 0.4, d * 0.5, 0.012, 0.67, 0.015, 0x81583f);
    }
  }
  for (const [x, z] of [
    [0.5, 3.8],
    [7.73, 0.62],
    [0.97, 8.88],
    [4.42, 5.14],
    [8.53, 6.88],
    [4.98, 8.1],
  ]) {
    box(base, x, 0.18, -z, 0.36, 0.38, 0.36, 0xb3734f, 0.12);
    for (let i = 0; i < 9; i++) {
      const a = i * 2.39,
        r = 0.13 + 0.07 * Math.sin(i);
      const leaf = orb(
        base,
        x + r * Math.cos(a),
        0.55 + (i % 3) * 0.09,
        -z + r * Math.sin(a),
        0.11,
        0.3,
        0.095,
        i % 2 ? greens : 0x376850
      );
      leaf.rotation.x = 0.78 * Math.sin(a);
      leaf.rotation.z = -0.78 * Math.cos(a);
    }
  }
  // Use an instanced draw per shared material and geometry. This model is rigid.
  const batches = new Map<string, T.Mesh[]>();
  base.updateMatrixWorld(true);
  base.traverse(node => {
    if (!(node instanceof T.Mesh) || Array.isArray(node.material)) return;
    const id = node.geometry.uuid + '-' + node.material.uuid;
    const batch = batches.get(id) ?? [];
    batch.push(node);
    batches.set(id, batch);
  });
  for (const batch of batches.values()) {
    if (batch.length < 2) continue;
    const group = new T.InstancedMesh(batch[0].geometry, batch[0].material, batch.length);
    batch.forEach((m, i) => {
      group.setMatrixAt(i, m.matrixWorld);
      m.removeFromParent();
    });
    group.castShadow = true;
    group.receiveShadow = true;
    base.add(group);
  }
  // These panorama entry points share the floor slabs' plan coordinates.
  for (const [name, x, z] of [
    ['primary', 1.85, 2.75],
    ['living', 6.2, 3.2],
  ] as const) {
    const pin = new T.Object3D();
    pin.name = name;
    pin.position.set(x, 0.7, -z);
    base.add(pin);
  }
  const spin = new T.Group();
  base.position.set(-4.825, -0.18, 5.3);
  spin.add(base);
  scene.add(spin);
  scene.add(new T.HemisphereLight(0xfffcf2, 0xa39a82, 1.2));
  const sun = new T.DirectionalLight(0xfff6ed, 2.02);
  sun.position.set(-6, 15, 7);
  sun.castShadow = true;
  Object.assign(sun.shadow.camera, {
    left: -10,
    right: 10,
    bottom: -10,
    top: 10,
    near: 1,
    far: 44,
  });
  sun.shadow.camera.updateProjectionMatrix();
  sun.shadow.mapSize.set(1024, 1024);
  sun.shadow.bias = -0.0005;
  sun.shadow.normalBias = 0.022;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = T.PCFShadowMap;
  scene.add(sun);
  const ground = new T.Mesh(new T.PlaneGeometry(55, 55), new T.ShadowMaterial({ opacity: 0.19 }));
  ground.rotation.x = -Math.PI / 2;
  ground.position.y = -0.57;
  ground.receiveShadow = true;
  scene.add(ground);
  return spin;
}
