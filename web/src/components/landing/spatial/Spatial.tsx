import { useEffect, useRef, useState, type ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft, ArrowRight, BedDouble, Rotate3D, Scan, Sofa } from 'lucide-react';
export function Spatial({
  image,
  poster,
  modelUrl,
  children,
}: {
  image?: string;
  poster: string;
  modelUrl?: string;
  children?: ReactNode;
}) {
  const canvas = useRef<HTMLCanvasElement>(null),
    indicator = useRef<HTMLElement>(null),
    roomLinks = useRef<HTMLDivElement>(null),
    active = useRef<ReturnType<typeof import('./stage').mount> | null>(null);
  const [ready, setReady] = useState(false);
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
        active.current = mount(
          target,
          image,
          indicator.current,
          fail,
          () => {
            if (!disposed) setReady(true);
          },
          roomLinks.current
        );
      })
      .catch(fail);
    return () => {
      disposed = true;
      active.current?.destroy();
      active.current = null;
    };
  }, [image, failed, modelUrl]);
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
          tabIndex={ready ? 0 : -1}
          aria-busy={!ready}
        />
      )}
      {children}
      {!failed && (
        <div className="rotor" style={{ visibility: ready ? 'visible' : 'hidden' }}>
          <button disabled={!ready} onClick={() => active.current?.turn(-1)} aria-label="Turn left">
            <ArrowLeft />
          </button>
          <span>
            <i ref={indicator} />
            {image ? 'Drag to look around' : 'Drag to rotate'}
          </span>
          <button disabled={!ready} onClick={() => active.current?.turn(1)} aria-label="Turn right">
            <ArrowRight />
          </button>
        </div>
      )}
      {!image && !failed && (
        <button
          disabled={!ready}
          style={{ visibility: ready ? 'visible' : 'hidden' }}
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
      {!image && modelUrl && !failed && (
        <div ref={roomLinks} className="roomLinks" hidden={!ready || !top}>
          <Link
            data-room="primary"
            to={modelUrl + '?room=primary'}
            state={{ homeView: 'model' }}
            aria-label="Enter bedroom"
          >
            <BedDouble aria-hidden />
            <span>Bedroom</span>
          </Link>
          <Link
            data-room="living"
            to={modelUrl + '?room=living'}
            state={{ homeView: 'model' }}
            aria-label="Enter living room"
          >
            <Sofa aria-hidden />
            <span>Living room</span>
          </Link>
        </div>
      )}
      {failed && <span className="fallback">Still view · 3D unavailable</span>}
    </div>
  );
}
