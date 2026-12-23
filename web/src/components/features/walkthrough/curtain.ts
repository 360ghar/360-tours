import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import {
  itemBox,
  offset,
  overlap,
  roomAt,
  type Box,
  type Furniture,
  type Gap,
  type Layout,
} from './layout';

// Return the interior side in plan coordinates. A partition, transom with no
// height or a gap straddling a corner cannot supply exterior daylight.
export function exteriorSide(layout: Layout, g: Gap) {
  if (g.opening.kind !== 'window' || g.top <= g.sill) return;
  const face = g.depth / 2 + 0.096;
  return ([-1, 1] as const).find(dir =>
    [-0.47, 0, 0.47].every(
      u =>
        roomAt(layout, offset(g, g.angle, u * g.width, dir * face)) &&
        !roomAt(layout, offset(g, g.angle, u * g.width, -dir * face))
    )
  );
}

// Stage sheers only on glazing which borders a single interior. Their deepest
// folds clear the sill, and stay within walking clearance of the wall.
export function buildCurtains(
  overhead: THREE.Group,
  layout: Layout,
  paint: (key: string) => THREE.Material
) {
  const fabric: THREE.BufferGeometry[] = [],
    tracks: THREE.BufferGeometry[] = [];
  const fittings: { rail: Box; drops: Box[] }[] = [];
  for (const g of layout.gaps) {
    const w = g.width;
    if (g.opening.kind !== 'window' || w < 0.8 || g.top - g.sill < 0.75 || g.sill > 1.35) continue;
    const face = g.depth / 2 + 0.096;
    const interior = exteriorSide(layout, g);
    if (!interior) continue;
    const toWorld = new THREE.Matrix4().makeRotationY(g.angle).setPosition(g.x, 0, -g.z);
    const span = w - 0.064,
      height = layout.ceiling - 0.066;
    const rail: Box = {
      ...offset(g, g.angle, 0, interior * face),
      angle: g.angle,
      width: span,
      depth: 0.06,
    };
    if (layout.panels.some(p => overlap(p, rail))) continue;
    const rod = new THREE.BoxGeometry(span, 0.021, 0.055);
    tracks.push(rod.translate(0, layout.ceiling - 0.011, -interior * face).applyMatrix4(toWorld));
    const width = Math.min(0.68, w * 0.2);
    const drops = [-1, 1].map(side => ({
      ...offset(rail, rail.angle, (side * (span - width)) / 2),
      angle: rail.angle,
      width: width * 1.06,
      depth: rail.depth,
    }));
    fittings.push({ rail, drops });
    const count = Math.min(layout.gaps.length > 32 ? 3 : 7, Math.max(2, Math.round(width / 0.105)));
    const columns = count * 8;
    const rows = [
      0,
      0.035,
      0.038,
      0.23 * height,
      0.56 * height,
      0.79 * height,
      height - 0.085,
      height - 0.081,
      height,
    ];
    for (const side of [-1, 1]) {
      const sheet = new THREE.PlaneGeometry(width, height, columns, rows.length - 1);
      const p = sheet.getAttribute('position'),
        uv = sheet.getAttribute('uv');
      const rgba = new THREE.BufferAttribute(new Float32Array(p.count * 4), 4);
      for (let i = 0; i < p.count; i++) {
        const u = side === 1 ? 1 - uv.getX(i) : uv.getX(i);
        const y = rows[Math.floor(i / (columns + 1))],
          v = y / height;
        // Small lateral drift and a wider fall release the gathers below the track.
        const phase =
          u * count * 2 * Math.PI +
          0.65 * v * Math.sin(9 * u + side + 3 * v) +
          0.18 * Math.sin(13 * u);
        const fullness = Math.cos(phase);
        const reach = width * (0.84 + 0.16 * v) * (u + 0.025 * u * v * Math.sin(5 * u + side));
        const depth = 0.025 * fullness + 0.003 * v * Math.sin(1.74 * phase + v);
        const hem = y <= 0.036 || y >= height - 0.082 || u === 0 || u === 1;
        const light = (0.68 + 0.28 * fullness) * (hem ? 0.77 : 1);
        rgba.setXYZW(i, light, light, light, hem ? 0.94 : 0.72 + 0.14 * Math.abs(Math.sin(phase)));
        p.setXYZ(
          i,
          side * (span / 2 - reach),
          layout.ceiling - 0.02 - y + 0.008 * v * v * Math.sin(phase),
          -interior * (face + depth)
        );
        uv.setXY(i, u * width * 1.45, y);
      }
      sheet.setAttribute('color', rgba);
      sheet.computeVertexNormals();
      fabric.push(sheet.applyMatrix4(toWorld));
    }
  }
  if (!fabric.length) return;
  const base = paint('f:linen:#e8e2d5'),
    material = base.clone();
  material.onBeforeCompile = base.onBeforeCompile;
  material.side = THREE.DoubleSide;
  material.transparent = true;
  material.depthWrite = false;
  material.forceSinglePass = true;
  // Keep two draws for the floor. When furniture changes, reuse both meshes
  // and submit indices only for window treatments that still fit.
  function batch(parts: THREE.BufferGeometry[], finish: THREE.Material) {
    const geom = mergeGeometries(parts);
    const mesh = new THREE.Mesh(geom, finish);
    mesh.raycast = () => {};
    overhead.add(mesh);
    const index = geom.index!;
    const source = index.array.slice();
    const perWindow = parts.length / fittings.length;
    const offsets = [0];
    for (const part of parts) offsets.push(offsets[offsets.length - 1] + part.index!.count);
    return (shown: boolean[]) => {
      let count = 0;
      shown.forEach((visible, i) => {
        if (!visible) return;
        const first = offsets[i * perWindow],
          end = offsets[(i + 1) * perWindow];
        index.array.set(source.subarray(first, end), count);
        count += end - first;
      });
      index.needsUpdate = true;
      mesh.visible = count > 0;
      geom.setDrawRange(0, count);
    };
  }
  const frame = batch(tracks, paint('#e5e0d6'));
  const cloth = batch(fabric, material);
  let previous = fittings.map(() => true);
  return {
    update(items: Furniture[]) {
      const boxes = items.map(itemBox);
      const shown = fittings.map(
        ({ rail, drops }) =>
          !boxes.some(
            (b, i) =>
              drops.some(side => overlap(side, b)) ||
              (items[i].height_m >= layout.ceiling - 0.022 && overlap(rail, b))
          )
      );
      if (shown.every((v, i) => v === previous[i])) return;
      frame(shown);
      cloth(shown);
      previous = shown;
    },
    dispose() {
      material.dispose();
    },
  };
}
