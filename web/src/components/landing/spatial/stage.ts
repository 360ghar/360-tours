import { watchMedia } from '@/lib/mediaPreference';
import * as T from 'three';
import { apartment } from './miniature';

export function mount(
  canvas: HTMLCanvasElement,
  image: string | undefined,
  indicator: HTMLElement | null,
  unavailable: () => void,
  onReady: () => void,
  roomLinks?: HTMLElement | null
) {
  const model = !image;
  const scene = new T.Scene();
  const renderer = new T.WebGLRenderer({
    canvas,
    alpha: true,
    antialias: true,
    powerPreference: 'low-power',
  });
  const camera = model
    ? new T.OrthographicCamera(-8, 8, 8, -8, 0.01, 95)
    : new T.PerspectiveCamera(70, 1, 0.04, 22);
  const spin = model ? apartment(scene, renderer) : null;
  const pins = Array.from(roomLinks?.querySelectorAll<HTMLAnchorElement>('a[data-room]') ?? []).map(
    link => ({ link, point: spin?.getObjectByName(link.dataset.room ?? '') })
  );
  const projected = new T.Vector3();
  let startAt = 0;
  let lastFrame = 0;
  let elevation = 0;
  let heading = 0;
  let gone = false,
    ready = model,
    onScreen = true,
    schedule = 0,
    yaw = 0,
    tilt = 0,
    scroll = 0,
    overhead = false;
  let drag: number[] | null = null;

  if (image) {
    const texture = new T.TextureLoader().load(
      image,
      () => {
        ready = true;
        invalidate();
      },
      undefined,
      () => {
        if (!gone) unavailable();
      }
    );
    texture.colorSpace = T.SRGBColorSpace;
    const sphere = new T.SphereGeometry(10, 80, 48);
    sphere.scale(-1, 1, 1);
    const pano = new T.Mesh(sphere, new T.MeshBasicMaterial({ map: texture }));
    pano.rotation.y = -Math.PI / 2;
    scene.add(pano);
  }
  const media = window.matchMedia('(prefers-reduced-motion: reduce)');
  function frame() {
    schedule = 0;
    if (!onScreen || gone || !ready) return;
    if (!startAt) startAt = performance.now();
    const progress = media.matches || drag ? 1 : Math.min(1, (performance.now() - startAt) / 1100);
    const ease = (1 - progress) ** 3;
    if (progress < 1) invalidate();
    // Ease between user-selected viewpoints, then stop drawing until another interaction.
    const now = performance.now();
    const dt = Math.max(1, Math.min(125, now - lastFrame));
    lastFrame = now;
    const blend = media.matches || drag ? 1 : 1 - Math.exp(-dt / 105);
    const target = overhead ? 1 : 0;
    elevation += (target - elevation) * blend;
    heading += (yaw - heading) * blend;
    if (Math.abs(elevation - target) < 0.001) elevation = target;
    if (Math.abs(heading - yaw) < 0.001) heading = yaw;
    if (heading !== yaw || elevation !== target) invalidate();
    if (spin) {
      spin.rotation.y = heading + (1 - elevation) * (0.55 + 0.28 * scroll - 0.32 * ease);
      const side = Math.min(1.43, Math.max(0.4, 0.775 + tilt + scroll * 0.14));
      const angle = side + (1.57 - side) * elevation;
      // Leave room for the controls even when a rotated plan fills the diagonal.
      const zoom = 1 - 0.14 * elevation;
      if (camera.zoom !== zoom) {
        camera.zoom = zoom;
        camera.updateProjectionMatrix();
      }
      camera.position.set(0, 22 * Math.sin(angle), 22 * Math.cos(angle));
      camera.lookAt(0, 0, 0);
    } else {
      // Portrait crops the sides of the panorama. Keep the sofa and table in view.
      const portrait =
        image?.includes('showcase') && camera instanceof T.PerspectiveCamera
          ? Math.max(0, Math.min(1, (1 - camera.aspect) * 2))
          : 0;
      const start = image?.includes('showcase') ? -0.42 + 0.3 * portrait : -0.33;
      const a = heading + start + 0.28 * scroll - 0.075 * ease;
      const b = tilt - 0.12 - 0.17 * portrait;
      camera.lookAt(Math.sin(a) * Math.cos(b), Math.sin(b), -Math.cos(a) * Math.cos(b));
    }
    if (indicator) indicator.style.transform = 'rotate(' + (heading + scroll * 0.28) + 'rad)';
    renderer.render(scene, camera);
    // Project with the camera and world matrices of the frame just drawn.
    // The overlay uses the canvas' CSS box, independent of pixel density.
    for (const { link, point } of pins) {
      if (!point) continue;
      projected.setFromMatrixPosition(point.matrixWorld).project(camera);
      link.style.left = (1 + projected.x) * 50 + '%';
      link.style.top = (1 - projected.y) * 50 + '%';
    }
    if (!canvas.dataset.ready) {
      canvas.style.opacity = '1';
      canvas.dataset.ready = 'true';
      onReady();
    }
  }
  function invalidate() {
    if (!gone && onScreen && !schedule) schedule = requestAnimationFrame(frame);
  }
  function resize() {
    const w = canvas.clientWidth,
      h = canvas.clientHeight;
    if (!w || !h) return;
    renderer.setPixelRatio(Math.min(devicePixelRatio, model ? 1.75 : 1.5));
    renderer.setSize(w, h, false);
    const ratio = w / h;
    if (camera instanceof T.OrthographicCamera) {
      const y = Math.max(7.1, 7.6 / ratio);
      camera.left = -y * ratio;
      camera.right = y * ratio;
      camera.top = y;
      camera.bottom = -y;
    } else {
      camera.aspect = ratio;
      camera.fov = ratio < 1 ? 87 : 66;
    }
    camera.updateProjectionMatrix();
    invalidate();
  }
  function watch() {
    if (!onScreen) return;
    const next = media.matches
      ? 0
      : Math.min(1, Math.max(0, -canvas.getBoundingClientRect().top / innerHeight));
    if (next !== scroll) {
      scroll = next;
      invalidate();
    }
  }
  const io = new IntersectionObserver(entries => {
    onScreen = entries[0].isIntersecting;
    if (onScreen) {
      watch();
      invalidate();
    }
  });
  io.observe(canvas);
  const ro = new ResizeObserver(resize);
  ro.observe(canvas);
  const start = (e: PointerEvent) => {
    if (e.isPrimary) {
      yaw = heading;
      drag = [e.clientX, e.clientY, yaw, tilt];
      canvas.setPointerCapture(e.pointerId);
    }
  };
  const move = (e: PointerEvent) => {
    if (!drag || !e.isPrimary) return;
    yaw = drag[2] + ((model ? 1 : -1) * (e.clientX - drag[0]) * 3) / canvas.clientWidth;
    tilt = Math.max(-0.55, Math.min(0.55, drag[3] + (e.clientY - drag[1]) * 0.003));
    invalidate();
  };
  const end = () => {
    drag = null;
  };
  const key = (e: KeyboardEvent) => {
    if (['ArrowRight', 'ArrowLeft'].includes(e.key)) {
      e.preventDefault();
      turn(e.key === 'ArrowLeft' ? -1 : 1);
    }
  };
  function turn(n: number) {
    yaw += (n * Math.PI) / 6;
    invalidate();
  }
  canvas.addEventListener('webglcontextlost', unavailable);
  canvas.addEventListener('keydown', key);
  canvas.addEventListener('pointerdown', start);
  canvas.addEventListener('pointermove', move);
  canvas.addEventListener('lostpointercapture', end);
  window.addEventListener('scroll', watch, { passive: true });
  const stopWatchingMotion = watchMedia(media, watch);
  resize();
  watch();
  return {
    turn,
    top: (enabled: boolean) => {
      overhead = enabled;
      invalidate();
    },
    destroy() {
      gone = true;
      ro.disconnect();
      io.disconnect();
      cancelAnimationFrame(schedule);
      window.removeEventListener('scroll', watch);
      stopWatchingMotion();
      delete canvas.dataset.ready;
      canvas.removeEventListener('webglcontextlost', unavailable);
      canvas.removeEventListener('keydown', key);
      canvas.removeEventListener('pointerdown', start);
      canvas.removeEventListener('pointermove', move);
      canvas.removeEventListener('lostpointercapture', end);
      const owned = new Set<{ dispose: () => void }>();
      scene.traverse(o => {
        if (o instanceof T.DirectionalLight) o.shadow?.dispose();
        if (o instanceof T.InstancedMesh) o.dispose();
        if (!(o instanceof T.Mesh)) return;
        owned.add(o.geometry);
        [o.material].flat().forEach(m => {
          owned.add(m);
          if (m.map) owned.add(m.map);
        });
      });
      owned.forEach(x => x.dispose());
      renderer.dispose();
    },
  };
}
