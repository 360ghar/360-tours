import * as THREE from 'three';
import {
  type Layout,
  type Furniture,
  itemBox,
  offset,
  inside,
  overlap,
  cutsInterior,
  point,
  type Box,
} from './layout';

// Place a print only above a staged item with an uninterrupted, parallel wall.
// Decorations belong to the preview. They never modify measurements or paths.
export function printPlacement(layout: Layout, item: Furniture) {
  if (item.kind !== 'sofa' && item.kind !== 'bed') return;
  const box = itemBox(item);
  const w = Math.min(item.width_m * 0.73, 1.65);
  const h = w * 0.53;
  const y = Math.max(1.61, item.height_m + 0.23 + h / 2);
  if (w < 0.8 || y + h / 2 > layout.ceiling - 0.22) return;
  for (const p of layout.panels) {
    if (p.base > 0 || p.top < layout.ceiling || Math.abs(Math.sin(box.angle - p.angle)) > 0.001)
      continue;
    const { x, z } = offset({ x: 0, z: 0 }, -box.angle, p.x - box.x, p.z - box.z);
    const back = -z - p.depth / 2;
    if (
      back < box.depth / 2 - 0.001 ||
      back > box.depth / 2 + 0.38 ||
      Math.abs(x) + w / 2 + 0.1 > p.width / 2
    )
      continue;
    return { back, y, w, h };
  }
}

// Generate an original layered ink landscape. Reuse one canvas per palette.
function landscape(bed: boolean) {
  const canvas = document.createElement('canvas');
  canvas.width = 1024;
  canvas.height = 512;
  const ctx = canvas.getContext('2d')!;
  let state = bed ? 784 : 841;
  const noise = () => (state = (Math.imul(state, 1664525) + 1013904223) >>> 0) / 4294967296 - 0.5;
  const palette = bed
    ? ['#e5dfcc', '#dcb585', '#acb3a2', '#8a9f92', '#6c8578', '#536e60', '#2f4a40', '#192e2b']
    : ['#f0e4cb', '#bc603c', '#e4c09a', '#c99973', '#a77452', '#7a5041', '#513d35', '#242827'];
  ctx.fillStyle = palette[0];
  ctx.fillRect(0, 0, 1024, 512);
  ctx.beginPath();
  ctx.arc(bed ? 398 : 683, 174, 76, 0, Math.PI * 2);
  ctx.fillStyle = palette[1];
  ctx.fill();
  for (let i = 2; i < palette.length; i++) {
    ctx.beginPath();
    let shift = 0;
    for (let x = 0; x <= 1024; x++) {
      shift = 0.992 * shift + noise() * 3.2;
      const y =
        105 +
        i * 54 +
        67 * Math.sin(0.0046 * x + i * 2.86) +
        26 * Math.sin(0.009 * x + 1.3 * i) +
        10 * Math.sin(x * 0.024 + i) +
        (bed ? 1 : 0.3) * shift;
      ctx.lineTo(x, y);
    }
    ctx.lineTo(1024, 512);
    ctx.lineTo(0, 512);
    ctx.fillStyle = palette[i];
    ctx.fill();
  }
  const image = ctx.getImageData(0, 0, 1024, 512);
  for (let i = 0; i < image.data.length; i += 4) {
    const n = noise() * 36;
    for (let j = i; j < i + 3; j++) image.data[j] += n;
  }
  ctx.putImageData(image, 0, 0);
  const map = new THREE.CanvasTexture(canvas);
  map.colorSpace = THREE.SRGBColorSpace;
  return new THREE.MeshStandardMaterial({ map, roughness: 0.86 });
}

export function staging(
  layout: Layout,
  paint: (key: string) => THREE.Material,
  light: (m: THREE.Material) => void
) {
  const unit = new THREE.BoxGeometry();
  const prints = new Map<string, THREE.MeshStandardMaterial>();
  const rugs: Box[] = [];
  const accents = new THREE.Group();
  function decorate(f: Furniture) {
    if (f.kind !== 'sofa' && f.kind !== 'bed') return;
    const node = new THREE.Group();
    node.rotation.y = itemBox(f).angle;
    node.position.set(f.x, 0, -f.z);
    accents.add(node);
    function add(m: THREE.Material, w: number, h: number, d: number, y: number, z: number) {
      const part = new THREE.Mesh(unit, m);
      part.position.set(0, y, z);
      part.scale.set(w, h, d);
      part.receiveShadow = true;
      part.raycast = () => {};
      node.add(part);
    }
    const frame = printPlacement(layout, f);
    if (frame) {
      const { back, y, w, h } = frame;
      let print = prints.get(f.kind);
      if (!print) {
        print = landscape(f.kind === 'bed');
        light(print);
        prints.set(f.kind, print);
      }
      add(paint('walnut'), w, h, 0.043, y, back - 0.024);
      add(paint('#f9f5eb'), w - 0.036, h - 0.036, 0.002, y, back - 0.046);
      add(print, w - 0.15, h - 0.15, 0.001, y, back - 0.048);
    }
    const b = itemBox(f);
    const room = layout.rooms.find(r => r.id === f.room_id);
    const w = b.width + 0.34,
      d = b.depth * 0.69 + 0.88,
      z = -(b.depth / 2 + 0.26);
    if (!room || b.width < 1.2 || b.width > 3 || b.depth > 2.8) return;
    const mat = { ...offset(b, b.angle, 0, -z), angle: b.angle, width: w, depth: d };
    if (
      rugs.some(other => overlap(other, mat)) ||
      layout.panels.some(p => overlap(mat, p)) ||
      layout.gaps.some(g => overlap(mat, g))
    )
      return;
    if (
      room.polygon.some((v, i, poly) =>
        cutsInterior(mat, point(v), point(poly[(i + 1) % poly.length]))
      )
    )
      return;
    for (const x of [-w / 2, w / 2])
      for (const a of [-d / 2, d / 2]) {
        const p = offset(mat, mat.angle, x, a);
        if (!inside(p, room.polygon)) return;
      }
    rugs.push(mat);
    add(paint('knit:#908475'), w, 0.004, d, 0.002, z);
    add(paint('knit:#d1c6b4'), w - 0.04, 0.003, d - 0.04, 0.005, z);
    add(paint('knit:#746c5f'), w - 0.12, 0.001, d - 0.12, 0.007, z);
    add(paint('knit:#c3b5a0'), w - 0.145, 0.001, d - 0.145, 0.008, z);
  }
  return {
    accents,
    decorate,
    reset() {
      accents.clear();
      rugs.length = 0;
    },
    dispose() {
      unit.dispose();
      prints.forEach(p => {
        p.map?.dispose();
        p.dispose();
      });
    },
  };
}
