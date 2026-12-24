import {
  VirtualTourPlugin,
  type VirtualTourLink,
  type VirtualTourTransitionOptions,
} from '@photo-sphere-viewer/virtual-tour-plugin';
import '@photo-sphere-viewer/virtual-tour-plugin/index.css';
import { degreesToViewerPosition } from '@/utils/coordinates';
import { isEstimatedHotspot } from '@/utils/aiGeometry';
import type { PublicScene, Hotspot } from '@/types';

// Keep the React selection as the single source of truth. Route plugin clicks through
// the same serialized loader as keyboard, thumbnail and floor plan navigation.
export class ManualTour extends VirtualTourPlugin {
  override setCurrentNode(
    id: string,
    options?: VirtualTourTransitionOptions & { forceUpdate?: boolean },
    link?: VirtualTourLink
  ) {
    if (link?.data?.select) {
      link.data.select();
      return Promise.resolve(true);
    }
    return super.setCurrentNode(id, options);
  }
}
export function manualLinks(
  scene: PublicScene,
  scenes: PublicScene[],
  select: (h: Hotspot) => void
) {
  const destinations = new Map(scenes.filter(s => s.image_url && s.position_m).map(s => [s.id, s]));
  return scene.hotspots.flatMap(h => {
    const destination = h.target_scene_id && destinations.get(h.target_scene_id);
    if (
      !destination ||
      !h.is_active ||
      !h.position ||
      h.type !== 'navigation' ||
      destination.id === scene.id
    )
      return [];
    const label =
      (h.title || destination.title || 'Next room') + (isEstimatedHotspot(h) ? ' · Estimated' : '');
    return [
      {
        nodeId: destination.id,
        position: degreesToViewerPosition(h.position),
        data: { id: h.id, select: () => select(h) },
        arrowStyle: {
          element: () => {
            const arrow = document.createElement('button');
            arrow.type = 'button';
            arrow.className =
              'rounded-full bg-black/80 text-sm text-white px-3 py-2 whitespace-nowrap';
            arrow.textContent = '↑ ' + label;
            arrow.setAttribute('aria-label', label);
            arrow.addEventListener('keydown', e => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                e.stopPropagation();
                select(h);
              }
            });
            return arrow;
          },
        },
      },
    ];
  });
}
