import {
  Box3,
  BufferGeometry,
  Color,
  DirectionalLight,
  Fog,
  Float32BufferAttribute,
  LineBasicMaterial,
  LineSegments,
  Mesh,
  MeshStandardMaterial,
  Object3D,
  PCFShadowMap,
  PlaneGeometry,
  Scene,
  Vector3,
  WebGLRenderer,
} from 'three';
import type { buildingPosition } from './buildingPosition';

type Building = NonNullable<ReturnType<typeof buildingPosition>>;

// Fit the same metric box to both the horizontal and vertical field of view.
// Allow space at the top for the floor and exterior controls on a phone.
export function buildingDistance(box: Box3, aspect: number, fov: number) {
  const radius = box.getSize(new Vector3()).length() / 2;
  const tan = Math.tan((fov * Math.PI) / 360);
  return (radius * 1.12) / Math.sin(Math.atan(tan * Math.min(1, Math.max(0.25, aspect))));
}

export function lightBuilding(
  object: Object3D,
  scene: Scene,
  renderer: WebGLRenderer,
  { storey, box }: Building
) {
  const centre = box.getCenter(new Vector3());
  const extent = box.getSize(new Vector3()).length();
  // Keep the model schematic. Use the actual outline and floor count to
  // distinguish storeys without inventing façades, windows or neighbouring uses.
  const points: number[] = [];
  const floors = Math.round(storey.height_m / storey.level_m);
  const ring = storey.footprint;
  object.traverse(child => {
    if (!(child instanceof Mesh) || child.renderOrder > 0) return;
    const shape = child.geometry;
    if (!shape.boundingBox) shape.computeBoundingBox();
    // The adjacent road strips sit only 15 mm above ground. Offsetting their
    // faces can move them below the plane when the view is almost horizontal.
    if (shape.boundingBox && shape.boundingBox.max.y === shape.boundingBox.min.y) {
      child.receiveShadow = true;
      return;
    }
    child.castShadow = true;
    child.receiveShadow = true;
    for (const m of [child.material].flat()) {
      m.polygonOffset = true;
      m.polygonOffsetFactor = 1;
      m.polygonOffsetUnits = 1;
    }
  });
  if (floors <= 200) {
    for (let i = 0; i <= floors; i++) {
      const y = i * storey.level_m;
      ring.forEach(([x, z], j) => {
        const [u, v] = ring[(j + 1) % ring.length];
        points.push(x, y, z, u, y, v);
        if (i === 0) points.push(x, 0, z, x, storey.height_m, z);
      });
    }
    const edges = new BufferGeometry();
    edges.setAttribute('position', new Float32BufferAttribute(points, 3));
    object.add(
      new LineSegments(
        edges,
        new LineBasicMaterial({
          color: 0x274956,
          transparent: true,
          opacity: 0.42,
          depthWrite: false,
        })
      )
    );
  }

  const sky = new Color(0xd3dee2);
  scene.background = sky;
  scene.fog = new Fog(sky, extent * 2.4, extent * 6.5);
  const ground = new Mesh(
    new PlaneGeometry(extent * 18, extent * 18),
    new MeshStandardMaterial({ color: 0xb7c8c0, roughness: 1 })
  );
  ground.rotation.x = -Math.PI / 2;
  ground.position.set(centre.x, -0.035, centre.z);
  ground.receiveShadow = true;
  object.add(ground);

  const sun = new DirectionalLight(0xfff0d4, 1.65);
  sun.target.position.copy(centre);
  sun.position.copy(centre).addScaledVector(new Vector3(-1, 2, 1.25), extent);
  sun.castShadow = true;
  const shadow = sun.shadow;
  shadow.mapSize.setScalar(1024);
  const r = extent * 1.6;
  Object.assign(shadow.camera, { left: -r, right: r, bottom: -r, top: r, far: extent * 5 });
  shadow.camera.updateProjectionMatrix();
  shadow.bias = -0.00035;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = PCFShadowMap;
  renderer.shadowMap.autoUpdate = false;
  renderer.shadowMap.needsUpdate = true;
  object.add(sun, sun.target);
  return () => sun.dispose();
}
