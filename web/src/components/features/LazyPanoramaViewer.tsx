import { lazy, Suspense, type ComponentProps } from 'react';
import { RoomLoading } from './viewer/RoomLoading';

// The viewer is the largest part of a public tour. The download starts with the page, but the
// page does not wait for it: the tour is requested and its name and room are shown meanwhile.
const download = import('./PanoramaViewer').then(m => ({ default: m.PanoramaViewer }));
// A failed download is reported by the page's error boundary when the viewer renders.
download.catch(() => {});
const Viewer = lazy(() => download);

export function LazyPanoramaViewer(props: ComponentProps<typeof Viewer>) {
  return (
    <Suspense
      fallback={
        <div className="relative h-full w-full">
          <RoomLoading thumbnail={props.scene.thumbnail_url} />
        </div>
      }
    >
      <Viewer {...props} />
    </Suspense>
  );
}
