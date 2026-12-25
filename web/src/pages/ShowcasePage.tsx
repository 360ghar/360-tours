import { lazy, Suspense, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { ArrowLeft, ArrowUpRight, BedDouble, Footprints, Map, Sofa } from 'lucide-react';
import { Link, useLocation, useParams, useSearchParams } from 'react-router-dom';
import { MetaTags } from '@/components/common/MetaTags';
import { RoomPanorama } from '@/components/features/RoomPanorama';
import { getShowcaseProperty, showcaseUrl, type ShowcaseProperty } from '@/lib/showcase';
import { landingModeFrom } from '@/components/landing/useLandingMode';
import { SITE_ORIGIN } from '@/content/bestPages';
import './showcase.css';

const Walkthrough = lazy(async () => {
  const { PlanWalkthrough } = await import('@/components/features/walkthrough/PlanWalkthrough');
  return { default: PlanWalkthrough };
});
const plans = {
  114: () => import('@/content/showcase/114'),
  96: () => import('@/content/showcase/96'),
};
const modes = [
  ['living', 'Living room', Sofa],
  ['primary', 'Bedroom', BedDouble],
  ['walk', 'Walk in 3D', Footprints],
  ['plan', 'Listing plan', Map],
] as const;
type Mode = (typeof modes)[number][0];

function Walk({ id }: { id: ShowcaseProperty['id'] }) {
  const plan = useQuery({
    queryKey: ['showcase-layout', id],
    meta: { public: true },
    queryFn: async () => (await plans[id]()).default,
    staleTime: Infinity,
  });
  if (plan.isError)
    return (
      <button
        className="m-auto cursor-pointer rounded-lg bg-white p-3 text-black"
        onClick={() => void plan.refetch()}
      >
        Retry 3D walkthrough
      </button>
    );
  return (
    <Suspense fallback={<p className="m-auto">Loading 3D walkthrough…</p>}>
      {plan.data ? <Walkthrough plan={plan.data} /> : <p className="m-auto">Loading floor plan…</p>}
    </Suspense>
  );
}

// Keep a local return path even when browser storage is unavailable. Do not
// use an arbitrary URL from a query parameter or history entry.
function homeLink(state: unknown) {
  const mode = (state as { homeView?: unknown } | null)?.homeView;
  return '/?view=' + (landingModeFrom(typeof mode === 'string' ? mode : null) ?? 'model');
}

function Tour({ property }: { property: ShowcaseProperty }) {
  const { state } = useLocation();
  const [query, changeQuery] = useSearchParams();
  const mode = modes.find(([name]) => name === query.get('room'))?.[0] ?? 'living';
  function setMode(view: Mode) {
    const next = new URLSearchParams(query);
    next.set('room', view);
    changeQuery(next, { replace: true, state });
  }
  const [planError, setPlanError] = useState(false);
  const { id, title, area, bedrooms, locality } = property;
  const [name] = title.split(' — ');
  const path = showcaseUrl(id);
  return (
    <main className="showcase-tour flex h-dvh min-h-[420px] flex-col bg-[#151616] text-white">
      <MetaTags
        title={name + ' · Illustrated 360° tour'}
        url={SITE_ORIGIN + path}
        image={SITE_ORIGIN + path + '/cover.webp'}
        description={
          'Explore an estimated 3D walkthrough of ' +
          title +
          ' based on the 360Ghar listing floor plan.'
        }
      />
      <header className="flex items-center gap-2 px-3 py-3 sm:gap-4 sm:px-6 sm:py-4">
        <Link
          to={homeLink(state)}
          aria-label="Back to 360 Tours"
          className="grid size-11 shrink-0 place-items-center rounded-full bg-white/10 hover:bg-white/20"
        >
          <ArrowLeft size={20} />
        </Link>
        <div className="min-w-0">
          <h1 className="font-display text-lg leading-tight font-semibold sm:text-2xl">{name}</h1>
          <p className="text-xs text-zinc-300 sm:text-sm">
            {bedrooms} BHK · {locality}
            <span className="hidden min-[480px]:inline">
              , Gurugram · {area.toLocaleString('en-IN')} sq ft
            </span>
          </p>
        </div>
        <a
          className="ml-auto flex min-h-11 shrink-0 items-center gap-1 rounded-xl bg-[#ff714c] px-3 text-sm font-bold text-black hover:bg-[#ff9579] sm:px-5"
          href={'https://360ghar.com/property/' + id}
          target="_blank"
          rel="noopener noreferrer"
        >
          <span>
            <span className="hidden sm:inline">View </span>Listing
          </span>
          <ArrowUpRight size={17} aria-hidden />
        </a>
      </header>
      <section
        aria-label="Explore the apartment"
        className="relative min-h-[280px] flex-1 overflow-hidden bg-[#262626] sm:mx-5 sm:rounded-2xl"
      >
        {mode === 'walk' ? (
          <div className="flex h-full">
            <Walk id={id} />
          </div>
        ) : mode === 'plan' ? (
          <a
            className="grid h-full place-items-center overflow-hidden"
            href={property.plan}
            target="_blank"
            rel="noopener noreferrer"
          >
            {planError ? (
              'Open original plan on 360Ghar'
            ) : (
              <img
                className="absolute inset-0 h-full w-full bg-white object-contain"
                src={property.plan}
                referrerPolicy="no-referrer"
                alt={'Original listing floor plan for ' + name + '. Open full size'}
                onError={() => setPlanError(true)}
              />
            )}
          </a>
        ) : (
          <RoomPanorama key={mode} src={path + '/' + mode + '.jpg'}>
            <p className="pointer-events-none absolute inset-x-0 top-5 mx-auto w-fit rounded-full bg-black/65 px-4 py-2 text-sm text-white">
              Drag or swipe to look around
            </p>
          </RoomPanorama>
        )}
      </section>
      <footer className="flex flex-col items-center gap-2 px-1 pt-3 pb-[max(12px,env(safe-area-inset-bottom))] sm:gap-3 sm:pt-4">
        <div
          role="group"
          aria-label="Tour views"
          className="flex w-full max-w-xl justify-center gap-1 px-1"
        >
          {modes.map(([key, label, Icon]) => (
            <button
              key={key}
              aria-pressed={mode === key}
              type="button"
              onClick={() => setMode(key)}
              className="flex min-h-12 flex-1 cursor-pointer flex-col items-center justify-center gap-1 rounded-xl py-2 text-[11px] font-semibold hover:bg-white/10 aria-pressed:bg-white aria-pressed:text-black min-[370px]:text-xs sm:flex-row sm:gap-2 sm:text-sm"
            >
              <Icon aria-hidden size={19} />
              {label}
            </button>
          ))}
        </div>
        <p className="text-center text-xs text-zinc-300" aria-live="polite">
          {mode === 'plan'
            ? '360Ghar listing plan · Open for full size'
            : 'Artist’s impression · Estimated layout and furnishings'}
        </p>
      </footer>
    </main>
  );
}

export default function ShowcasePage() {
  const { state } = useLocation();
  const { propertyId } = useParams();
  const id = Number(propertyId);
  const listing = useQuery({
    queryKey: ['showcase-listing', propertyId],
    meta: { public: true },
    queryFn: ({ signal }) => (String(id) === propertyId ? getShowcaseProperty(id, signal) : null),
    gcTime: 0,
    staleTime: 0,
    refetchInterval: 60000,
    refetchOnWindowFocus: true,
    retry: false,
  });
  if (listing.data) return <Tour key={listing.data.id} property={listing.data} />;
  return (
    <main className="flex min-h-dvh flex-col items-center justify-center gap-5 bg-[#151616] p-6 text-center text-white">
      {listing.isPending ? (
        <p role="status">Checking listing…</p>
      ) : (
        <>
          <h1 className="font-display text-2xl font-semibold">This tour is unavailable</h1>
          <p>We couldn’t confirm the current listing and floor plan.</p>
          <button
            type="button"
            className="min-h-11 cursor-pointer rounded-lg bg-white px-5 font-semibold text-black"
            onClick={() => void listing.refetch()}
            disabled={listing.isFetching}
          >
            {listing.isFetching ? 'Checking…' : 'Try again'}
          </button>
        </>
      )}
      <Link to={homeLink(state)} className="underline">
        Back to 360 Tours
      </Link>
    </main>
  );
}
