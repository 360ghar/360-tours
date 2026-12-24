import { OpenHouse } from './OpenHouse';
import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { ArrowUpRight, ArrowDown, Maximize2, X, View } from 'lucide-react';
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
          {path ? (
            <Link to={path + '?room=walk'} state={{ homeView: 'inside' }}>
              Tour this home <ArrowUpRight aria-hidden />
            </Link>
          ) : (
            <a href="#tours">
              Explore tours <ArrowDown aria-hidden />
            </a>
          )}
        </div>
      </div>
      <div className="demoLabel">
        <View aria-hidden />
        {home ? 'Artist’s impression' : 'Living room'}
        <span>
          {home ? (
            <>
              <b className="hidden min-[1200px]:inline">Godrej Air · </b>
              Estimated layout
            </>
          ) : (
            '360° demo'
          )}
        </span>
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
      ) : mode === 'open-house' && listing.isPending ? (
        <div className="waiting" role="status">
          Loading home…
        </div>
      ) : mode === 'open-house' ? (
        <OpenHouse home={listing.data} />
      ) : (
        <Inside home={listing.data} />
      )}
    </div>
  );
}
