import { useEffect, useRef, useState, type ReactNode } from 'react';
import { ArrowLeft, ArrowRight, Rotate3D, Scan } from 'lucide-react';
export function Spatial({
  image,
  poster,
  children,
}: {
  image?: string;
  poster: string;
  children?: ReactNode;
}) {
  const canvas = useRef<HTMLCanvasElement>(null),
    indicator = useRef<HTMLElement>(null),
    active = useRef<ReturnType<typeof import('./stage').mount> | null>(null);
  const [top, setTop] = useState(false),
    [failed, setFailed] = useState(false);
  useEffect(() => {
    const target = canvas.current;
    if (!target || failed) return;
    let disposed = false;
    const fail = () => {
      if (!disposed) setFailed(true);
    };
    void import('./stage')
      .then(({ mount }) => {
        if (disposed) return;
        active.current = mount(target, image, indicator.current, fail);
      })
      .catch(fail);
    return () => {
      disposed = true;
      active.current?.destroy();
      active.current = null;
    };
  }, [image, failed]);
  return (
    <div className={'spatial ' + (image ? 'sphere' : 'house')}>
      <img className="poster" alt="" fetchPriority="high" src={poster} />
      {!failed && (
        <canvas
          aria-label={
            image
              ? 'Panorama. Drag or use arrow keys to look around.'
              : 'Apartment model. Drag or use arrow keys to rotate.'
          }
          ref={canvas}
          tabIndex={0}
        />
      )}
      {children}
      {!failed && (
        <div className="rotor">
          <button onClick={() => active.current?.turn(-1)} aria-label="Turn left">
            <ArrowLeft />
          </button>
          <span>
            <i ref={indicator} />
            {image ? 'Drag to look around' : 'Drag to rotate'}
          </span>
          <button onClick={() => active.current?.turn(1)} aria-label="Turn right">
            <ArrowRight />
          </button>
        </div>
      )}
      {!image && !failed && (
        <button
          className="flat"
          aria-pressed={top}
          onClick={() => {
            if (active.current) {
              setTop(!top);
              active.current.top(!top);
            }
          }}
        >
          {top ? <Rotate3D /> : <Scan />}
          {top ? '3D model' : 'Top view'}
        </button>
      )}
      {failed && <span className="fallback">Still view · 3D unavailable</span>}
    </div>
  );
}
