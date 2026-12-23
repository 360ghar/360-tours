import type { PaintMap } from './FloorMap';
import * as THREE from 'three';
import {
  bounds,
  canSwing,
  distance,
  doorSlab,
  free,
  itemBox,
  move,
  near,
  inside,
  offset,
  placementError,
  prepare,
  radians,
  roomAt,
  spawn,
  type Furniture,
  type Point,
  type WalkPlan,
  type Room,
} from './layout';
import { makeModel } from './model';

export type DoorHint = 'Open door' | 'Close door' | null;
interface Actions {
  room: (id: string) => void;
  select: (id: string) => void;
  change: (item: Furniture) => void;
  note: (message: string) => void;
  hint: (hint: DoorHint) => void;
  paint: PaintMap;
  fail: () => void;
}
export function createEngine(host: HTMLDivElement, plan: WalkPlan, actions: Actions) {
  const layout = prepare(plan);
  const scene = new THREE.Scene();
  const renderer = new THREE.WebGLRenderer({
    antialias: true,
    alpha: false,
    powerPreference: 'low-power',
  });
  const canvas = renderer.domElement;
  canvas.style.cssText = 'width:100%;height:100%;display:block;touch-action:none;cursor:grab';
  canvas.tabIndex = 0;
  canvas.setAttribute(
    'aria-label',
    'Plan walkthrough. Drag to look around, use WASD or arrow keys to walk and E to operate a door.'
  );
  host.appendChild(canvas);
  const camera = new THREE.PerspectiveCamera(70, 1, 0.035, 350);
  const overhead = new THREE.OrthographicCamera(-1, 1, 1, -1, 0.01, 120);
  const model = makeModel(scene, layout);
  const doors = layout.doors.map((gap, index) => ({
    gap,
    node: model.doors[index],
    angle: 0,
    target: 0,
  }));
  const unit = new THREE.BoxGeometry();
  const marker = new THREE.LineSegments(
    new THREE.EdgesGeometry(unit),
    new THREE.LineBasicMaterial({ color: 0xff652a })
  );
  unit.dispose();
  marker.material.depthTest = false;
  marker.renderOrder = 100;
  marker.visible = false;
  scene.add(marker);
  const facing = new THREE.ArrowHelper(
    new THREE.Vector3(0, 0, -1),
    new THREE.Vector3(),
    0.75,
    0xff6228,
    0.2,
    0.16
  );
  facing.visible = false;
  scene.add(facing);
  let furniture: Furniture[] = [];
  const nodes = new Map<string, THREE.Group>();
  let editing = false,
    chosen = '',
    room = layout.rooms[0],
    pitch = -0.12,
    yaw = 0;
  let player: Point | undefined, activeDoor: (typeof doors)[number] | undefined;
  let lastHint: DoorHint = null;
  const keys = new Set<string>();
  const held = new Set<string>();
  const taps = new Set<string>();
  const ray = new THREE.Raycaster();
  const floor = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0);
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  let drag:
    | {
        id: number;
        x: number;
        y: number;
        startX: number;
        startY: number;
        item?: Furniture;
        grab?: Point;
        pending?: Furniture;
      }
    | undefined;
  let dirty = true,
    disposed = false,
    frame = 0,
    last = 0;
  function draw() {
    dirty = true;
    if (!disposed && !frame) {
      last = performance.now();
      frame = requestAnimationFrame(tick);
    }
  }
  function blocks() {
    return [...furniture.map(itemBox), ...doors.map(d => doorSlab(d.gap, d.angle))];
  }
  function focusMap() {
    const { x, z, width, depth } = bounds(room);
    const w = host.clientWidth || 1,
      h = host.clientHeight || 1;
    const aspect = w / h;
    const height =
      (Math.max(2, depth + 0.6, (width + 0.6) / aspect) * h) / Math.max(h * 0.5, h - 154);
    overhead.left = (-aspect * height) / 2;
    overhead.right = (aspect * height) / 2;
    overhead.top = height / 2;
    overhead.bottom = -height / 2;
    overhead.position.set(x, layout.ceiling + 2, -z + height * 0.025);
    overhead.rotation.x = -Math.PI / 2;
    overhead.updateProjectionMatrix();
    draw();
  }
  function resize() {
    const w = Math.max(1, host.clientWidth),
      h = Math.max(1, host.clientHeight);
    renderer.setPixelRatio(Math.min(2, window.devicePixelRatio, Math.sqrt(2400000 / (w * h))));
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.fov = Math.min(90, 70 + Math.max(0, 1 - camera.aspect) * 34);
    camera.updateProjectionMatrix();
    focusMap();
  }
  function updateDoor() {
    let best = Infinity;
    activeDoor = undefined;
    if (player && !editing) {
      for (const door of doors) {
        const d = distance(player, door.gap);
        const facing =
          ((door.gap.x - player.x) * Math.sin(yaw) + (door.gap.z - player.z) * Math.cos(yaw)) /
          Math.max(d, 0.01);
        const score = d + (1 - facing) * 4;
        if (d <= 3.25 && score < best && (facing > 0.5 || d < 1.1)) {
          best = score;
          activeDoor = door;
        }
      }
    }
    const value = activeDoor ? (activeDoor.target === 0 ? 'Open door' : 'Close door') : null;
    if (value !== lastHint) {
      actions.hint(value);
      lastHint = value;
    }
  }
  function enter(next: Room) {
    const p = spawn(layout, next, blocks());
    if (!p && !editing) {
      actions.note('There is no free standing space in this room.');
      return;
    }
    room = next;
    actions.room(room.id);
    player = p;
    if (player) {
      const start = player;
      // Prefer a door toward the next room rather than a door to the exterior.
      const target = doors
        .filter(({ gap }) => near(gap, start, 4.5))
        .sort((a, b) => {
          const score = ({ gap }: typeof a) => distance(start, gap) + (gap.z < start.z ? 0.1 : 0);
          return score(a) - score(b);
        })[0];
      yaw = target ? Math.atan2(target.gap.x - start.x, target.gap.z - start.z) : 0;
      // Frame the room from behind the centre, without stepping into a wall, object or another room.
      const solids = blocks();
      for (let back = 0.95; back > 0.05; back -= 0.1) {
        const from = offset(start, -yaw, 0, -back);
        if (
          inside(from, room.polygon) &&
          free(layout, from, solids) &&
          (!target || distance(from, target.gap) < 3.17) &&
          distance(
            move(layout, start, { x: from.x - start.x, z: from.z - start.z }, solids),
            from
          ) < 0.01
        ) {
          player = from;
          break;
        }
      }
      pitch = -0.19;
    }
    focusMap();
    updateDoor();
  }
  function toggle(door = activeDoor) {
    if (!door || !player || editing) return;
    const d = door.gap;
    const other = [
      ...layout.barriers,
      ...furniture.map(itemBox),
      ...doors.filter(a => a !== door).map(a => doorSlab(a.gap, a.angle)),
    ];
    const side = (player.z - d.z) * Math.cos(d.angle) - (player.x - d.x) * Math.sin(d.angle);
    const away = side >= 0 ? -Math.PI / 2 : Math.PI / 2;
    const choices = door.target === 0 ? [away, -away] : [0];
    const target = choices.find(end => canSwing(d, door.angle, end, player!, other));
    if (target == null) {
      actions.note('Door blocked. Step back or move furniture out of the swing.');
      return;
    }
    door.target = target;
    actions.note(
      target === 0
        ? 'Door closed'
        : d.passable
          ? 'Door open'
          : 'Opening is too low to walk through.'
    );
    updateDoor();
    draw();
  }
  function step(dt: number) {
    let changing = false;
    for (const door of doors) {
      if (door.angle === door.target) continue;
      const delta = door.target - door.angle;
      const angle =
        door.angle + (reduced || Math.abs(delta) < dt * 3.5 ? delta : Math.sign(delta) * dt * 3.5);
      if (player && !canSwing(door.gap, door.angle, angle, player, [])) {
        door.target = door.angle;
        actions.note('Step away from the door to move it.');
        continue;
      }
      door.angle = angle;
      door.node.rotation.y = door.gap.angle + angle;
      dirty = true;
      changing = true;
    }
    if (!editing && player && (keys.size || held.size)) {
      taps.clear();
      const key = (...codes: string[]) =>
        Number(codes.some(code => keys.has(code) || held.has(code)));
      const turn = key('ArrowRight') - key('ArrowLeft');
      const forward = key('KeyW', 'ArrowUp') - key('KeyS', 'ArrowDown');
      const side = key('KeyD') - key('KeyA');
      yaw += turn * dt * 1.8;
      const speed = (dt * 1.85) / Math.max(1, Math.hypot(forward, side));
      const delta = offset({ x: 0, z: 0 }, -yaw, side * speed, forward * speed);
      player = move(layout, player, delta, blocks());
      const current = roomAt(layout, player);
      if (current && current.id !== room.id) {
        room = current;
        actions.room(room.id);
      }
      dirty = true;
      changing = true;
    }
    return changing;
  }
  function tick(now: number) {
    frame = 0;
    if (disposed) return;
    const dt = Math.min(0.17, Math.max(0, (now - last) / 1000));
    last = now;
    try {
      const changing = step(dt);
      if (dirty) {
        if (player) camera.position.set(player.x, Math.min(1.56, layout.ceiling - 0.16), -player.z);
        camera.rotation.set(pitch, -yaw, 0, 'YXZ');
        updateDoor();
        if (player && !editing)
          actions.paint(
            player,
            yaw,
            doors.map(d => d.angle + d.gap.angle)
          );
        renderer.render(scene, editing ? overhead : camera);
        dirty = false;
      }
      if (changing && !disposed) frame = requestAnimationFrame(tick);
    } catch {
      actions.fail();
    }
  }
  function mark(item?: Furniture, invalid = false) {
    marker.visible = facing.visible = !!item && editing;
    if (!item) return;
    const node = nodes.get(item.id);
    if (!node) return;
    marker.position.copy(node.position);
    marker.position.y = item.height_m / 2;
    marker.scale.set(item.width_m + 0.06, item.height_m + 0.06, item.depth_m + 0.06);
    marker.rotation.y = -item.yaw_deg * radians;
    const color = invalid ? 0xe32b2b : 0xff6024;
    marker.material.color.setHex(color);
    const dir = new THREE.Vector3(
      Math.sin(item.yaw_deg * radians),
      0,
      -Math.cos(item.yaw_deg * radians)
    );
    facing.position.set(item.x, item.height_m + 0.04, -item.z);
    facing.setDirection(dir);
    facing.setColor(color);
    facing.setLength(Math.max(0.3, item.depth_m * 0.48), 0.14, 0.13);
  }
  function sync(next: Furniture[], selected: string) {
    chosen = selected;
    if (JSON.stringify(furniture) !== JSON.stringify(next)) {
      drag = undefined;
      for (const node of nodes.values()) scene.remove(node);
      nodes.clear();
      furniture = next;
      for (const item of furniture) nodes.set(item.id, model.furnish(item));
      for (const d of doors) {
        if (
          d.angle !== 0 &&
          !canSwing(d.gap, d.angle, d.angle, { x: Infinity, z: Infinity }, next.map(itemBox))
        ) {
          d.target = d.angle = 0;
          d.node.rotation.y = d.gap.angle;
        }
      }
    }
    if (!player && !editing) enter(room);
    mark(furniture.find(f => f.id === chosen));
    draw();
  }
  function setEditing(value: boolean) {
    if (editing === value) return;
    editing = value;
    clear();
    model.overhead.visible = !editing;
    scene.background = new THREE.Color(editing ? 0x23333b : 0xd5e5f0);
    canvas.style.cursor = editing ? 'default' : 'grab';
    if (editing) focusMap();
    else if (!player || !free(layout, player, blocks())) enter(room);
    mark(furniture.find(f => f.id === chosen));
    draw();
  }
  function project(event: PointerEvent) {
    const r = canvas.getBoundingClientRect();
    ray.setFromCamera(
      new THREE.Vector2(
        ((event.clientX - r.left) * 2) / r.width - 1,
        1 - ((event.clientY - r.top) * 2) / r.height
      ),
      editing ? overhead : camera
    );
    const p = ray.ray.intersectPlane(floor, new THREE.Vector3());
    return p ? { x: p.x, z: -p.z } : undefined;
  }
  function down(event: PointerEvent) {
    if (event.button !== 0 || drag) return;
    canvas.focus({ preventScroll: true });
    canvas.setPointerCapture(event.pointerId);
    drag = {
      id: event.pointerId,
      x: event.clientX,
      y: event.clientY,
      startX: event.clientX,
      startY: event.clientY,
    };
    if (!editing) return;
    const p = project(event);
    if (!p) return;
    const item = furniture.find(f => near(itemBox(f), p, 0.015));
    actions.select(item?.id ?? '');
    if (item) {
      drag.item = item;
      drag.grab = { x: item.x - p.x, z: item.z - p.z };
    }
  }
  function pointerMove(event: PointerEvent) {
    if (!drag || drag.id !== event.pointerId) return;
    if (!editing) {
      const scale = (camera.fov * radians) / Math.max(1, canvas.clientHeight);
      yaw -= (event.clientX - drag.x) * scale;
      pitch = THREE.MathUtils.clamp(pitch + (event.clientY - drag.y) * scale, -1.36, 1.36);
      drag.x = event.clientX;
      drag.y = event.clientY;
    } else if (drag.item && drag.grab) {
      const p = project(event);
      if (!p) return;
      const pos = {
        x: Math.round((p.x + drag.grab.x) * 100) / 100,
        z: Math.round((p.z + drag.grab.z) * 100) / 100,
      };
      const next = { ...drag.item, ...pos, room_id: roomAt(layout, pos)?.id ?? '' };
      drag.pending = next;
      nodes.get(next.id)?.position.set(pos.x, 0, -pos.z);
      mark(next, !!placementError(plan, next, furniture));
    }
    draw();
  }
  function cancel() {
    if (drag?.item) {
      const item = drag.item;
      nodes.get(item.id)?.position.set(item.x, 0, -item.z);
      mark(item);
      draw();
    }
    if (drag && canvas.hasPointerCapture(drag.id)) canvas.releasePointerCapture(drag.id);
    drag = undefined;
  }
  function up(event: PointerEvent) {
    if (!drag || drag.id !== event.pointerId) return;
    const state = drag;
    cancel();
    if (state.pending) actions.change(state.pending);
    if (
      editing ||
      !player ||
      Math.hypot(event.clientX - state.startX, event.clientY - state.startY) > 6
    )
      return;
    project(event);
    const hit = ray.intersectObjects(scene.children, true)[0];
    if (!hit || hit.distance > 3.6) return;
    const d = doors.find(o => o.node === hit.object.parent);
    if (d) toggle(d);
  }
  function lost(event: PointerEvent) {
    if (drag?.id === event.pointerId) cancel();
  }
  function clear() {
    keys.clear();
    held.clear();
    taps.clear();
    cancel();
  }
  function keyDown(event: KeyboardEvent) {
    if (
      editing ||
      (event.target instanceof Element && !!event.target.closest('[role="alertdialog"]')) ||
      event.altKey ||
      event.ctrlKey ||
      event.metaKey ||
      event.target instanceof HTMLInputElement ||
      event.target instanceof HTMLSelectElement ||
      event.target instanceof HTMLTextAreaElement
    )
      return;
    if (event.code === 'KeyE') {
      if (!event.repeat) toggle();
      return;
    }
    if (
      !['KeyW', 'KeyS', 'KeyA', 'KeyD', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(
        event.code
      )
    )
      return;
    event.preventDefault();
    keys.add(event.code);
    draw();
  }
  function keyUp(e: KeyboardEvent) {
    keys.delete(e.code);
  }
  const abort = new AbortController();
  const options = { signal: abort.signal };
  canvas.addEventListener('pointerdown', down, options);
  canvas.addEventListener('pointermove', pointerMove, options);
  canvas.addEventListener('pointerup', up, options);
  canvas.addEventListener('lostpointercapture', lost, options);
  canvas.addEventListener('pointercancel', lost, options);
  canvas.addEventListener('webglcontextlost', actions.fail, options);
  window.addEventListener('keydown', keyDown, options);
  window.addEventListener('keyup', keyUp, options);
  window.addEventListener('blur', clear, options);
  document.addEventListener('visibilitychange', clear, options);
  const observer = new ResizeObserver(resize);
  observer.observe(host);
  resize();
  return {
    sync,
    setEditing,
    enter: (room: Room) => {
      clear();
      enter(room);
    },
    hold: (code: string, pressed: boolean) => {
      if (pressed) {
        held.add(code);
        taps.add(code);
      } else {
        if (taps.has(code)) step(0.075);
        held.delete(code);
        taps.delete(code);
      }
      draw();
    },
    cancelDrag: () => {
      const active = !!drag;
      clear();
      return active;
    },
    toggle: () => toggle(),
    dispose() {
      disposed = true;
      abort.abort();
      observer.disconnect();
      cancelAnimationFrame(frame);
      marker.geometry.dispose();
      marker.material.dispose();
      facing.dispose();
      model.dispose();
      renderer.dispose();
      canvas.remove();
    },
  };
}
