import { watchMedia } from '@/lib/mediaPreference';
import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { ArrowUpRight, ArrowDown, Maximize2, X, View, Scan } from 'lucide-react';
import { getShowcaseProperty, showcaseUrl, type ShowcaseProperty } from '@/lib/showcase';
import { Spatial } from './spatial/Spatial';
import { DEMO_PANORAMA_URL, Demo360Viewer } from './Demo360Viewer';
import { useLandingActions, useLandingMode } from './useLandingMode';
import './home.css';

function Create() {
  const { create } = useLandingActions();
  return (
    <Link className="cta" {...create}>
      Create a tour <ArrowUpRight aria-hidden />
    </Link>
  );
}

function Inside({ home }: { home?: ShowcaseProperty | null }) {
  const [large, setLarge] = useState(false);
  useEffect(() => {
    if (!large) return;
    function escape(e: KeyboardEvent) {
      if (e.key === 'Escape') setLarge(false);
    }
    window.addEventListener('keydown', escape);
    return () => window.removeEventListener('keydown', escape);
  }, [large]);
  const path = home ? showcaseUrl(home.id) : null;
  return (
    <section className={'inside hero ' + (large ? 'expanded' : '')}>
      <Spatial
        key={path}
        image={path ? path + '/living.jpg' : DEMO_PANORAMA_URL}
        poster={path ? path + '/cover.webp' : DEMO_PANORAMA_URL}
      >
        <div className="cinema" />
      </Spatial>
      <div className="copy" inert={large}>
        <h1>
          Step <em>inside.</em>
        </h1>
        <p>Turn a video, a floor plan or 360° photos into a home buyers can explore.</p>
        <div className="actions">
          <Create />
          <a href="#tours">
            Explore tours <ArrowDown aria-hidden />
          </a>
        </div>
      </div>
      <div className="demoLabel">
        <View aria-hidden />
        {home ? 'Artist’s impression' : 'Living room'}
        <span>{home ? 'Estimated layout' : '360° demo'}</span>
      </div>
      <button
        className="expand"
        type="button"
        aria-label={large ? 'Show introduction' : 'Hide introduction'}
        onClick={() => setLarge(!large)}
      >
        {large ? <X /> : <Maximize2 />}
      </button>
    </section>
  );
}

function Model({ home, pending }: { home: ShowcaseProperty | null | undefined; pending: boolean }) {
  return (
    <section className="model hero">
      <div className="copy">
        <h1>
          From plan
          <br />
          to <em>place.</em>
        </h1>
        <p>
          Turn a floor plan into a 3D walkthrough. Open doors, explore the layout and share one
          link.
        </p>
        <div className="actions">
          <Create />
          {home ? (
            <Link to={showcaseUrl(home.id) + '?room=walk'} state={{ homeView: 'model' }}>
              Step inside <ArrowUpRight aria-hidden />
            </Link>
          ) : (
            <a href="#tours">
              Explore tours <ArrowDown aria-hidden />
            </a>
          )}
        </div>
      </div>
      <div className="workbench">
        {home ? (
          <>
            <Spatial poster="/showcase/114/miniature.webp" modelUrl={showcaseUrl(home.id)} />
            <div className="tag">
              <b>Godrej Air</b>
              <span>Estimated 2 BHK · Artist’s impression</span>
            </div>
          </>
        ) : pending ? (
          <div className="waiting" role="status">
            Loading model…
          </div>
        ) : (
          <Demo360Viewer>
            <button className="still">
              <img src={DEMO_PANORAMA_URL} alt="" />
              <span>
                <View aria-hidden /> Try the 360° demo
              </span>
            </button>
          </Demo360Viewer>
        )}
      </div>
    </section>
  );
}

const chapters = [
  {
    room: 'living',
    name: 'Living room',
    alt: 'Illustrated living room',
    heading: (
      <>
        A home <br />
        in <em>motion.</em>
      </>
    ),
    text: 'Give buyers a room-by-room tour they can explore from anywhere.',
    action: 'Look around',
  },
  {
    room: 'primary',
    name: 'Bedroom',
    alt: 'Illustration of the main bedroom',
    heading: (
      <>
        Next, the <br />
        <em>bedroom.</em>
      </>
    ),
    text: 'Move from the living room into a quieter space. Look around at your own pace.',
    action: 'Explore the bedroom',
  },
  {
    room: 'plan',
    name: 'Floor plan',
    alt: 'Godrej Air listing plan',
    heading: (
      <>
        See how <br />
        it <em>fits.</em>
      </>
    ),
    text: 'Compare the rooms with the drawing. See how the balconies and living spaces connect.',
    action: 'View floor plan',
  },
] as const;

// A pinned chapter must fit on screen. Otherwise let people scroll down to
// the caption and change rooms themselves, including on landscape phones.
const manualChapters =
  '(prefers-reduced-motion: reduce), (max-height: 554px), (min-width: 741px) and (max-height: 645px)';

function OpenHouse({ home }: { home: ShowcaseProperty }) {
  const [current, choose] = useState(0);
  const el = useRef<HTMLElement>(null);
  const [still, setStill] = useState(() => window.matchMedia?.(manualChapters).matches ?? false);
  useEffect(() => {
    const media = window.matchMedia?.(manualChapters);
    if (!media) return;
    const update = () => setStill(media.matches);
    return watchMedia(media, update);
  }, []);
  useEffect(() => {
    const host = el.current;
    if (!host || still) return;
    let frame = 0;
    const update = () => {
      frame = 0;
      const { top, height } = host.getBoundingClientRect();
      const progress = Math.min(
        1,
        Math.max(
          0,
          -top / Math.max(1, height - (host.firstElementChild?.clientHeight ?? innerHeight))
        )
      );
      choose(Math.round(progress * 2));
      host.style.setProperty('--read', String(progress));
    };
    const scroll = () => {
      if (!frame) frame = requestAnimationFrame(update);
    };
    update();
    window.addEventListener('scroll', scroll, { passive: true });
    window.addEventListener('resize', scroll);
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener('scroll', scroll);
      window.removeEventListener('resize', scroll);
    };
  }, [still]);
  const path = showcaseUrl(home.id);
  const photos = [path + '/cover.webp', path + '/bedroom.webp', home.plan];
  const item = chapters[current];
  function jump(n: number) {
    if (still || !el.current) {
      choose(n);
      return;
    }
    const { top, height } = el.current.getBoundingClientRect();
    window.scrollTo({
      top:
        window.scrollY +
        top +
        ((height - (el.current.firstElementChild?.clientHeight ?? innerHeight)) * n) / 2,
      behavior: 'smooth',
    });
  }
  const destination = path + '?room=' + item.room;
  return (
    <section ref={el} className={'story hero' + (still ? ' manual' : '')}>
      <div className="leaf">
        <div className="chapter">
          <div className="storyType" key={current}>
            <h1>{item.heading}</h1>
            <p>{item.text}</p>
            <Link className="cta" to={destination} state={{ homeView: 'open-house' }}>
              {item.action} <ArrowUpRight aria-hidden />
            </Link>
          </div>
          <div className="storyControls" role="group" aria-label="Choose a room">
            {chapters.map(({ name }, i) => (
              <button key={name} aria-pressed={current === i} onClick={() => jump(i)}>
                <img src={photos[i]} alt="" referrerPolicy="no-referrer" />
                <span>{name}</span>
              </button>
            ))}
          </div>
        </div>
        <div className="storyPhoto">
          {chapters.map((v, i) => (
            <img
              className={current === i ? 'active' : ''}
              key={v.room}
              src={photos[i]}
              alt={v.alt}
              referrerPolicy="no-referrer"
              aria-hidden={current !== i}
              fetchPriority={i === 0 ? 'high' : 'low'}
            />
          ))}
          <Link
            className="lens"
            aria-label={'Explore ' + item.name}
            to={destination}
            state={{ homeView: 'open-house' }}
          >
            {current !== 2 ? <View /> : <Scan />}
          </Link>
          <div className="colophon">
            <div>
              <b>Godrej Air</b> · Gurugram
              <br />
              {current === 2 ? 'Listing plan' : 'Artist’s impression · Estimated layout'}
            </div>
            <button
              onClick={() =>
                current === 2
                  ? document.getElementById('tours')?.scrollIntoView()
                  : jump(current + 1)
              }
            >
              {current === 2 ? 'More tours' : 'Next view'} <ArrowDown aria-hidden />
            </button>
          </div>
          <span className="measure" />
        </div>
      </div>
    </section>
  );
}

export function HeroSection() {
  const { mode } = useLandingMode();
  const listing = useQuery({
    queryKey: ['landing-property', 114],
    queryFn: ({ signal }) => getShowcaseProperty(114, signal),
    gcTime: 0,
    staleTime: 0,
    refetchOnWindowFocus: true,
    refetchInterval: 60000,
  });
  return (
    <div className={'tour-intro mode-' + mode}>
      {mode === 'model' ? (
        <Model home={listing.data} pending={listing.isPending} />
      ) : mode === 'open-house' && listing.data ? (
        <OpenHouse home={listing.data} />
      ) : mode === 'open-house' && listing.isPending ? (
        <div className="waiting" role="status">
          Loading home…
        </div>
      ) : (
        <Inside home={listing.data} />
      )}
    </div>
  );
}
