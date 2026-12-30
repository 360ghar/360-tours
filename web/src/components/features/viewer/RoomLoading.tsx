import { Spinner } from '@/components/ui';
import { MediaImage } from './MediaImage';

/** The small picture of the room under a spinner, until its panorama is ready. */
export function RoomLoading({ thumbnail }: { thumbnail?: string | null }) {
  return (
    <>
      {thumbnail && (
        <MediaImage
          src={thumbnail}
          className="pointer-events-none absolute inset-0 z-[1] h-full w-full object-cover blur-sm"
          alt=""
        />
      )}
      <div
        className="absolute inset-0 z-10 flex flex-col items-center justify-center gap-3 bg-black/50"
        role="status"
        aria-live="polite"
      >
        <Spinner size="lg" />
        <span className="text-sm font-medium text-white/80">Loading room…</span>
      </div>
    </>
  );
}
