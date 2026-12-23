import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import type { Furniture } from './layout';

type XYZ = [number, number, number];
type Geometry = THREE.BufferGeometry;
type Paint = (key: string) => THREE.Material;
const knit = 'knit:#ffffff',
  boucle = 'boucle:#ffffff',
  cloth = 'linen:#ffffff',
  matte = '#ffffff';
const { sin, cos, PI, abs } = Math;
const white = 0xffffff,
  ink = 0x352b26,
  milk = 0xf7f1e7;
const vec = (...args: XYZ) => new THREE.Vector3(...args);

// Work at representative sizes in metres, with the front toward -Z. Merge each
// finish into one draw per item, then let the parent scale to the measured box.
function workshop() {
  const batches = new Map<string, Geometry[]>();
  function add(key: string, g: Geometry, tint = white, shade?: (i: number) => number) {
    const pos = g.getAttribute('position'),
      normal = g.getAttribute('normal');
    const color = new THREE.Color(tint);
    const colors = new THREE.BufferAttribute(new Float32Array(pos.count * 3), 3);
    for (let i = 0; i < pos.count; i++) {
      if (pos.getY(i) < 0) pos.setY(i, 0);
      const occlusion =
        (0.6 + 0.4 * Math.min(1, pos.getY(i) * 7)) *
        (1 + Math.min(0, normal.getY(i)) * 0.32) *
        (shade?.(i) ?? 1);
      colors.setXYZ(i, color.r * occlusion, color.g * occlusion, color.b * occlusion);
    }
    g.setAttribute('color', colors);
    const parts = batches.get(key) ?? [];
    // RoundedBoxGeometry is non-indexed. Avoid expanding the cloth grids
    // into duplicated vertices when combining them with bevels.
    if (!g.index) g.setIndex(Array.from({ length: pos.count }, (_, i) => i));
    parts.push(g);
    batches.set(key, parts);
  }
  function finish(paint: Paint, [w, h, d]: XYZ) {
    const group = new THREE.Group();
    for (const [key, parts] of batches) {
      const geometry = mergeGeometries(parts)!;
      geometry.scale(1 / w, 1 / h, 1 / d);
      const mesh = new THREE.Mesh(geometry, paint('f:' + key));
      mesh.castShadow = mesh.receiveShadow = true;
      group.add(mesh);
    }
    return group;
  }
  function block(key: string, [w, h, d]: XYZ, center: XYZ, radius = 0, tint = white, yaw = 0) {
    const g = radius
      ? new RoundedBoxGeometry(w, h, d, key === boucle ? 2 : 1, radius)
      : new THREE.BoxGeometry(w, h, d);
    const uv = g.getAttribute('uv');
    for (let i = 0; i < uv.count; i++) {
      const axis = Math.floor((3 * i) / uv.count);
      const u = uv.getX(i) * (axis === 0 ? d : w),
        v = uv.getY(i) * (axis === 1 ? d : h);
      if (axis === 1 && (key === 'oak' || key === 'walnut')) uv.setXY(i, v, u);
      else uv.setXY(i, u + center[0], v + center[1]);
    }
    add(key, g.rotateY(yaw).translate(...center), tint);
  }
  function rod(key: string, a: XYZ, b: XYZ, start: number, end = start, tint = white, sides = 10) {
    const bottom = vec(...a),
      top = vec(...b),
      direction = top.clone().sub(bottom);
    const g = new THREE.CylinderGeometry(end, start, direction.length(), sides);
    const uv = g.getAttribute('uv');
    for (let i = 0; i < uv.count; i++)
      uv.setXY(i, uv.getX(i) * PI * (start + end), uv.getY(i) * direction.length());
    g.applyQuaternion(
      new THREE.Quaternion().setFromUnitVectors(vec(0, 1, 0), direction.normalize())
    );
    g.translate(...bottom.lerp(top, 0.5).toArray());
    add(key, g, tint);
  }
  // A pair of gathered panels meet along a shaped seam. Darken the gathers
  // independently of the weave so the seam stays visible from above.
  function cushion([w, h, d]: XYZ, center: XYZ, color: number, lean = 0, tilt = 0, finish = cloth) {
    const seed = center[0] * 7;
    const point = (u: number, v: number, side: number) => {
      const edge = (1 - u ** 4) * (1 - v ** 4);
      const tension =
        0.5 * sin(19 * u + 5 * v + seed) +
        0.35 * cos(7 * u - 18 * v + seed) +
        0.15 * sin(17 * u + 18 * v);
      const gather = 0.3 * tension * (1 - edge) ** 1.35;
      const dent = 0.116 * Math.exp(-(((u - seed * 0.025) / 0.28) ** 2)) * v ** 2;
      return vec(
        0.5 * w * u * (1 - 0.041 * v * v + 0.021 * tension * u * u),
        0.5 * h * v * (1 - 0.05 * u * u + 0.017 * tension * v * v - dent),
        0.5 * d * (side * (Math.sqrt(edge) + gather * edge ** 0.21) + 0.13 * sin(u * 4 + v + seed))
      )
        .applyEuler(new THREE.Euler(lean, 0, tilt))
        .add(vec(...center));
    };
    for (const side of [1, -1]) {
      const g = new THREE.PlaneGeometry(2, 2, 18, 14);
      const p = g.getAttribute('position'),
        uv = g.getAttribute('uv');
      const shades: number[] = [];
      for (let i = 0; i < p.count; i++) {
        const u = side * p.getX(i),
          v = p.getY(i);
        p.setXYZ(i, ...point(u, v, side).toArray());
        uv.setXY(i, uv.getX(i) * w, uv.getY(i) * h);
        shades.push(0.51 + 0.49 * (1 - u ** 6) * (1 - v ** 6));
      }
      g.computeVertexNormals();
      add(finish, g, color, i => shades[i]);
    }
    const path: THREE.Vector3[] = [];
    for (const sign of [1, -1]) {
      for (let i = 0; i < 18; i++) path.push(point(sign * (i / 9 - 1), -sign, 0));
      for (let j = 0; j < 14; j++) path.push(point(sign, sign * (j / 7 - 1), 0));
    }
    add(
      finish,
      new THREE.TubeGeometry(new THREE.CatmullRomCurve3(path, true), 64, 0.0035, 4, true),
      color
    );
  }
  function books(x: number, y: number, z: number) {
    for (const [w, d, he, yaw, tint] of [
      [0.32, 0.22, 0.036, -0.09, 0x454339],
      [0.29, 0.195, 0.026, 0.08, 0xb06f42],
    ]) {
      block(matte, [w - 0.007, he, d - 0.007], [x, y + he / 2 + 0.002, z], 0.002, milk, yaw);
      for (const yy of [y + 0.001, y + he + 0.003])
        block(matte, [w, 0.002, d], [x, yy, z], 0, tint, yaw);
      block(
        matte,
        [w, he, 0.007],
        [x - (sin(yaw) * d) / 2, y + he / 2 + 0.002, z - (cos(yaw) * d) / 2],
        0.002,
        tint,
        yaw
      );
      // Metallic foil bands on the spine and an embossed cover.
      for (const side of [-1, 1]) {
        const edge = w * 0.411 * side;
        block(
          matte,
          [0.005, he, 0.008],
          [
            x + cos(yaw) * edge - (sin(yaw) * d) / 2,
            y + he / 2 + 0.002,
            z - sin(yaw) * edge - (cos(yaw) * d) / 2,
          ],
          0,
          0xd6bc80,
          yaw
        );
      }
      y += he + 0.004;
    }
    for (const radius of [0.027, 0.032, 0.037, 0.042, 0.047, 0.052]) {
      const ring = new THREE.RingGeometry(radius, radius + 0.0015, 36).rotateX(-PI / 2);
      add(matte, ring.translate(x - 0.067, y + 0.0003, z), 0xe9cf98);
    }
  }
  function vase(x: number, y: number, z: number) {
    const profile = [
      [0, 0],
      [0.055, 0],
      [0.061, 0.006],
      [0.09, 0.066],
      [0.093, 0.095],
      [0.09, 0.119],
      [0.076, 0.148],
      [0.037, 0.18],
      [0.036, 0.207],
      [0.03, 0.207],
      [0.03, 0.18],
      [0.045, 0.16],
      [0, 0.1],
    ];
    add(
      'porcelain',
      new THREE.LatheGeometry(
        profile.map(([r, h]) => new THREE.Vector2(r, h)),
        28
      ).translate(x, y, z),
      0xe4d8bd
    );
    // Irregular sprays. Each leaf folds along its midrib and droops at the tip.
    for (let i = 0; i < 7; i++) {
      const a = i * 2.4,
        length = 0.132 + 0.055 * sin(i * 7),
        height = 0.262 + 0.076 * cos(i * 3);
      const at = (t: number) =>
        vec(x + length * cos(a) * t * t, y + 0.165 + t * height, z + 0.085 * sin(a) * t * t);
      for (let j = 0; j < 5; j++) {
        const start = at(j / 5),
          origin = at((j + 1) / 5);
        rod(matte, start.toArray(), origin.toArray(), 0.002, 0.0016, 0x635337, 5);
        for (const leaf of [-1, 1])
          for (const side of [-1, 1]) {
            const g = new THREE.PlaneGeometry(2, 1, 2, 4),
              p = g.getAttribute('position');
            for (let k = 0; k < p.count; k++) {
              const u = p.getX(k) * side,
                t = p.getY(k) + 0.5;
              const half = sin(t * PI) * 0.025;
              p.setXYZ(k, half * u, t * 0.103 - t * t * 0.092 - abs(u) * half * 0.52, t * 0.081);
            }
            g.rotateX(0.69 * sin(j + i + leaf))
              .rotateY(a + j * 2.1 + leaf * 1.1)
              .translate(...origin.toArray());
            g.computeVertexNormals();
            add(matte, g, [0x536039, 0x394a32, 0x788257, 0x597049][(i + j) % 4]);
          }
      }
    }
  }
  // A low ceramic fruit bowl plus turned wood lids on two storage jars.
  function servingSet(h: number) {
    // A pitcher and two cups on an oak serving tray.
    const tray = h + 0.022;
    block('oak', [0.524, 0.022, 0.279], [0.603, h + 0.011, 0.012], 0.01);
    const jug = [
      [0, 0],
      [0.059, 0],
      [0.073, 0.012],
      [0.079, 0.058],
      [0.074, 0.164],
      [0.053, 0.192],
      [0.048, 0.242],
      [0.052, 0.26],
      [0.044, 0.26],
      [0.04, 0.231],
      [0.046, 0.207],
      [0, 0.171],
    ];
    add(
      'porcelain',
      new THREE.LatheGeometry(
        jug.map(([r, y]) => new THREE.Vector2(r, y)),
        28
      ).translate(0.721, tray, 0),
      0xd9cfb7
    );
    add(
      'porcelain',
      new THREE.TorusGeometry(0.069, 0.011, 7, 24)
        .scale(0.81, 1, 1)
        .translate(0.776, tray + 0.142, 0),
      0xd9cfb7
    );
    for (const side of [-1, 1]) {
      const x = 0.505 + 0.046 * side,
        z = 0.06 * side;
      const cup = [
        [0, 0],
        [0.029, 0],
        [0.04, 0.014],
        [0.047, 0.078],
        [0.041, 0.078],
        [0.035, 0.018],
        [0, 0.012],
      ];
      add(
        'porcelain',
        new THREE.LatheGeometry(
          cup.map(([r, y]) => new THREE.Vector2(r, y)),
          20
        ).translate(x, tray, z),
        0x8c8a76
      );
      add(
        'porcelain',
        new THREE.TorusGeometry(0.019, 0.005, 5, 16).translate(x - 0.048, tray + 0.043, z),
        0x8c8a76
      );
    }

    const bowl = [
      [0, 0],
      [0.065, 0],
      [0.066, 0.009],
      [0.117, 0.031],
      [0.157, 0.074],
      [0.159, 0.089],
      [0.152, 0.089],
      [0.146, 0.076],
      [0.11, 0.041],
      [0.062, 0.022],
      [0, 0.022],
    ];
    add(
      'porcelain',
      new THREE.LatheGeometry(
        bowl.map(([r, y]) => new THREE.Vector2(r, y)),
        28
      ).translate(-0.43, h, -0.046),
      0xb9b2a6
    );
    for (let i = 0; i < 7; i++) {
      const a = i * 2.4,
        r = i === 6 ? 0 : 0.081;
      const fruit = new THREE.SphereGeometry(1, 12, 9).scale(0.042, 0.038, 0.046).rotateY(a + 0.4);
      add(
        matte,
        fruit.translate(-0.43 + cos(a) * r, h + (r ? 0.081 : 0.117), -0.046 + sin(a) * r),
        [0xe5a02b, 0xd88313, 0xe9c34f][i % 3]
      );
    }
    for (const side of [-1, 1]) {
      const x = -0.861 + 0.086 * side,
        y = h + 0.174 - 0.034 * side;
      rod('porcelain', [x, h, 0.038], [x, y, 0.038], 0.076, 0.073, 0xdcccb8, 24);
      rod('walnut', [x, y, 0.038], [x, y + 0.014, 0.038], 0.074, 0.074, white, 24);
      rod('brass', [x, y + 0.014, 0.038], [x, y + 0.027, 0.038], 0.014, 0.014);
    }
  }
  return { servingSet, add, finish, block, rod, cushion, books, vase };
}
type Workshop = ReturnType<typeof workshop>;

function chair({ add, rod, block }: Workshop): XYZ {
  const sand = 0xb4946e;
  for (const s of [-1, 1]) {
    for (const sign of [-1, 1]) {
      const x = s * 0.19,
        z = sign * 0.19;
      rod('walnut', [x, 0, z], [x * 0.89, 0.442, z * 0.84], 0.013, 0.023);
      rod('brass', [x, 0, z], [x * 0.991, 0.032, z * 0.987], 0.014, 0.014);
    }
    rod('walnut', [s * 0.17, 0.39, 0.16], [s * 0.147, 0.731, 0.168], 0.022, 0.017);
    rod('walnut', [s * 0.17, 0.41, -0.16], [s * 0.17, 0.41, 0.16], 0.017);
  }
  block('walnut', [0.442, 0.043, 0.399], [0, 0.43, -0.025], 0.02);
  block(boucle, [0.468, 0.093, 0.437], [0, 0.489, -0.022], 0.046, sand);
  // Sweep a padded shell around the seat. Back and front use concentric
  // radii so the exposed timber frame does not cut through the fabric.
  for (const outside of [false, true]) {
    const g = new THREE.BoxGeometry(2, 2, 2, 24, 6, 2);
    const p = g.getAttribute('position'),
      uv = g.getAttribute('uv');
    for (let i = 0; i < p.count; i++) {
      const u = p.getX(i),
        v = p.getY(i),
        t = p.getZ(i);
      const a = u * ((outside ? 1.4 : 1.37) - 0.097 * v * v);
      const r = outside ? 0.233 + t * 0.013 : 0.209 + 0.027 * t * (1 - 0.35 * v * v);
      const y = 0.702 + v * (outside ? 0.158 : 0.148) * (1 - 0.48 * u * u) - 0.067 * u * u;
      p.setXYZ(i, r * sin(a), y, r * cos(a) + (y - 0.78) * 0.045);
      if (abs(g.getAttribute('normal').getX(i)) === 1) uv.setXY(i, 0.03 * t, 0.18 * v);
      else if (abs(g.getAttribute('normal').getY(i)) === 1) uv.setXY(i, u * 0.31, 0.03 * t);
      else uv.setXY(i, u * 0.31, 0.18 * v);
    }
    g.computeVertexNormals();
    add(outside ? 'walnut' : boucle, g, outside ? white : sand);
  }
  return [0.5, 0.86, 0.5];
}

function sofa({ block, rod, cushion }: Workshop): XYZ {
  const flax = 0xb89e84;
  for (const s of [-1, 1]) {
    for (const sign of [-1, 1])
      rod('walnut', [s * 0.92, 0, sign * 0.34], [s * 0.903, 0.16, sign * 0.32], 0.028, 0.042);
    block(boucle, [0.152, 0.47, 0.823], [s * 0.924, 0.378, 0], 0.071, flax);
  }
  block('walnut', [1.94, 0.048, 0.79], [0, 0.152, 0], 0.02);
  block(boucle, [1.81, 0.152, 0.81], [0, 0.237, 0], 0.058, 0xb5a18b);
  block(boucle, [1.8, 0.472, 0.125], [0, 0.478, 0.357], 0.05, flax);
  for (let i = -1; i <= 1; i++) {
    block(boucle, [0.56, 0.175, 0.657], [i * 0.565, 0.37, -0.085], 0.079, flax);
    cushion([0.623, 0.468, 0.205], [i * 0.552, 0.585, 0.223], flax, 0.23, 0.035 * i, boucle);
  }
  cushion([0.402, 0.395, 0.187], [-0.607, 0.604, 0.056], 0x8b4a2c, 0.27, 0.2, knit);
  cushion([0.42, 0.377, 0.193], [0.593, 0.616, 0.038], 0x637065, 0.26, -0.29, knit);
  cushion([0.419, 0.252, 0.187], [0.414, 0.542, -0.104], milk, 0.19, 0.12);
  return [2, 0.84, 0.84];
}

function woodwork(
  { servingSet, add, block, rod, books, vase }: Workshop,
  type: string,
  styled: boolean
): XYZ {
  const counter = type === 'counter',
    tall = type === 'wardrobe';
  const w = counter ? 2.45 : tall ? 1.92 : 1.13,
    h = counter ? 0.91 : tall ? 2.16 : 1.12,
    d = counter ? 0.62 : tall ? 0.58 : 0.45;
  const base = tall || counter ? 0.083 : 0.18,
    top = h - 0.045;
  const face = -d / 2 + 0.028;
  if (tall || counter) block(matte, [w - 0.078, base, d - 0.075], [0, base / 2, 0.016], 0, ink);
  else
    for (const side of [-1, 1])
      for (const sign of [-1, 1]) {
        const x = side * (w / 2 - 0.063),
          z = sign * (d / 2 - 0.057);
        rod('walnut', [x, 0, z], [x * 0.98, base, z * 0.94], 0.014, 0.027);
        rod('brass', [x, 0, z], [x * 0.997, 0.036, z * 0.993], 0.015, 0.017);
      }
  block(
    'walnut',
    [w - 0.014, top - base, d - 0.073],
    [0, (base + top) / 2, 0.023],
    0.007,
    0x998571
  );
  block(tall ? 'walnut' : 'slab', [w, 0.045, d], [0, h - 0.0225, 0], 0.008);
  const n = counter ? 6 : tall ? 4 : 2;
  const span = (w - 0.038) / n;
  for (let i = 0; i < n; i++) {
    const x = span * (i - (n - 1) / 2);
    if (counter) {
      let y = base;
      for (const hh of [0.32, 0.3, top - base - 0.62]) {
        block(
          matte,
          [span - 0.006, hh - 0.008, 0.033],
          [x, y + hh * 0.5, face + 0.006],
          0.004,
          0x59645b
        );
        block('brass', [0.157, 0.009, 0.018], [x, y + hh - 0.04, face - 0.015], 0.003);
        y += hh;
      }
      continue;
    }
    const middle = (base + top) / 2;
    block(
      'oak',
      [span - 0.007, top - base - 0.013, 0.032],
      [x, middle, face + 0.005],
      0.004,
      tall ? 0xeee8df : 0xaa9279
    );
    if (!tall || i === 0 || i === n - 1) {
      for (let j = 0; j < 23; j++) {
        const px = x + ((j - 11) * (span - 0.017)) / 23;
        const g = new THREE.CylinderGeometry(
          0.012,
          0.012,
          top - base - 0.017,
          6,
          1,
          false,
          PI * 0.5,
          PI
        );
        add('oak', g.translate(px, middle, face - 0.009), tall ? 0xf1ebdf : 0xdfcfb9);
      }
    }
    const at = x + (span / 2 - 0.038) * (i % 2 ? -1 : 1);
    const size = tall ? 0.4 : 0.135;
    for (const sign of [-1, 1]) {
      const y = middle + sign * size * 0.44;
      rod('brass', [at, y, face], [at, y, face - 0.023], 0.006);
    }
    rod(
      'brass',
      [at, middle - size / 2, face - 0.021],
      [at, middle + size / 2, face - 0.021],
      0.006
    );
  }
  if (styled) {
    if (counter) servingSet(h);
    else {
      vase(w * 0.226, h, 0.022);
      books(-w * 0.223, h, -0.018);
    }
  }
  return [w, h, d];
}
function table({ block, rod, books, vase, add }: Workshop, low: boolean, styled: boolean): XYZ {
  const h = low ? 0.46 : 0.75,
    w = low ? 1.16 : 1.48,
    d = low ? 0.48 : 0.78;
  block(low ? 'slab' : 'oak', [w, 0.049, d], [0, h - 0.0245, 0], 0.018);
  if (low) {
    for (const s of [-1, 1]) {
      const x = s * 0.322;
      rod('walnut', [x, 0, 0], [x, h - 0.048, 0], 0.149, 0.095, white, 32);
      rod('brass', [x, 0.01, 0], [x, 0.022, 0], 0.149, 0.148, white, 32);
    }
  } else {
    block('oak', [w - 0.145, 0.067, d - 0.121], [0, h - 0.078, 0], 0.01);
    for (const s of [-1, 1])
      for (const t of [-1, 1])
        rod('oak', [s * 0.645, 0, t * 0.291], [s * 0.603, h - 0.05, t * 0.278], 0.027, 0.049);
  }
  if (styled && low) {
    books(-0.209, h, 0);
    const contour = [
      [0, 0],
      [0.057, 0],
      [0.062, 0.009],
      [0.124, 0.048],
      [0.123, 0.054],
      [0.115, 0.054],
      [0.048, 0.017],
      [0, 0.015],
    ];
    add(
      'bronze',
      new THREE.LatheGeometry(
        contour.map(([r, y]) => new THREE.Vector2(r, y)),
        28
      ).translate(0.251, h, 0.021)
    );
  } else if (styled) vase(0, h, 0);
  return [w, h, d];
}

// A rounded turn at each mattress edge introduces the hanging part of the
// fabric without folding it back through itself. Keep a small offset between
// layers along the sides as well as at the top of the bed.
function drape({ add }: Workshop, runner: boolean, tint: number) {
  const rows = runner ? 20 : 48,
    cols = 60;
  const grid = new THREE.PlaneGeometry(2, 1, cols, rows);
  const p = grid.getAttribute('position'),
    uv = grid.getAttribute('uv');
  const shades: number[] = [];
  const hem = [0, 1, 2, 3].map(() => [] as THREE.Vector3[]);
  const turn = (s: number) => {
    const angle = PI * 0.5 * Math.min(1, s * 2);
    return [sin(angle), 1 - cos(angle) + Math.max(0, s - 0.5) * 3.8];
  };
  const along = (u: number, v: number) =>
    0.438 + 0.272 * v - 0.058 * u + 0.017 * cos(4 * u + v) + 0.008 * sin(8 * u - 1.6 * v);
  for (let i = 0; i < p.count; i++) {
    const u = p.getX(i),
      v = p.getY(i) + 0.5;
    const t = runner ? along(u, v) : v;
    const side = Math.max(0, (abs(u) - 0.75) * 4),
      foot = Math.max(0, (t - 0.79) / 0.21);
    const [sx, sy] = turn(side),
      [fz, fy] = turn(foot);
    const pleat =
      0.46 * sin(7 * u + 5 * t + cos(3 * u + t)) +
      0.27 * cos(16 * u - 5 * t + sin(9 * u + 3 * t)) +
      0.14 * sin(24 * u + 11 * t);
    const fold = 0.057 * Math.exp(-(((t - 0.149 + 0.015 * sin(7 * u)) / 0.055) ** 2));
    // Let the hem rest on the duvet. Only the free hanging ends flare out.
    const overhang = Math.max(0, sy - 1);
    const overlap = runner ? 0.0065 + overhang * (0.003 + 0.002 * cos(8 * v + u)) : 0;
    const x =
      Math.sign(u) *
      (0.69 * Math.min(1, abs(u) / 0.75) +
        (0.093 + overlap) * sx +
        0.003 * sy * sin(19 * t + u + sin(27 * t)));
    const z =
      0.518 -
      1.377 * Math.min(1, t / 0.79) -
      0.126 * fz +
      0.004 * fy * cos(27 * u) +
      0.024 * sin(7 * u) * (1 - t);
    let y = 0.637 + fold - 0.047 * Math.exp(-t * 27) + 0.032 * pleat + 0.009 * cos(23 * t - 8 * u);
    y -= 0.114 * Math.max(sy, fy) + 0.017 * Math.min(sy, fy);
    if (runner) {
      const ripple =
        0.025 * Math.exp(-(((u + 0.36 - 0.155 * v) / 0.12) ** 2)) +
        0.017 * Math.exp(-(((u - 0.42 + 0.08 * v) / 0.075) ** 2));
      y +=
        0.0065 +
        4 * v * (1 - v) * (ripple + 0.006 + 0.004 * cos(8 * u + 7 * v)) -
        overhang * (0.031 - 0.033 * u + 0.01 * cos(5 * v));
    }
    p.setXYZ(i, x, y, z);
    uv.setXY(i, u, v * (runner ? 0.52 : 1.73));
    const border =
      runner && (v < 0.07 || v > 0.93 || (v > 0.13 && v < 0.17) || (v > 0.83 && v < 0.87));
    const contact = runner
      ? 0
      : 0.42 * Math.exp(-((Math.max(0, along(u, 0) - t, t - along(u, 1)) / 0.019) ** 2)) +
        0.32 * Math.exp(-(((t - 0.079) / 0.076) ** 2));
    shades.push((border ? 0.52 : 1) * (0.94 + 0.06 * pleat - 0.085 * (sy + fy) - contact));
    const point = vec(x, y, z);
    if (v === 0) hem[0].push(point);
    if (u === 1) hem[1].push(point);
    if (v === 1) hem[2].push(point);
    if (u === -1) hem[3].push(point);
  }
  grid.computeVertexNormals();
  add(runner ? knit : cloth, grid, tint, i => shades[i]);
  for (const line of hem)
    add(
      cloth,
      new THREE.TubeGeometry(
        new THREE.CatmullRomCurve3(line),
        line.length - 1,
        runner ? 0.003 : 0.0035,
        5
      ),
      tint
    );
}
function bed(kit: Workshop, sage: boolean): XYZ {
  const { block, rod, cushion } = kit;
  const flax = sage ? 0x796a54 : 0x705548;
  for (const s of [-1, 1])
    for (const t of [-1, 1])
      rod('walnut', [s * 0.663, 0, t * 0.82], [s * 0.663, 0.21, t * 0.82], 0.031, 0.043);
  block('walnut', [1.458, 0.128, 1.864], [0, 0.228, -0.014], 0.03);
  block(boucle, [1.515, 0.167, 1.842], [0, 0.313, 0], 0.043, flax);
  block(boucle, [1.611, 0.711, 0.112], [0, 0.584, 0.966], 0.055, flax);
  block(cloth, [1.47, 0.213, 1.806], [0, 0.466, -0.043], 0.083, 0xe5dbce);
  for (const s of [-1, 1]) {
    block(boucle, [0.809, 0.599, 0.165], [0.407 * s, 0.63, 0.911], 0.081, flax);
    cushion(
      [0.722, 0.39, 0.235],
      [0.367 * s, 0.73, 0.65 + 0.017 * s],
      0xe2d7c8,
      0.41 - 0.08 * s,
      0.083 * s
    );
    cushion(
      [0.605, 0.34, 0.22],
      [0.304 * s, 0.708, 0.445],
      sage ? 0xbdb6a6 : 0xb4987f,
      0.59 + 0.102 * s,
      -0.092 * s
    );
  }
  cushion(
    [0.608, 0.24, 0.214],
    [0.058, 0.733, 0.254],
    sage ? 0x8e5435 : 0x626344,
    0.37,
    -0.061,
    knit
  );
  drape(kit, false, milk);
  drape(kit, true, sage ? 0x566455 : 0x697253);
  return [1.672, 0.94, 2.07];
}
export function buildFurniture(
  node: THREE.Group,
  f: Furniture,
  paint: Paint,
  cache = new Map<string, THREE.Group>(),
  ceiling = 3
): void {
  const kind = f.kind === 'cabinet' && f.height_m > 1.36 ? 'wardrobe' : f.kind;
  const low = kind === 'table' && f.height_m < 0.62;
  const sage = kind === 'bed' && f.width_m > 1.64;
  // Tabletop styling stays with the selected piece. Keep it below the ceiling.
  const styled =
    ['table', 'counter', 'cabinet'].includes(kind) &&
    f.height_m <= 1.36 &&
    f.height_m * (low ? 1.17 : 1.8) < ceiling;
  const key = [kind, low, sage, styled].join('/');
  let model = cache.get(key);
  if (!model) {
    const kit = workshop();
    let dims: XYZ;
    switch (kind) {
      case 'chair':
        dims = chair(kit);
        break;
      case 'sofa':
        dims = sofa(kit);
        break;
      case 'bed':
        dims = bed(kit, sage);
        break;
      case 'table':
        dims = table(kit, low, styled);
        break;
      default:
        dims = woodwork(kit, kind, styled);
    }
    model = kit.finish(paint, dims);
    cache.set(key, model);
  }
  for (const mesh of model.children) node.add(mesh.clone());
}
