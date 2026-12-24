import { Vector3, type Box3, type PerspectiveCamera } from 'three';
import type { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import type { PublicScene } from '@/types';
import type { World } from './WorldLayer';

export type Entry = Pick<PublicScene, 'position_m' | 'heading_deg'>;
export type ScanScene = Pick<PublicScene, 'position_m' | 'room_key' | 'provenance' | 'heading_deg'>;
export function scanEntry(worlds: World[], scenes: ScanScene[]): Entry | undefined {
  const scans = worlds.filter(w => w.kind === 'splat' && w.provenance === 'video_capture');
  const entries = scenes.filter(
    s =>
      s.room_key === 'frame-0' &&
      s.position_m?.estimated !== false &&
      (s.provenance === 'video_keyframe' || s.provenance === 'ai_generated')
  );
  return scans.length === 1 && !scans[0].transform_4x4 && entries.length === 1
    ? entries[0]
    : undefined;
}

// Camera positions in video panoramas are reflected once across Z for the plan.
// Range geometry and the SOG itself are in the original right-handed camera frame.
export function startPoint(bounds: Box3, entry?: Entry) {
  const p = entry?.position_m;
  const start = p && new Vector3(p.x, p.y, -p.z);
  return start && bounds.containsPoint(start) ? start : bounds.getCenter(new Vector3());
}

export function scanControls(
  canvas: HTMLCanvasElement,
  camera: PerspectiveCamera,
  orbit: OrbitControls,
  box: Box3,
  signal: AbortSignal,
  entry?: Entry
) {
  const keys = new Set<string>();
  const held = new Map<number, string>();
  const velocity = new Vector3();
  let yaw = 0,
    pitch = 0;
  let pointer: number | undefined;
  let x = 0,
    y = 0;
  let last = 0;
  const options = { signal };
  const enabled = () => !orbit.enabled;
  const look = () => camera.rotation.set(pitch, -yaw, 0, 'YXZ');
  function stop() {
    keys.clear();
    held.clear();
    pointer = undefined;
  }
  function switchMode(active: boolean) {
    stop();
    last = 0;
    orbit.enabled = !active;
    if (!active) {
      orbit.reset();
      return;
    }
    camera.position.copy(startPoint(box, entry));
    yaw = ((entry?.heading_deg ?? 0) * Math.PI) / 180;
    pitch = 0;
    look();
    canvas.focus({ preventScroll: true });
  }
  canvas.tabIndex = 0;
  canvas.setAttribute('aria-label', '3D capture. Drag to look around.');
  orbit.saveState();
  canvas.addEventListener(
    'pointerdown',
    e => {
      if (!enabled() || pointer != null) return;
      canvas.setPointerCapture(e.pointerId);
      pointer = e.pointerId;
      x = e.clientX;
      y = e.clientY;
    },
    options
  );
  canvas.addEventListener(
    'pointermove',
    e => {
      if (!enabled() || pointer !== e.pointerId) return;
      yaw -= (e.clientX - x) * 0.005;
      pitch = Math.min(1.52, Math.max(-1.52, pitch + (e.clientY - y) * 0.005));
      x = e.clientX;
      y = e.clientY;
      look();
    },
    options
  );
  canvas.addEventListener(
    'lostpointercapture',
    e => {
      if (e.pointerId === pointer) pointer = undefined;
    },
    options
  );
  window.addEventListener(
    'keydown',
    e => {
      if (
        !enabled() ||
        e.defaultPrevented ||
        e.metaKey ||
        e.ctrlKey ||
        e.altKey ||
        (e.target instanceof HTMLElement &&
          e.target.closest('input,select,textarea,[contenteditable=true]')) ||
        ![
          'KeyW',
          'KeyA',
          'KeyS',
          'KeyD',
          'ArrowLeft',
          'ArrowRight',
          'ArrowDown',
          'ArrowUp',
        ].includes(e.code)
      )
        return;
      e.preventDefault();
      keys.add(e.code);
    },
    options
  );
  window.addEventListener('keyup', e => keys.delete(e.code), options);
  window.addEventListener('blur', stop, options);
  document.addEventListener('visibilitychange', stop, options);
  return {
    switchMode,
    hold(id: number, key?: string) {
      if (key) held.set(id, key);
      else held.delete(id);
    },
    step(time: number) {
      if (!enabled()) return;
      const dt = last ? Math.min(0.08, (time - last) / 1000) : 0;
      last = time;
      if (!keys.size && !held.size) return;
      const down = (...codes: string[]) =>
        Number(codes.some(c => keys.has(c) || Array.from(held.values()).includes(c)));
      yaw += (down('ArrowRight') - down('ArrowLeft')) * dt * 1.7;
      look();
      const side = down('KeyD') - down('KeyA'),
        ahead = down('KeyW', 'ArrowUp') - down('KeyS', 'ArrowDown');
      velocity
        .set(
          Math.cos(yaw) * side + Math.sin(yaw) * ahead,
          0,
          Math.sin(yaw) * side - Math.cos(yaw) * ahead
        )
        .normalize();
      camera.position.addScaledVector(velocity, dt * 1.6).clamp(box.min, box.max);
    },
  };
}
