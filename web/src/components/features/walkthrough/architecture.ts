import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { exteriorSide } from './curtain';
import { hinge, offset, type Box, type Gap, type Layout } from './layout';

type Finish = (key: string) => THREE.Material;

// Keep one draw per finish and per independently moving part. In particular, the
// pointer picker expects the immediate parent of every lock and panel to be its hinge.
function joinery(paint: Finish, detail: boolean) {
  const parts = new Map<string, THREE.BufferGeometry[]>();
  const matrix = new THREE.Matrix4();
  let along = 0;
  function align(b: Box) {
    matrix.makeRotationY(b.angle).setPosition(b.x, 0, -b.z);
    along = b.x * Math.cos(b.angle) + b.z * Math.sin(b.angle);
  }
  function add(key: string, g: THREE.BufferGeometry) {
    const list = parts.get(key) ?? [];
    list.push((g.index ? g.toNonIndexed() : g).applyMatrix4(matrix));
    parts.set(key, list);
  }
  function block(
    key: string,
    w: number,
    h: number,
    d: number,
    x: number,
    y: number,
    z: number,
    radius = 0,
    hiddenEnds?: number[]
  ) {
    if (Math.min(w, h, d) <= 0) return;
    const g = (
      detail && radius ? new RoundedBoxGeometry(w, h, d, 1, radius) : new THREE.BoxGeometry(w, h, d)
    ).translate(x, y, z);
    if (hiddenEnds?.length && g.index) {
      const normal = g.getAttribute('normal');
      g.setIndex(Array.from(g.index.array).filter(i => !hiddenEnds.includes(normal.getX(i))));
    }
    // Continue plaster over headers and sills. Cut veneer at furniture scale
    // with grain following the long axis, even on the narrow frame returns.
    if (key === 'wall' || key === 'oak' || key === 'walnut') {
      const p = g.getAttribute('position'),
        normal = g.getAttribute('normal'),
        uv = g.getAttribute('uv');
      for (let i = 0; i < p.count; i++) {
        const a = along + (Math.abs(normal.getX(i)) > 0.7 ? p.getZ(i) : p.getX(i));
        const b = Math.abs(normal.getY(i)) > 0.7 ? p.getZ(i) : p.getY(i);
        if (key === 'wall') uv.setXY(i, a, b);
        else if (w > h) uv.setXY(i, b / 1.15, a / 2.1);
        else uv.setXY(i, a / 1.15, b / 2.1);
      }
    }
    add(key, g);
  }
  function pin(
    key: string,
    r: number,
    length: number,
    x: number,
    y: number,
    z: number,
    axis: 'x' | 'y' | 'z'
  ) {
    const g = new THREE.CylinderGeometry(r, r, length, detail ? 16 : 8);
    if (axis === 'x') g.rotateZ(Math.PI / 2);
    if (axis === 'z') g.rotateX(Math.PI / 2);
    add(key, g.translate(x, y, z));
  }
  function attach(parent: THREE.Object3D) {
    for (const [key, group] of parts)
      parent.add(new THREE.Mesh(mergeGeometries(group), paint(key)));
    parts.clear();
  }
  return { align, block, pin, attach };
}

function door(g: Gap, paint: Finish, detail: boolean) {
  const pivot = hinge(g),
    node = new THREE.Group();
  const { block, pin, attach } = joinery(paint, detail);
  // The 25 mm hinge setback, undercut and 45 mm body follow the collision slab.
  const w = Math.max(0.01, g.width - 0.05),
    h = g.top - g.sill - 0.04;
  node.position.set(pivot.x, g.sill + 0.014, -pivot.z);
  node.rotation.y = g.angle;
  if (h <= 0) return node;
  if (!detail || w < 0.5 || h < 1.35) {
    block('oak', w, h, 0.045, w / 2, h / 2, 0);
  } else {
    // A fluted hinge stile has a recessed backing and a thin metal inlay.
    const pitch = Math.min(0.025, w / 28),
      strip = 9 * pitch;
    block('walnut', strip, h, 0.035, strip / 2, h / 2, 0);
    for (let i = 0; i < 9; i++)
      block('oak', pitch - 0.004, h, 0.045, (i + 0.5) * pitch, h / 2, 0, 0.0025);
    block('brass', 0.004, h, 0.042, strip + 0.002, h / 2, 0);
    block('oak', w - strip - 0.004, h, 0.045, (strip + w + 0.004) / 2, h / 2, 0, 0.003);
  }
  if (w >= 0.32 && h >= 0.6) {
    const x = w - 0.083,
      y = Math.min(1, h * 0.52);
    // Backplates, collar and return lever are mirrored on the two faces.
    for (const sign of [-1, 1]) {
      pin('bronze', 0.031, 0.006, x, y, sign * 0.025, 'z');
      pin('brass', 0.029, 0.006, x, y, sign * 0.03, 'z');
      pin('brass', 0.012, 0.046, x, y, sign * 0.055, 'z');
      pin('brass', 0.011, 0.146, x - 0.063, y, sign * 0.078, 'x');
      if (!detail) continue;
      for (const end of [-0.128, -0.018])
        pin('bronze', 0.01125, 0.002, x + end, y, sign * 0.078, 'x');
      pin('bronze', 0.014, 0.006, x, y, sign * 0.038, 'z');
      pin('bronze', 0.026, 0.006, x, y - 0.096, sign * 0.025, 'z');
      pin('brass', 0.024, 0.006, x, y - 0.096, sign * 0.03, 'z');
      pin('bronze', 0.012, 0.007, x, y - 0.096, sign * 0.034, 'z');
      block('brass', 0.033, 0.008, 0.015, x, y - 0.096, sign * 0.044, 0.002);
      for (const at of [0.17, h / 2, h - 0.17]) {
        pin('brass', 0.008, 0.098, 0.004, at, sign * 0.023, 'y');
        pin('bronze', 0.0082, 0.003, 0.004, at + 0.016, sign * 0.023, 'y');
      }
    }
    if (detail) {
      block('brass', 0.003, 0.17, 0.025, w, y, 0);
      block('bronze', 0.008, 0.023, 0.013, w, y, 0, 0.002);
    }
  }
  attach(node);
  return node;
}

export function buildArchitecture(
  scene: THREE.Scene,
  layout: Layout,
  overhead: THREE.Group,
  paint: Finish
): THREE.Group[] {
  // Large imported floors retain door hardware and silhouettes, with fewer
  // small bevels and fittings. Never subdivide in proportion to a metric input.
  const detail = layout.gaps.length <= 32 && layout.panels.length <= 140;
  const shell = joinery(paint, detail),
    top = joinery(paint, detail);
  const trim = '#e9e4d9',
    seam = '#675f56';
  // A cap buried inside a neighbouring panel still leaks a thin line at
  // multisampled edges. Remove only matching, oppositely directed end faces.
  const joint = (b: Box, side: number, dir = side) => {
    const p = offset(b, b.angle, (side * b.width) / 2);
    return [p.x, p.z, b.depth, dir * Math.cos(b.angle), dir * Math.sin(b.angle)]
      .map(n => Math.round(n * 1e5))
      .join(',');
  };
  const ends = new Set(layout.panels.flatMap(p => [joint(p, -1), joint(p, 1)]));
  for (const wall of layout.panels) {
    const { width: w, depth: d, base } = wall;
    const panel = base > 0 ? top : shell;
    panel.align(wall);
    const hidden = [-1, 1].filter(sign => ends.has(joint(wall, sign, -sign)));
    panel.block('wall', w, wall.top - base, d, 0, (wall.top + base) / 2, 0, 0, hidden);
    if (base === 0 && wall.top > 0.12) {
      shell.block(seam, w, 0.012, d + 0.018, 0, 0.006, 0);
      shell.block(trim, w, 0.088, d + 0.027, 0, 0.056, 0);
      shell.block(trim, w, 0.008, d + 0.018, 0, 0.104, 0);
    }
    if (wall.top === layout.ceiling && wall.top > 0.1) {
      top.align(wall);
      top.block(trim, w, 0.046, d + 0.054, 0, wall.top - 0.045, 0);
      top.block(seam, w, 0.022, d + 0.018, 0, wall.top - 0.011, 0);
    }
  }
  for (const g of layout.gaps) {
    const { width: w, depth: d, sill } = g,
      h = g.top - sill,
      y = sill + h / 2;
    if (h <= 0) continue;
    shell.align(g);
    top.align(g);
    if (g.opening.kind === 'window') {
      shell.block(exteriorSide(layout, g) ? 'glass' : 'partition', w, h, 0.01, 0, y, 0);
      const rail = Math.min(0.044, w / 5, h / 5);
      for (const side of [-1, 1]) {
        // Inner plaster returns exposed between the glazing and the wall face.
        shell.block('wall', 0.004, h, d, side * (w / 2 - 0.002), y, 0);
        shell.block('bronze', rail, h, 0.058, (side * (w - rail)) / 2, y, 0);
        shell.block('bronze', w - 2 * rail, rail, 0.06, 0, y + (side * (h - rail)) / 2, 0);
      }
      if (w > 0.95) shell.block('bronze', 0.04, h, 0.063, 0, y, 0);
      if (w > 1.8) shell.block('bronze', w, 0.028, 0.062, 0, y + h * 0.26, 0);
      if (sill >= 0.06) shell.block('slab', w + 0.095, 0.045, d + 0.12, 0, sill - 0.015, 0, 0.003);
      continue;
    }
    const leaf = g.opening.kind === 'door';
    shell.block('oak', w, 0.01, d + 0.07, 0, sill, 0, 0.002);
    // Set the casing forward of the skirting. The header stays hidden in the editor.
    for (const side of [-1, 1]) {
      const x = side * (w / 2 + 0.028);
      shell.block('walnut', 0.092, h - 0.023, d + 0.032, x, y - 0.0115, 0);
      shell.block('oak', 0.068, h - 0.006, d + 0.046, x + side * 0.005, y - 0.003, 0, 0.003);
    }
    if (leaf && detail && w >= 0.37 && h >= 0.64) {
      const y = sill + 0.014 + Math.min(1, (h - 0.04) * 0.52),
        x = w / 2 - 0.018;
      shell.block('brass', 0.002, 0.145, 0.042, x, y, 0);
      shell.block('bronze', 0.002, 0.027, 0.015, x - 0.001, y, 0);
    }
    const head = Math.min(0.073, layout.ceiling - g.top + 0.006);
    top.block('walnut', w + 0.148, head + 0.017, d + 0.032, 0, g.top + head / 2 - 0.0145, 0);
    top.block('oak', w + 0.134, head, d + 0.046, 0, g.top + head / 2 - 0.006, 0, 0.003);
    // Only fit a switch if a solid wall continues beyond the latch.
    if (leaf && detail && g.passable) {
      const latch = offset(g, g.angle, w / 2);
      const solid = layout.panels.some(p => {
        if (
          p.base > 0 ||
          p.top < 1.3 ||
          p.width < 0.39 ||
          p.angle !== g.angle ||
          p.depth !== g.depth
        )
          return false;
        const start = offset(p, p.angle, -p.width / 2);
        return Math.hypot(latch.x - start.x, latch.z - start.z) < 1e-5;
      });
      if (solid)
        for (const side of [-1, 1]) {
          const x = w / 2 + 0.228,
            z = d / 2;
          shell.block(seam, 0.09, 0.09, 0.004, x, 1.18, side * (z + 0.002));
          shell.block(trim, 0.088, 0.088, 0.012, x, 1.18, side * (z + 0.009), 0.003);
          shell.block(seam, 0.064, 0.061, 0.004, x, 1.18, side * (z + 0.015));
          for (const dx of [-0.0155, 0.0155])
            shell.block(trim, 0.029, 0.058, 0.008, x + dx, 1.18, side * (z + 0.019), 0.002);
        }
    }
  }
  shell.attach(scene);
  top.attach(overhead);
  return layout.doors.map(g => {
    const node = door(g, paint, detail);
    scene.add(node);
    return node;
  });
}
