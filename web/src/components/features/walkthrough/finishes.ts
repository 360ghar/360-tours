import * as THREE from 'three';
import boards from './materials/boards.webp';
import boardsN from './materials/boards-n.webp';
import boardsAO from './materials/boards-ao.webp';
import oak from './materials/oak.webp';
import oakN from './materials/oak-n.webp';
import oakR from './materials/oak-r.webp';
import plaster from './materials/plaster.webp';
import plasterN from './materials/plaster-n.webp';
import linen from './materials/linen.webp';
import linenN from './materials/linen-n.webp';
import knit from './materials/knit.webp';
import knitN from './materials/knit-n.webp';
import boucle from './materials/boucle.webp';
import boucleN from './materials/boucle-n.webp';
import stone from './materials/stone.webp';
import stoneN from './materials/stone-n.webp';
import slab from './materials/slab.webp';
import green from './materials/green.webp';

interface Scan {
  map: string;
  /** Mean sRGB of the scan. Use it for the first frame and to normalize the tint. */
  mean: number;
  repeat: number;
  normal?: string;
  relief?: number;
  roughnessMap?: string;
  ao?: string;
}

interface Finish {
  color: string;
  roughness: number;
  metalness?: number;
  scan?: Scan;
}

const veneer = {
  map: oak,
  mean: 0xa17e57,
  normal: oakN,
  relief: 1.6,
  repeat: 0.68,
};

// UVs are in metres, except for floors where one tile spans 2.4 m.
// The source material and scale for each scan are in materials/README.md.
const palette = new Map<string, Finish>([
  [
    'boards',
    {
      color: '#b19680',
      roughness: 0.56,
      scan: { map: boards, mean: 0x9a7247, normal: boardsN, relief: 1.4, ao: boardsAO, repeat: 1 },
    },
  ],
  ['oak', { color: '#9f8269', roughness: 0.67, scan: veneer }],
  ['walnut', { color: '#6a5145', roughness: 0.97, scan: { ...veneer, roughnessMap: oakR } }],
  [
    'wall',
    {
      color: '#e8e2d8',
      roughness: 0.91,
      scan: { map: plaster, mean: 0xb0a89c, normal: plasterN, relief: 0.32, repeat: 0.5 },
    },
  ],
  [
    'linen',
    {
      color: '#ede4d5',
      roughness: 0.92,
      scan: { map: linen, mean: 0xb0906a, normal: linenN, relief: 1.75, repeat: 1.68 },
    },
  ],
  [
    'boucle',
    {
      color: '#f0e4d1',
      roughness: 0.96,
      scan: { map: boucle, mean: 0xe9d3bb, normal: boucleN, relief: 1.55, repeat: 2.3 },
    },
  ],
  [
    'stone',
    {
      color: '#d6c7b3',
      roughness: 0.47,
      scan: { map: stone, mean: 0xb19d79, normal: stoneN, relief: 0.9, repeat: 1.6 },
    },
  ],
  [
    'slab',
    { color: '#eae3d7', roughness: 0.28, scan: { map: slab, mean: 0xf3f2f0, repeat: 0.67 } },
  ],
  ['brass', { color: '#dfb576', roughness: 0.29, metalness: 0.91 }],
  ['bronze', { color: '#51453c', roughness: 0.36, metalness: 0.83 }],
  [
    'knit',
    {
      color: '#dfd4c1',
      roughness: 0.89,
      scan: { map: knit, mean: 0x797571, normal: knitN, relief: 1.9, repeat: 1.14 },
    },
  ],
  ['porcelain', { color: '#efebe3', roughness: 0.23 }],
]);

export function createFinishes(invalidate: () => void) {
  const loader = new THREE.ImageLoader();
  const maps = new Map<string, THREE.Texture>();
  const materials = new Map<string, THREE.MeshStandardMaterial>();
  let disposed = false;

  // Bind a one-pixel neutral map until decode completes. A failed request leaves
  // the intended solid finish in place. Avoid a shader recompile on each load.
  function texture(url: string, repeat: number, pixel: number, srgb = false) {
    const cached = maps.get(url);
    if (cached) return cached;
    const fallback = new ImageData(1, 1);
    fallback.data.set([pixel >> 16, (pixel >> 8) & 255, pixel & 255, 255]);
    const tex = new THREE.Texture<ImageData | HTMLImageElement>(fallback);
    tex.colorSpace = srgb ? THREE.SRGBColorSpace : THREE.NoColorSpace;
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    tex.repeat.setScalar(repeat);
    tex.anisotropy = url === boards ? 4 : 1;
    tex.needsUpdate = true;
    maps.set(url, tex);
    loader.load(url, image => {
      if (disposed) return;
      tex.dispose(); // Release the 1 × 1 GPU allocation before resizing.
      tex.image = image;
      tex.needsUpdate = true;
      invalidate();
    });
    return tex;
  }

  // Furniture with baked vertex occlusion uses f: followed by the finish.
  // A tint such as linen:#acc2b4 sets the requested average, preserving weave.
  function paint(key: string) {
    const cached = materials.get(key);
    if (cached) return cached;
    const vertexColors = key.startsWith('f:');
    const [name, tint] = (vertexColors ? key.slice(2) : key).split(':');
    const finish = palette.get(name);
    const color = new THREE.Color(tint ?? finish?.color ?? name);
    const material = new THREE.MeshStandardMaterial({
      name: key,
      color,
      vertexColors,
      roughness: finish?.roughness ?? 0.63,
      metalness: finish?.metalness ?? 0,
    });
    const scan = finish?.scan;
    if (scan) {
      const mean = new THREE.Color(scan.mean);
      material.color.setRGB(color.r / mean.r, color.g / mean.g, color.b / mean.b);
      material.map = texture(scan.map, scan.repeat, scan.mean, true);
      if (scan.normal) {
        material.normalMap = texture(scan.normal, scan.repeat, 0x8080ff);
        material.normalScale.setScalar(scan.relief ?? 1);
      }
      if (scan.roughnessMap)
        material.roughnessMap = texture(scan.roughnessMap, scan.repeat, 0x878787);
      if (scan.ao) material.aoMap = texture(scan.ao, scan.repeat, 0xffffff);
    }
    materials.set(key, material);
    return material;
  }

  return {
    paint,
    glazing: () => texture(green, 1, 0xffffff, true),
    dispose() {
      disposed = true;
      materials.forEach(material => material.dispose());
      maps.forEach(map => map.dispose());
      materials.clear();
      maps.clear();
    },
  };
}
