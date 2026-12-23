import { it, expect, vi } from 'vitest';
import type { Viewer } from '@photo-sphere-viewer/core';
import { listenForMarkerDrag } from '@/lib/markerDrag';

it('delivers one tap, discards lost capture and abandons a drag on scene change', () => {
  const container = document.createElement('div');
  const marker = container.appendChild(document.createElement('div'));
  marker.dataset.markerId = 'h';
  marker.setPointerCapture = vi.fn();
  const move = vi.fn(),
    tap = vi.fn();
  marker.addEventListener('click', tap);
  const cleanup = listenForMarkerDrag(container, {} as Viewer, move, tap);
  const send = (name: string, clientX = 0) =>
    marker.dispatchEvent(
      Object.assign(new Event(name, { bubbles: true }), {
        button: 0,
        isPrimary: true,
        pointerId: 1,
        clientX,
        clientY: 0,
      })
    );
  send('pointerdown');
  send('pointerup');
  marker.dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 1 }));
  send('lostpointercapture');
  expect(tap).toHaveBeenCalledTimes(1);
  send('pointerdown');
  send('pointermove', 7);
  send('lostpointercapture');
  send('pointerup');
  send('pointerdown');
  send('pointermove', 9);
  cleanup();
  send('pointerup');
  expect(tap).toHaveBeenCalledTimes(1);
  expect(move).not.toHaveBeenCalled();
  expect(marker.style.translate).toBe('');
});
