import type { Viewer } from '@photo-sphere-viewer/core';
import { viewerPositionToDegrees } from '@/utils/coordinates';

// PSV v5 pans on mouse/touch start and has no marker drop event. Take over
// gestures starting on editable markers only. Leave the original position
// intact until the server acknowledges a move.
export function listenForMarkerDrag(
  container: HTMLElement,
  viewer: Viewer,
  onMove: (id: string, position: { yaw: number; pitch: number }) => void,
  onTap: (id: string) => void
) {
  let active: { marker: HTMLElement; id: string; start: PointerEvent; moved: boolean } | undefined;
  function down(event: PointerEvent) {
    if (active || event.button !== 0 || !event.isPrimary) return;
    const marker =
      event.target instanceof Element
        ? event.target.closest<HTMLElement>('[data-marker-id]')
        : null;
    const id = marker?.dataset.markerId;
    if (!marker || !id) return;
    marker.setPointerCapture(event.pointerId);
    active = { marker, id, start: event, moved: false };
  }
  function blockPan(event: Event) {
    if (active) {
      event.stopPropagation();
      if (event.cancelable) event.preventDefault();
    }
  }
  function blockPluginClick(event: MouseEvent) {
    // Pointer taps are dispatched on pointerup. Do not also deliver their
    // synthetic click to the marker plugin. Leave keyboard actions alone.
    if (event.detail && event.target instanceof Element && event.target.closest('[data-marker-id]')) {
      event.stopPropagation();
      event.preventDefault();
    }
  }
  function move(event: PointerEvent) {
    if (!active || active.start.pointerId !== event.pointerId) return;
    const dx = event.clientX - active.start.clientX;
    const dy = event.clientY - active.start.clientY;
    if (!active.moved && Math.hypot(dx, dy) < 5) return;
    active.moved = true;
    active.marker.style.translate = `${dx}px ${dy}px`;
  }
  function cancel() {
    if (active) active.marker.style.translate = '';
    active = undefined;
  }
  function finish(event: PointerEvent) {
    if (!active || active.start.pointerId !== event.pointerId) return;
    const { id, moved } = active;
    cancel();
    if (event.type !== 'pointerup') return;
    if (!moved) return onTap(id);
    const rect = viewer.container.getBoundingClientRect();
    const x = event.clientX - rect.left;
    const y = event.clientY - rect.top;
    if (x < 0 || y < 0 || x >= rect.width || y >= rect.height) return;
    const point = viewer.dataHelper.viewerCoordsToSphericalCoords({ x, y });
    if (point) onMove(id, viewerPositionToDegrees(point));
  }
  container.addEventListener('click', blockPluginClick, true);
  container.addEventListener('pointerdown', down, true);
  container.addEventListener('touchstart', blockPan, { capture: true, passive: false });
  container.addEventListener('mousedown', blockPan, true);
  container.addEventListener('pointermove', move, true);
  container.addEventListener('pointerup', finish, true);
  container.addEventListener('pointercancel', finish, true);
  container.addEventListener('lostpointercapture', finish, true);
  return () => {
    container.removeEventListener('click', blockPluginClick, true);
    container.removeEventListener('pointerdown', down, true);
    container.removeEventListener('touchstart', blockPan, true);
    container.removeEventListener('mousedown', blockPan, true);
    container.removeEventListener('pointermove', move, true);
    container.removeEventListener('pointerup', finish, true);
    container.removeEventListener('pointercancel', finish, true);
    container.removeEventListener('lostpointercapture', finish, true);
    cancel();
  };
}
