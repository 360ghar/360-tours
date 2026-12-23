import { useEffect, useRef, useState, type ReactNode } from 'react';
import type { Viewer } from '@photo-sphere-viewer/core';
import { ArrowLeft, ArrowRight, RotateCcw } from 'lucide-react';
import '@photo-sphere-viewer/core/index.css';

const initialPosition = { yaw: -0.15, pitch: -0.2 };
const control =
  'grid size-11 shrink-0 cursor-pointer place-items-center rounded-full bg-white/15 text-white hover:bg-white/25 focus-visible:outline-white';

export function RoomPanorama({ src, children }: { src: string; children?: ReactNode }) {
  const containerRef = useRef<HTMLDivElement>(null);
  const viewer = useRef<Viewer | null>(null);
  const [status, setStatus] = useState<'loading' | 'ready' | 'failed'>('loading');
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    const container = containerRef.current;
    if (!container) return;

    // StrictMode or an early close can unmount the viewer during the import.
    let disposed = false;
    const fail = () => {
      if (disposed) return;
      setStatus('failed');
      viewer.current?.destroy();
      viewer.current = null;
    };
    void import('@photo-sphere-viewer/core')
      .then(({ Viewer }) => {
        if (disposed) return;
        const instance = new Viewer({
          container,
          panorama: src,
          defaultPitch: initialPosition.pitch,
          defaultYaw: initialPosition.yaw,
          defaultZoomLvl: 20,
          navbar: false,
          keyboard: false,
          loadingTxt: 'Loading room…',
        });
        viewer.current = instance;
        instance.addEventListener('panorama-error', fail);
        instance.addEventListener('ready', () => {
          if (!disposed) setStatus('ready');
        });
      })
      .catch(fail);

    return () => {
      disposed = true;
      viewer.current?.destroy();
      viewer.current = null;
    };
  }, [attempt, src]);

  function turn(direction: number) {
    const instance = viewer.current;
    if (!instance || status !== 'ready') return;
    const { yaw, pitch } = instance.getPosition();
    instance.rotate({ yaw: yaw + (direction * Math.PI) / 6, pitch });
  }

  return (
    <div
      className="relative h-full"
      role="group"
      aria-label="360° room"
      tabIndex={0}
      onKeyDown={event => {
        if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
          event.preventDefault();
          turn(event.key === 'ArrowLeft' ? -1 : 1);
        }
      }}
    >
      <div ref={containerRef} className="absolute inset-0" />
      {children}
      {status === 'ready' && (
        <div className="absolute bottom-5 left-1/2 flex -translate-x-1/2 gap-2 rounded-full bg-black/70 p-2">
          <button className={control} onClick={() => turn(-1)} aria-label="Look left">
            <ArrowLeft size={20} />
          </button>
          <button
            className={control}
            onClick={() => viewer.current?.rotate(initialPosition)}
            aria-label="Reset view"
          >
            <RotateCcw size={20} />
          </button>
          <button className={control} onClick={() => turn(1)} aria-label="Look right">
            <ArrowRight size={20} />
          </button>
        </div>
      )}
      {status === 'failed' && (
        <div
          role="status"
          className="absolute inset-x-4 top-1/2 -translate-y-1/2 text-center text-white"
        >
          <p>The room couldn’t load. Check your connection and WebGL support.</p>
          <button
            className="mt-4 min-h-11 cursor-pointer rounded-lg bg-white px-5 font-bold text-black"
            onClick={() => {
              setStatus('loading');
              setAttempt(value => value + 1);
            }}
          >
            Try again
          </button>
        </div>
      )}
    </div>
  );
}
