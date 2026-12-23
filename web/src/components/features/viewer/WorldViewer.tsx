import { getMedia } from '@/lib/previewMedia';
import { useEffect, useRef, useState } from 'react';
import {
  Box3,
  HemisphereLight,
  LoadingManager,
  Matrix4,
  Mesh,
  Object3D,
  PerspectiveCamera,
  Scene,
  Texture,
  Vector3,
  WebGLRenderer,
} from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import type { World } from './WorldLayer';
function disposeModel(model: Object3D) {
  model.traverse(child => {
    if (!(child instanceof Mesh)) return;
    child.geometry.dispose();
    for (const material of [child.material].flat()) {
      for (const value of Object.values(material)) if (value instanceof Texture) value.dispose();
      material.dispose();
    }
  });
}
async function openModel(world: World, renderer: WebGLRenderer, scene: Scene, signal: AbortSignal) {
  const response = await getMedia(world.url!, signal);
  if (!response.ok) throw Error('Model unavailable');
  const bytes = await response.arrayBuffer();
  signal.throwIfAborted();
  const values = world.transform_4x4;
  if (values && (values.length !== 16 || !values.every(Number.isFinite)))
    throw Error('Invalid transform');
  const transform = values ? new Matrix4().fromArray(values).transpose() : new Matrix4();
  if (world.format === 'glb') {
    const [{ GLTFLoader }, { DRACOLoader }] = await Promise.all([
      import('three/addons/loaders/GLTFLoader.js'),
      import('three/addons/loaders/DRACOLoader.js'),
    ]);
    signal.throwIfAborted();
    const draco = new DRACOLoader();
    try {
      // The release grants access to one self-contained GLB. Never fetch arbitrary sidecars.
      const manager = new LoadingManager().setURLModifier(url => {
        if (!url.startsWith('blob:') && !url.startsWith('data:')) throw Error('External resource');
        return url;
      });
      const result = await new GLTFLoader(manager).setDRACOLoader(draco).parseAsync(bytes, '');
      const object = result.scene;
      object.applyMatrix4(transform);
      scene.add(object);
      return { box: new Box3().setFromObject(object), dispose: () => disposeModel(object) };
    } finally {
      draco.dispose();
    }
  }
  const { SparkRenderer, SplatMesh, SplatFileType } = await import('@sparkjsdev/spark');
  signal.throwIfAborted();
  const fileType = { sog: SplatFileType.PCSOGSZIP, spz: SplatFileType.SPZ, rad: SplatFileType.RAD }[
    world.format
  ];
  const splats = new SplatMesh({ fileBytes: bytes, fileType });
  try {
    await splats.initialized;
    signal.throwIfAborted();
    const box = splats.getBoundingBox(true).applyMatrix4(transform);
    splats.applyMatrix4(transform);
    const spark = new SparkRenderer({ renderer });
    scene.add(spark, splats);
    return {
      box,
      dispose: () => {
        splats.dispose();
        spark.dispose();
      },
    };
  } catch (error) {
    splats.dispose();
    throw error;
  }
}
export default function WorldViewer({ world }: { world: World }) {
  const container = useRef<HTMLDivElement>(null);
  const [state, setState] = useState<'loading' | 'failed' | 'ready'>('loading');
  const [attempt, retry] = useState(0);
  useEffect(() => {
    const root = container.current!;
    const cancel = new AbortController();
    const scene = new Scene();
    const camera = new PerspectiveCamera(55, 1, 0.01, 10000);
    let renderer: WebGLRenderer | undefined,
      controls: OrbitControls | undefined,
      observer: ResizeObserver | undefined;
    let release: (() => void) | undefined;
    async function load() {
      renderer = new WebGLRenderer({ antialias: world.format === 'glb', alpha: true });
      renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
      root.append(renderer.domElement);
      renderer.domElement.addEventListener('webglcontextlost', () => setState('failed'), {
        signal: cancel.signal,
      });
      scene.add(new HemisphereLight(0xffffff, 0xb9bec6, 2.4));
      const model = await openModel(world, renderer, scene, cancel.signal);
      if (cancel.signal.aborted) {
        model.dispose();
        return;
      }
      release = model.dispose;
      const radius = model.box.getSize(new Vector3()).length() / 2;
      if (!Number.isFinite(radius) || !radius) throw Error('Empty model');
      const center = model.box.getCenter(new Vector3());
      camera.position.copy(center).add(new Vector3(1, 1, 1.7).multiplyScalar(radius));
      controls = new OrbitControls(camera, renderer.domElement);
      controls.target.copy(center);
      controls.maxDistance = radius * 10;
      controls.update();
      const resize = () => {
        const width = Math.max(root.clientWidth, 1),
          height = Math.max(root.clientHeight, 1);
        renderer!.setSize(width, height);
        camera.aspect = width / height;
        camera.updateProjectionMatrix();
      };
      observer = new ResizeObserver(resize);
      observer.observe(root);
      resize();
      renderer.setAnimationLoop(() => {
        renderer?.render(scene, camera);
      });
      setState('ready');
    }
    load().catch(() => {
      if (!cancel.signal.aborted) setState('failed');
    });
    return () => {
      cancel.abort();
      observer?.disconnect();
      renderer?.setAnimationLoop(null);
      controls?.dispose();
      release?.();
      renderer?.dispose();
      renderer?.domElement.remove();
    };
  }, [world, attempt]);
  return (
    <>
      <div className="size-full" ref={container} />
      {state !== 'ready' && (
        <div role="status" className="absolute inset-0 grid place-content-center">
          {state === 'failed' ? (
            <button
              onClick={() => {
                setState('loading');
                retry(n => n + 1);
              }}
            >
              Model unavailable. Retry
            </button>
          ) : (
            'Loading model…'
          )}
        </div>
      )}
    </>
  );
}
