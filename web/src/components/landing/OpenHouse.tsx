import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { ArrowDown, ArrowUpRight, ImageOff, Scan, View } from 'lucide-react';
import { watchMedia } from '@/lib/mediaPreference';
import { showcaseUrl, type ShowcaseProperty } from '@/lib/showcase';
import { DEMO_PANORAMA_URL, Demo360Viewer } from './Demo360Viewer';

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

export function OpenHouse({ home }: { home: ShowcaseProperty | null | undefined }) {
  return home ? <Chapters key={home.id} home={home} /> : <SampleRoom />;
}

function SampleRoom() {
  const [failed, setFailed] = useState(false);
  return (
    <section className="story hero manual">
      <div className="leaf">
        <div className="chapter">
          <div className="storyType">
            <h1>{chapters[0].heading}</h1>
            <p role="status">This open house is unavailable. Explore the tours below.</p>
            <a className="cta" href="#tours">
              Explore tours <ArrowDown aria-hidden />
            </a>
          </div>
        </div>
        <div className="storyPhoto">
          {failed ? (
            <MissingPreview name="Sample room" />
          ) : (
            <>
              <img
                className="active"
                src={DEMO_PANORAMA_URL}
                alt="Sample living room"
                onError={() => setFailed(true)}
              />
              <Demo360Viewer>
                <button type="button" className="lens" aria-label="Explore the sample room">
                  <View aria-hidden />
                </button>
              </Demo360Viewer>
              <div className="colophon">Sample room · 360° demo</div>
            </>
          )}
        </div>
      </div>
    </section>
  );
}

function MissingPreview({ name }: { name: string }) {
  return (
    <div
      role="status"
      className="absolute inset-0 grid place-content-center justify-items-center gap-2 bg-[#ede3db] px-4 pb-10 text-center text-[#251f31]"
    >
      <ImageOff aria-hidden />
      {name} preview unavailable
    </div>
  );
}

function Chapters({ home }: { home: ShowcaseProperty }) {
  const [current, choose] = useState(0);
  const [failed, setFailed] = useState<ReadonlySet<number>>(new Set());
  const markFailed = (index: number) => setFailed(previous => new Set(previous).add(index));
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
                {failed.has(i) ? (
                  <span
                    aria-hidden
                    className="mb-[9px] hidden aspect-[1.6] place-items-center bg-[var(--landing-accent-subtle)] min-[741px]:grid"
                  >
                    <ImageOff />
                  </span>
                ) : (
                  <img
                    src={photos[i]}
                    alt=""
                    referrerPolicy="no-referrer"
                    onError={() => markFailed(i)}
                  />
                )}
                <span>{name}</span>
              </button>
            ))}
          </div>
        </div>
        <div className="storyPhoto">
          {chapters.map((v, i) =>
            failed.has(i) ? (
              // Preserve the plan's third-child sizing when an earlier photo fails.
              <span hidden key={v.room} />
            ) : (
              <img
                className={current === i ? 'active' : ''}
                key={v.room}
                src={photos[i]}
                alt={v.alt}
                referrerPolicy="no-referrer"
                onError={() => markFailed(i)}
                aria-hidden={current !== i}
                fetchPriority={i === 0 ? 'high' : 'low'}
              />
            )
          )}
          {failed.has(current) ? (
            <MissingPreview name={item.name} />
          ) : (
            <Link
              className="lens"
              aria-label={'Explore ' + item.name}
              to={destination}
              state={{ homeView: 'open-house' }}
            >
              {current !== 2 ? <View /> : <Scan />}
            </Link>
          )}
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
