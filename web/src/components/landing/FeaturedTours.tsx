import { useLandingMode } from './useLandingMode';
import { useQueries } from '@tanstack/react-query';
import { ArrowUpRight, MapPin, View } from 'lucide-react';
import { Link } from 'react-router-dom';
import {
  getShowcaseProperty,
  showcaseUrl,
  SHOWCASE_IDS,
  type ShowcaseProperty,
} from '@/lib/showcase';
import { Demo360Viewer } from './Demo360Viewer';

function ListingLink({ property }: { property: ShowcaseProperty }) {
  const { mode } = useLandingMode();
  const { id, locality, title, bedrooms, area } = property;
  const [name] = title.split(' — ');
  return (
    <Link state={{ homeView: mode }} to={showcaseUrl(id)} className="group block rounded-xl">
      <div className="relative overflow-hidden rounded-xl bg-[var(--color-surface)]">
        <img
          className="aspect-[5/3] h-auto w-full object-cover"
          src={`/showcase/${id}/cover.webp`}
          alt={`Illustrated living room at ${name}`}
          loading="lazy"
          width={1200}
          height={720}
        />
        <span className="absolute bottom-4 left-4 inline-flex min-h-11 items-center gap-2 rounded-lg bg-white px-4 text-sm font-bold text-black group-hover:bg-[var(--landing-accent)]">
          Open tour <ArrowUpRight aria-hidden="true" size={17} />
        </span>
      </div>
      <div className="mt-4 flex flex-wrap items-center justify-between gap-2">
        <h3 className="font-display text-2xl font-semibold [word-spacing:0.04em]">{name}</h3>
        <span className="inline-flex items-center gap-1 text-sm text-[var(--landing-text-body)]">
          <MapPin size={16} aria-hidden="true" /> {locality}, Gurugram
        </span>
      </div>
      <p className="mt-1 text-[var(--landing-text-body)]">
        {bedrooms} BHK · {area.toLocaleString('en-IN')} sq ft · Artist’s impression
      </p>
    </Link>
  );
}

export function FeaturedTours() {
  const queries = useQueries({
    queries: SHOWCASE_IDS.map(id => ({
      queryKey: ['landing-property', id],
      queryFn: ({ signal }: { signal: AbortSignal }) => getShowcaseProperty(id, signal),
      // Never restore a stale card on return from a withdrawn listing.
      staleTime: 0,
      gcTime: 0,
      refetchOnWindowFocus: true,
      refetchInterval: 60000,
    })),
  });
  const listings = queries.flatMap(query => (query.isSuccess && query.data ? [query.data] : []));
  const loading = queries.some(query => query.isLoading);

  return (
    <section id="tours" aria-labelledby="tour-title" className="scroll-mt-24 py-12 lg:py-16">
      <div className="mb-6 flex flex-wrap items-center justify-between gap-3 lg:mb-8">
        <h2
          id="tour-title"
          className="font-display text-3xl font-semibold tracking-[-0.01em] [word-spacing:0.04em] sm:text-4xl lg:text-5xl"
        >
          Explore a home
        </h2>
        {!!listings.length && (
          <p className="max-w-[28rem] text-[var(--landing-text-body)]">
            See how the rooms connect in these illustrated tours. Layouts are estimates based on
            floor plans from 360Ghar.
          </p>
        )}
      </div>
      {listings.length || loading ? (
        <div className="grid gap-7 sm:grid-cols-2">
          {listings.map(property => (
            <ListingLink property={property} key={property.id} />
          ))}
          {queries.map(
            (query, index) =>
              query.isLoading && (
                <div
                  key={SHOWCASE_IDS[index]}
                  role="status"
                  className="grid aspect-[5/3] place-items-center rounded-xl bg-[var(--color-surface)]"
                >
                  Checking listing…
                </div>
              )
          )}
        </div>
      ) : (
        <div className="flex flex-wrap items-center justify-between gap-4">
          <p className="text-[var(--landing-text-body)]">
            Try a sample room while featured homes are unavailable.
          </p>
          <Demo360Viewer>
            <button className="inline-flex min-h-11 cursor-pointer items-center gap-2 font-bold underline underline-offset-4">
              <View size={19} aria-hidden="true" /> Open living room demo
            </button>
          </Demo360Viewer>
        </div>
      )}
    </section>
  );
}
