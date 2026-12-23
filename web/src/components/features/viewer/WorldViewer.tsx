import { buildingDistance, lightBuilding } from './buildingView';
import { buildingPosition } from './buildingPosition';
import type { PublicTour } from '@/types';
import { scanControls, scanEntry } from './scanControls';
import type { ScanScene } from './scanControls';
import { readSog } from '@/lib/readSog';
import { getMedia } from '@/lib/previewMedia';
import { useEffect, useEffectEvent, useRef, useState } from 'react';
import {
  Box3,
  HemisphereLight,
  LoadingManager,
  LineSegments,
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
    if (!(child instanceof Mesh || child instanceof LineSegments)) return;
    child.geometry.dispose();
    for (const material of [child.material].flat()) {
      for (const value of Object.values(material)) if (value instanceof Texture) value.dispose();
      material.dispose();
    }
  });
}
type LocationContext = Pick<PublicTour, 'worlds' | 'plan_models' | 'location'>;
type Building = ReturnType<typeof buildingPosition>;
type Model = { box: Box3; dispose: () => void; building?: Building };
async function openModel(
  world: World,
  renderer: WebGLRenderer,
  scene: Scene,
  signal: AbortSignal,
  preview: (model: Model) => void,
  context?: LocationContext
) {
  const response = await getMedia(world.url!, signal);
  if (!response.ok) throw Error('Model unavailable');

  signal.throwIfAborted();
  const values = world.transform_4x4;
  if (values && (values.length !== 16 || !values.every(Number.isFinite)))
    throw Error('Invalid transform');
  const transform = values ? new Matrix4().fromArray(values).transpose() : new Matrix4();
  if (world.format === 'glb') {
    const bytes = await response.arrayBuffer();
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
      const building = context && buildingPosition(object, world, context);
      const unlight = building && lightBuilding(object, scene, renderer, building);
      scene.add(object);
      return {
        building,
        box: building?.box ?? new Box3().setFromObject(object),
        dispose: () => {
          unlight?.();
          scene.remove(object);
          disposeModel(object);
        },
      };
    } finally {
      draco.dispose();
    }
  }
  const { SparkRenderer, SplatMesh, SplatFileType } = await import('@sparkjsdev/spark');
  signal.throwIfAborted();
  const fileType = { sog: SplatFileType.PCSOGSZIP, spz: SplatFileType.SPZ, rad: SplatFileType.RAD }[
    world.format
  ];
  let finished = false;
  async function decode(bytes: ArrayBuffer, partial: boolean) {
    const lod = world.format === 'sog' && !partial;
    const splats = new SplatMesh({ fileBytes: bytes, fileType, lod, nonLod: true, enableLod: lod });
    try {
      await splats.initialized;
      signal.throwIfAborted();
      const box = splats.getBoundingBox(true).applyMatrix4(transform);
      splats.applyMatrix4(transform);
      const spark = new SparkRenderer({ renderer, enableLod: lod, enableLodFetching: false });
      scene.add(spark, splats);
      return {
        box,
        dispose: () => {
          scene.remove(spark, splats);
          splats.dispose();
          spark.dispose();
        },
      };
    } catch (error) {
      splats.dispose();
      throw error;
    }
  }
  try {
    const bytes =
      world.format === 'sog'
        ? await readSog(response, signal, small => {
            void decode(small, true)
              .then(model => {
                if (finished || signal.aborted) model.dispose();
                else preview(model);
              })
              .catch(() => undefined);
          })
        : await response.arrayBuffer();
    signal.throwIfAborted();
    return await decode(bytes, false);
  } finally {
    finished = true;
  }
}
export default function WorldViewer({
  world,
  scenes,
  singleScan,
  context,
  select,
}: {
  world: World;
  scenes?: ScanScene[];
  singleScan?: boolean;
  context?: LocationContext;
  select?: (id: string) => void;
}) {
  const entry = singleScan ? scanEntry([world], scenes ?? []) : undefined;
  const explore = useRef<ReturnType<typeof scanControls> | null>(null);
  const [walking, walk] = useState(false);
  const indoor = world.kind === 'splat' && world.provenance === 'video_capture';
  const container = useRef<HTMLDivElement>(null);
  const [state, setState] = useState<'loading' | 'failed' | 'ready' | 'preview'>('loading');
  const [building, describe] = useState<Building>();
  const [attempt, retry] = useState(0);
  // The release and model have stable keys. Filtering its ready worlds
  // during a parent render must not restart a pending model download.
  const getContext = useEffectEvent(() => context);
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
      const canvas = renderer;
      const bounds = new Box3();
      function attach(model: Model) {
        const radius = model.box.getSize(new Vector3()).length() / 2;
        if (cancel.signal.aborted || !Number.isFinite(radius) || !radius) {
          model.dispose();
          throw Error('Model unavailable');
        }
        release?.();
        release = model.dispose;
        describe(model.building);
        // A preview may omit entire rooms. Keep the viewpoint but expand the
        // movement bounds to the complete capture as soon as it is decoded.
        bounds.copy(model.box);
        if (controls) {
          controls.maxDistance = radius * 10;
          return;
        }
        const center = model.box.getCenter(new Vector3());
        camera.position.copy(center).add(new Vector3(1, 1, 1.7).multiplyScalar(radius));
        controls = new OrbitControls(camera, canvas.domElement);
        controls.target.copy(center);
        controls.maxDistance = radius * 10;
        if (model.building) {
          controls.maxPolarAngle = Math.PI / 2 - 0.03;
          controls.minDistance = radius * 0.1;
          camera.near = Math.max(radius * 0.01, 0.05);
          camera.far = radius * 50;
        }
        controls.update();
        if (indoor) {
          explore.current = scanControls(
            canvas.domElement,
            camera,
            controls,
            bounds,
            cancel.signal,
            entry
          );
          walk(false);
        }
        const redraw = () => canvas.render(scene, camera);
        let lastFit: number | undefined;
        const resize = () => {
          const width = Math.max(root.clientWidth, 1),
            height = Math.max(root.clientHeight, 1);
          renderer!.setSize(width, height);
          camera.aspect = width / height;
          if (model.building && controls) {
            const fit = buildingDistance(model.box, camera.aspect, camera.fov);
            const zoom = lastFit ? controls.getDistance() / lastFit : 1;
            camera.position
              .sub(controls.target)
              .setLength(fit * zoom)
              .add(controls.target);
            controls.maxDistance = fit * 2.4;
            lastFit = fit;
            controls.update();
          }
          camera.updateProjectionMatrix();
          if (model.building) redraw();
        };
        observer = new ResizeObserver(resize);
        observer.observe(root);
        resize();
        if (model.building) {
          controls.addEventListener('change', redraw);
          cancel.signal.addEventListener(
            'abort',
            () => controls?.removeEventListener('change', redraw),
            { once: true }
          );
          return;
        }
        canvas.setAnimationLoop(time => {
          explore.current?.step(time);
          renderer?.render(scene, camera);
        });
      }
      const model = await openModel(
        world,
        renderer,
        scene,
        cancel.signal,
        partial => {
          attach(partial);
          setState('preview');
        },
        getContext()
      );
      attach(model);
      setState('ready');
    }
    load().catch(() => {
      if (!cancel.signal.aborted) {
        renderer?.setAnimationLoop(null);
        release?.();
        release = undefined;
        setState('failed');
      }
    });
    return () => {
      cancel.abort();
      explore.current = null;
      observer?.disconnect();
      renderer?.setAnimationLoop(null);
      controls?.dispose();
      release?.();
      renderer?.dispose();
      renderer?.domElement.remove();
    };
  }, [world, attempt, entry, indoor]);
  return (
    <>
      <div className="size-full" ref={container} />
      {world.kind === 'massing' && world.provenance === 'map_data' && (
        <p className="absolute bottom-3 left-3 rounded-lg bg-black/80 px-3 py-2 text-xs">
          {building?.storey.source === 'owner' ? (
            'Owner outline'
          ) : (
            <a
              className="underline"
              href="https://www.openstreetmap.org/copyright"
              target="_blank"
              rel="noreferrer"
            >
              © OpenStreetMap contributors
            </a>
          )}
          {' · Estimated building'}
        </p>
      )}
      {building && state === 'ready' && (
        <div className="absolute inset-x-3 top-3 flex flex-wrap items-center gap-2 text-xs">
          <span className="rounded-lg bg-black/80 p-2">
            Estimated · {building.storey.base_m.toFixed(1)} m above ground
            {building.unit != null && (
              <span className="block">AI visualisation — artist’s impression</span>
            )}
          </span>
          {building.unit != null && select && (
            <button
              type="button"
              className="min-h-11 rounded-lg bg-teal-100 px-3 font-medium text-teal-950"
              onClick={() => select('plan-' + building.unit)}
            >
              Walk highlighted unit
            </button>
          )}
          {building.exterior && select && (
            <button
              type="button"
              className="min-h-11 rounded-lg bg-amber-100 px-3 font-medium text-amber-950"
              onClick={() => select(building.exterior!)}
            >
              Open exterior at pin
            </button>
          )}
        </div>
      )}
      {indoor && (state === 'ready' || state === 'preview') && (
        <>
          <div className="absolute inset-x-3 top-3 flex items-start justify-between gap-2 text-sm">
            <button
              className="shrink-0 rounded-lg bg-white px-3 py-2 text-slate-900"
              onClick={() => {
                explore.current?.switchMode(!walking);
                walk(!walking);
              }}
            >
              {walking ? 'Orbit model' : 'Explore scan'}
            </button>
            {walking && (
              <p className="pointer-events-none rounded-lg bg-black/70 p-2">
                Drag to look · WASD to move · Free movement through walls
              </p>
            )}
          </div>
          {walking && (
            <div
              role="group"
              aria-label="Move through scan"
              className="absolute bottom-5 right-4 grid grid-cols-3 gap-1"
            >
              {(
                [
                  ['W', 'Forward', '↑'],
                  ['A', 'Left', '←'],
                  ['S', 'Back', '↓'],
                  ['D', 'Right', '→'],
                ] as const
              ).map(([key, name, arrow]) => (
                <button
                  className="size-11 touch-none select-none rounded-lg bg-black/75 text-xl first:col-start-2 [&:nth-child(2)]:col-start-1"
                  key={key}
                  aria-label={name}
                  onPointerDown={e => {
                    e.currentTarget.setPointerCapture(e.pointerId);
                    explore.current?.hold(e.pointerId, 'Key' + key);
                  }}
                  onPointerUp={e => explore.current?.hold(e.pointerId)}
                  onPointerCancel={e => explore.current?.hold(e.pointerId)}
                  onLostPointerCapture={e => explore.current?.hold(e.pointerId)}
                >
                  {arrow}
                </button>
              ))}
            </div>
          )}
        </>
      )}
      {state === 'preview' && (
        <div
          role="status"
          className="pointer-events-none absolute bottom-16 left-4 rounded-lg bg-black/80 p-2"
        >
          Preview · loading detail…
        </div>
      )}
      {state !== 'ready' && state !== 'preview' && (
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
