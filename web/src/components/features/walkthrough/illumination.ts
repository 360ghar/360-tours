import { exteriorSide } from './curtain';
import * as THREE from 'three';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { bounds, inside, spawn, type Layout, type Point } from './layout';

// A single floor-space atlas keeps the shader cost independent of room count.
// R = wall proximity, G = pools under downlights, B = daylight near actual glazing.
export function lightPlan(layout: Layout) {
  const min = new THREE.Vector2(Infinity, Infinity);
  const max = new THREE.Vector2(-Infinity, -Infinity);
  const lamps: Point[] = [];
  for (const room of layout.rooms) {
    for (const [x, z] of room.polygon) {
      const point = new THREE.Vector2(x, z);
      min.min(point);
      max.max(point);
    }
    const previous = lamps.length;
    const b = bounds(room);
    const grid = (size: number) => {
      const count = Math.min(4, Math.max(1, Math.round(size / 2.4)));
      return Array.from({ length: count }, (_, i) =>
        count === 1 ? 0 : (size - 1.22) * (i / (count - 1) - 0.5)
      );
    };
    for (const dx of grid(b.width))
      for (const dz of grid(b.depth)) {
        const point = { x: b.x + dx, z: b.z + dz };
        if (inside(point, room.polygon)) lamps.push(point);
      }
    if (lamps.length === previous) {
      const center = spawn(layout, room, []);
      if (center) lamps.push(center);
    }
  }
  min.subScalar(1);
  max.addScalar(1);
  const extent = max.sub(min);
  const size = Math.max(extent.x, extent.y, 1);
  min.x -= (size - extent.x) / 2;
  min.y -= (size - extent.y) / 2;
  return { lamps, min, size };
}

function bake(layout: Layout, lamps: Point[], min: THREE.Vector2, size: number) {
  const grid = document.createElement('canvas');
  grid.width = grid.height = Math.min(1024, Math.ceil(size * 72));
  const ctx = grid.getContext('2d')!;
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, grid.width, grid.height);
  const scale = grid.width / size;
  ctx.scale(scale, scale);
  ctx.translate(-min.x, -min.y);
  // Draw the widest bands first. Perpendicular runs overlap only at corners.
  ctx.lineCap = 'round';
  for (let i = 20; i >= 0; i--) {
    const t = i / 20;
    ctx.strokeStyle = 'rgb(' + Math.round(255 * Math.exp(-4 * t * t)) + ',0,0)';
    for (const panel of layout.panels) {
      if (panel.base > 0) continue;
      const dx = (Math.cos(panel.angle) * panel.width) / 2;
      const dz = (Math.sin(panel.angle) * panel.width) / 2;
      ctx.lineWidth = panel.depth + 1.7 * t * t;
      ctx.beginPath();
      ctx.moveTo(panel.x - dx, panel.z - dz);
      ctx.lineTo(panel.x + dx, panel.z + dz);
      ctx.stroke();
    }
  }
  ctx.globalCompositeOperation = 'lighter';
  function pool(p: Point, r: number, green: boolean) {
    const g = ctx.createRadialGradient(p.x, p.z, 0, p.x, p.z, r);
    for (let i = 0; i <= 16; i++) {
      const d = i / 16;
      const level = Math.round(255 * Math.pow(1 - d * d, 3));
      g.addColorStop(d, green ? 'rgb(0,' + level + ',0)' : 'rgb(0,0,' + level + ')');
    }
    ctx.fillStyle = g;
    ctx.fillRect(p.x - r, p.z - r, 2 * r, 2 * r);
  }
  lamps.forEach(p => pool(p, 2.1, true));
  for (const g of layout.gaps)
    if (exteriorSide(layout, g)) pool(g, Math.min(5, g.width + 2.1), false);
  const map = new THREE.CanvasTexture(grid);
  map.flipY = false;
  map.generateMipmaps = false;
  map.minFilter = THREE.LinearFilter;
  return map;
}

const shading = /* glsl */ `
  vec3 n = inverseTransformDirection(nonPerturbedNormal, viewMatrix);
  vec2 plan = floorWorld.xz * vec2(1.,-1.);
  vec2 lookup = (plan - floorExtent.xy) * floorExtent.z;
  vec3 fields = texture2D(floorField, lookup).rgb;
  float across = texture2D(floorField, lookup + vec2(n.x,-n.z) * 0.17 * floorExtent.z).r;
  float h = max(0.,floorWorld.y);
  float top = max(0.,floorExtent.w-h);
  float edge = min(h,top);
  float wall = 1.0 - abs(n.y);
  // Contact at floor, skirting and soffit. Use the geometric normal to keep the
  // broad bands smooth when plaster and textile normal maps are sampled.
  float proximity = mix(fields.r, across, wall);
  float occ = 1.0 - proximity * mix(.78,.72,wall);
  occ *= 1.0 - wall * (.29*exp(-4.0*edge)+.34*exp(-27.*edge));
  float bounce = 0.60 + .40 * smoothstep(-.24, 1.5, h);
  float pool = pow(fields.g, 3.9*exp(-.87*top)+.45);
  float light = mix(.20*fields.g,4.4*pool,wall) * smoothstep(.13,.7,top) * exp(-.65*abs(top-.74));
  vec3 warm = vec3(1.0,.77,.57);
  vec3 sky = vec3(.74, .88, 1.0);
  vec3 ambient = bounce * (vec3(1.) + warm * light + sky * fields.b*1.65);
  reflectedLight.indirectDiffuse *= ambient * occ;
  reflectedLight.indirectSpecular *= min(ambient,vec3(1.4)) * occ;
  reflectedLight.directDiffuse *= (.70+.30*occ);
  reflectedLight.directSpecular *= (.80+.20*occ);
`;

export function illuminate(scene: THREE.Scene, layout: Layout, renderer: THREE.WebGLRenderer) {
  const { lamps, min, size } = lightPlan(layout);
  const atlas = bake(layout, lamps, min, size);
  const area = new THREE.Vector4(min.x, min.y, 1 / size, layout.ceiling);
  function finish(material: THREE.Material) {
    if (!(material instanceof THREE.MeshStandardMaterial)) return;
    material.onBeforeCompile = shader => {
      shader.uniforms.floorExtent = { value: area };
      shader.uniforms.floorField = { value: atlas };
      shader.vertexShader =
        'varying vec3 floorWorld;\n' +
        shader.vertexShader.replace(
          '#include <project_vertex>',
          `#include <project_vertex>
        vec4 localPoint = vec4(transformed,1.0);
        #ifdef USE_INSTANCING
          localPoint=instanceMatrix*localPoint;
        #endif
        floorWorld = (modelMatrix * localPoint).xyz;`
        );
      shader.fragmentShader =
        `
        varying vec3 floorWorld;
        uniform vec4 floorExtent;
        uniform sampler2D floorField;
      ` +
        shader.fragmentShader.replace(
          '#include <aomap_fragment>',
          '#include <aomap_fragment>\n' + shading
        );
    };
  }
  // A small filtered probe supplies grazing reflections on stone and brass.
  // Older mobile GPUs can run the ordinary direct-light path without HDR.
  const hdr =
    renderer.extensions.has('EXT_color_buffer_float') ||
    renderer.extensions.has('EXT_color_buffer_half_float');
  let probe: THREE.WebGLRenderTarget | undefined;
  if (hdr) {
    const room = new RoomEnvironment();
    const specular = new THREE.PMREMGenerator(renderer);
    probe = specular.fromScene(room, 0, 0.1, 100, { size: 64 });
    scene.environment = probe.texture;
    scene.environmentIntensity = 0.24;
    room.dispose();
    specular.dispose();
  }
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.03;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.shadowMap.autoUpdate = false;
  renderer.shadowMap.needsUpdate = true;
  // Only an existing exterior window can admit a beam. Aim the key through
  // the largest one and let the wall meshes clip the light geometrically.
  let sun: THREE.Vector3 | undefined,
    areaLit = 0;
  for (const g of layout.gaps) {
    const interior = exteriorSide(layout, g);
    if (!interior) continue;
    const span = g.width * (g.top - g.sill);
    if (span <= areaLit) continue;
    const a = g.angle - (interior * Math.PI) / 2 + 0.42;
    sun = new THREE.Vector3(Math.cos(a), 0.76, -Math.sin(a));
    areaLit = span;
  }
  const fill = new THREE.HemisphereLight(0xfffaf4, 0xf0c197, 0.46);
  const key = new THREE.DirectionalLight(sun ? 0xfff2d8 : 0xfffdfa, sun ? 4.65 : 1.06);
  if (sun) {
    fill.intensity = 0.94;
    renderer.toneMappingExposure = 0.85;
  }
  if (!hdr) fill.intensity += 0.74;
  key.target.position.set(min.x + size / 2, 0, -min.y - size / 2);
  key.position
    .copy((sun ?? new THREE.Vector3(-0.48, 2.4, 0.32)).normalize().multiplyScalar(size * 2))
    .add(key.target.position);
  key.castShadow = true;
  const shadow = key.shadow;
  const radius = size * 0.735 + layout.ceiling * 0.5;
  const res =
    renderer.capabilities.maxTextureSize >= 2048 && sun && matchMedia('(pointer:fine)').matches
      ? 2048
      : 1024;
  shadow.mapSize.set(res, res);
  Object.assign(shadow.camera, {
    left: -radius,
    right: radius,
    bottom: -radius,
    top: radius,
    near: 0.05,
    far: size * 4 + layout.ceiling,
  });
  shadow.camera.updateProjectionMatrix();
  shadow.normalBias = 0.009;
  shadow.bias = -0.00022;
  shadow.radius = 2.5;
  scene.add(fill, key, key.target);
  return {
    finish,
    lamps,
    hdr,
    daylight: !!sun,
    dispose() {
      scene.environment = null;
      probe?.dispose();
      atlas.dispose();
      shadow.dispose();
    },
  };
}
