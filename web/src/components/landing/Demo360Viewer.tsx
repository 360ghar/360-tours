import type { ReactElement } from 'react';
import { X } from 'lucide-react';
import { RoomPanorama } from '@/components/features/RoomPanorama';
import {
  Dialog,
  DialogClose,
  DialogContent,
  DialogDescription,
  DialogTitle,
  DialogTrigger,
} from '@/components/ui/Dialog';

export const DEMO_PANORAMA_URL = '/demo/living-room-panorama.webp';
const control =
  'grid size-11 shrink-0 cursor-pointer place-items-center rounded-full bg-white/15 text-white hover:bg-white/25 focus-visible:outline-white';

// Only mount the WebGL viewer while the visitor is exploring the demo.
export function Demo360Viewer({ children }: { children: ReactElement }) {
  return (
    <Dialog>
      <DialogTrigger asChild>{children}</DialogTrigger>
      <DialogContent
        className="h-dvh max-h-none max-w-none overflow-hidden rounded-none border-0 bg-black p-0 motion-reduce:animate-none sm:h-[90dvh] sm:w-[94vw] sm:rounded-2xl"
        showCloseButton={false}
      >
        <RoomPanorama src={DEMO_PANORAMA_URL}>
          <div className="absolute inset-x-0 top-0 flex items-center justify-between gap-4 bg-gradient-to-b from-black/85 via-black/65 via-60% to-transparent p-4 pb-12 text-white pointer-events-none">
            <div>
              <DialogTitle className="text-lg text-white">Living room demo</DialogTitle>
              <DialogDescription className="mt-1 text-white">
                Drag, swipe or use the left and right arrow keys.
              </DialogDescription>
            </div>
            <DialogClose className={control + ' pointer-events-auto'} aria-label="Close demo">
              <X size={20} />
            </DialogClose>
          </div>
        </RoomPanorama>
      </DialogContent>
    </Dialog>
  );
}
