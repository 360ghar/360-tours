import { lazy, Suspense, useEffect, type ComponentProps } from 'react';
import { RoomLoading } from './viewer/RoomLoading';

// The viewer is the largest part of a public tour. The download starts with the page, but the
// page does not wait for it: the tour is requested and its name and room are shown meanwhile.
const download = import('./PanoramaViewer').then(m => ({ default: m.PanoramaViewer }));
// A failed download is reported by the page's error boundary when the viewer renders.
download.catch(() => {});
const Viewer = lazy(() => download);

/** Runs `onLoaded` once the viewer beside it is on the page; a failed download never gets here. */
function Loaded({ onLoaded }: { onLoaded?: () => void }) {
  useEffect(() => onLoaded?.(), [onLoaded]);
  return null;
}

export function LazyPanoramaViewer({
  onLoaded,
  ...props
}: ComponentProps<typeof Viewer> & { onLoaded?: () => void }) {
  return (
    <Suspense
      fallback={
        <div className="relative h-full w-full">
          <RoomLoading thumbnail={props.scene.thumbnail_url} />
        </div>
      }
    >
      <Viewer {...props} />
      <Loaded onLoaded={onLoaded} />
    </Suspense>
  );
}
