import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { buildingApi, propertiesApi, type ProjectChoice } from '@/api/properties';
import { Button, Input } from '@/components/ui';
import { QUERY_KEYS } from '@/constants';
import { accountSignal } from '@/lib/accountStorage';
import { buildingRequest, validFloors, validPin, type Massing } from '@/lib/buildingDraft';
import { pendingBuilding, planArea } from '@/lib/tourBuild';
import { SiteTrace } from './SiteTrace';

type Values = { lat: string; lng: string; floors: string };
type Apply = (values: Partial<Values>) => void;
type Props = {
  tour: string;
  user: number;
  propertyId?: number | null;
  review?: Massing;
  onReview: (request?: Massing) => void;
};

function Suggestions({
  latitude,
  longitude,
  floors,
  apply,
}: {
  latitude?: number | null;
  longitude?: number | null;
  floors?: number | null;
  apply: Apply;
}) {
  return (
    <div className="flex flex-wrap items-center gap-3">
      {validPin(latitude, longitude) ? (
        <Button
          type="button"
          variant="outline"
          className="whitespace-normal"
          onClick={() => apply({ lat: String(latitude), lng: String(longitude) })}
        >
          Use pin ({latitude}, {longitude})
        </Button>
      ) : (
        <span>Pin unavailable</span>
      )}
      {validFloors(floors) ? (
        <Button type="button" variant="outline" onClick={() => apply({ floors: String(floors) })}>
          Use {floors} {floors === 1 ? 'floor' : 'floors'}
        </Button>
      ) : (
        <span>Floor count unavailable</span>
      )}
    </div>
  );
}

function LinkedProperty({ user, id, apply }: { user: number; id: number; apply: Apply }) {
  const result = useQuery({
    queryKey: [QUERY_KEYS.MY_PROPERTIES],
    queryFn: () => propertiesApi.getMyProperties(),
    select: rows => rows.find(p => p.id === id && p.owner_id === user),
  });
  if (result.isPending) return <p role="status">Loading linked property…</p>;
  if (result.isError)
    return <p role="alert">Could not read the linked property. Enter the details below.</p>;
  const row = result.data;
  if (!row) return <p>Linked property unavailable. Enter the details below.</p>;
  return (
    <section className="grid gap-2">
      <h4 className="font-medium">Linked property #{id}</h4>
      <p>
        Listing floor number {Number.isInteger(row.floor_number) ? row.floor_number : 'unavailable'}
        . Confirm the numbering before entering a unit floor.
      </p>
      <Suggestions
        latitude={row.latitude}
        longitude={row.longitude}
        floors={row.total_floors}
        apply={apply}
      />
    </section>
  );
}

function Filing({ choice, apply }: { choice: ProjectChoice; apply: Apply }) {
  const owner = accountSignal();
  const result = useQuery({
    queryKey: ['building-filing', choice.slug, choice.rera_number, choice.id],
    queryFn: ({ signal }) => buildingApi.filing(choice, AbortSignal.any([owner, signal])),
    gcTime: 0,
  });
  if (result.isPending) return <p role="status">Loading RERA filing…</p>;
  if (result.isError)
    return (
      <p role="alert">
        Could not confirm this filing. Choose another result or enter the details below.
      </p>
    );
  const row = result.data,
    profile = row.profile;
  const towers = profile?.towers ?? row.towers;
  return (
    <>
      <p>
        {row.project_name} · {row.district} · RERA {row.rera_number} ·{' '}
        {row.provenance?.verification_status ?? 'unverified'}
      </p>
      <p>
        Towers {towers && towers > 0 ? towers : 'unavailable'}. Check the exact tower and pin. These
        figures cover the whole project.
      </p>
      <Suggestions
        latitude={profile?.latitude}
        longitude={profile?.longitude}
        floors={profile?.floors}
        apply={apply}
      />
    </>
  );
}

function Search({ kind, apply }: { kind: 'projects' | 'zoning'; apply: Apply }) {
  const [input, setInput] = useState('');
  const [query, setQuery] = useState('');
  const [slug, select] = useState('');
  const owner = accountSignal();
  const projects = kind === 'projects';
  const search = useQuery({
    queryKey: ['building-lookup', kind, query],
    queryFn: async ({ signal }) => buildingApi[kind](query, AbortSignal.any([owner, signal])),
    enabled: !!query,
    gcTime: 0,
  });
  function lookup() {
    if (!input.trim()) return;
    select('');
    if (input.trim() === query) void search.refetch();
    else setQuery(input.trim());
  }
  const items = search.data?.items ?? [];
  const selected = items.find(row => row.slug === slug);
  return (
    <div className="grid gap-2">
      <div className="flex flex-wrap items-end gap-2">
        <div className="min-w-0 flex-1">
          <Input
            label={projects ? 'Project or developer' : 'Sector'}
            value={input}
            maxLength={100}
            onChange={e => {
              setInput(e.target.value);
              setQuery('');
              select('');
            }}
            onKeyDown={e => {
              if (e.key === 'Enter') {
                e.preventDefault();
                lookup();
              }
            }}
          />
        </div>
        <Button
          type="button"
          variant="outline"
          disabled={!input.trim() || search.isFetching}
          onClick={lookup}
        >
          {projects ? 'Search RERA' : 'Search zoning'}
        </Button>
      </div>
      {query &&
        (search.isFetching ? (
          <p role="status">Searching records…</p>
        ) : search.isError ? (
          <p role="alert">Records unavailable. Try again or enter the details below.</p>
        ) : !items.length ? (
          <p>No results. Try another search.</p>
        ) : (
          <>
            <label>
              {projects ? 'Choose a RERA registration' : 'Choose a zoning record'}
              <select
                className="mt-1 block w-full rounded-lg border border-[var(--color-border)] bg-[var(--color-background)] p-2"
                value={slug}
                onChange={e => select(e.target.value)}
              >
                <option value="">Select a record</option>
                {items.map(row => (
                  <option key={row.slug} value={row.slug}>
                    {'project_name' in row
                      ? [row.project_name, row.rera_number, row.district].join(' · ')
                      : [row.sector, row.land_use, row.slug].filter(Boolean).join(' · ')}
                  </option>
                ))}
              </select>
            </label>
            {search.data?.has_more && (
              <p>More matches are available. Refine your search to narrow the list.</p>
            )}
            {selected &&
              ('project_name' in selected ? (
                <Filing choice={selected} apply={apply} />
              ) : (
                <p>
                  {selected.sector} · Maximum zoning height{' '}
                  {selected.max_height_m && selected.max_height_m > 0
                    ? selected.max_height_m + ' m'
                    : 'unavailable'}{' '}
                  · {selected.provenance?.verification_status ?? 'unverified'}. This limit does not
                  establish the building height or floor count.
                </p>
              ))}
          </>
        ))}
    </div>
  );
}

const sources = {
  manual: 'Enter coordinates',
  trace: 'Draw or trace',
  osm: 'Use OpenStreetMap',
} as const;

function RetryCopy({ body }: { body: Massing }) {
  const [copy, setCopy] = useState<'copied' | 'manual'>();
  const text = [
    'Latitude ' + body.lat,
    'Longitude ' + body.lng,
    'Floors ' + body.floors,
    'Unit floor (ground = 1) ' + (body.unit_floor + 1),
    body.footprint ? 'Enter coordinates' : 'Use OpenStreetMap',
    ...(body.footprint ?? []).map(pair => pair.join(',')),
  ].join('\n');
  return (
    <div className="mt-1 grid gap-2">
      <p>Keep a private copy to retry after reloading. This includes your pin and outline.</p>
      <Button
        type="button"
        variant="outline"
        onClick={async () => {
          try {
            await navigator.clipboard.writeText(text);
            setCopy('copied');
          } catch {
            setCopy('manual');
          }
        }}
      >
        Copy retry details
      </Button>
      {copy && (
        <p role="status">
          {copy === 'copied' ? 'Retry details copied.' : 'Select the details below and copy them.'}
        </p>
      )}
      {copy === 'manual' && (
        <textarea
          aria-label="Retry details"
          readOnly
          value={text}
          rows={7}
          onFocus={e => e.target.select()}
        />
      )}
    </div>
  );
}
export function BuildingForm({ tour, user, propertyId, review, onReview }: Props) {
  const pending = pendingBuilding(user, tour);
  const [unit, setUnit] = useState('');
  const [values, setValues] = useState<Values>({ lat: '', lng: '', floors: '' });
  const [source, setSource] = useState<keyof typeof sources>('manual');
  const [outline, setOutline] = useState('');
  const [error, setError] = useState('');
  const [traceWidth, setTraceWidth] = useState('');
  function restore(body: Massing) {
    edit();
    setValues({ lat: String(body.lat), lng: String(body.lng), floors: String(body.floors) });
    setUnit(String(body.unit_floor + 1));
    setOutline((body.footprint ?? []).map(point => point.join(',')).join('\n'));
    setSource(body.footprint ? 'manual' : 'osm');
  }
  function edit() {
    setError('');
    onReview();
  }
  function apply(change: Partial<Values>) {
    edit();
    setValues(current => ({ ...current, ...change }));
  }
  return (
    <section className="grid min-w-0 gap-4 text-sm" onChange={edit}>
      <h3 className="text-lg font-semibold">Building details</h3>
      {pending && (
        <section role="status" className="grid gap-2">
          <p>
            An earlier build may still be processing. Retry the same build with the same details.
            After a reload, paste any saved outline into Enter coordinates.
          </p>
          {pending.draft && (
            <Button type="button" variant="outline" onClick={() => restore(pending.draft!)}>
              Restore previous request
            </Button>
          )}
        </section>
      )}
      {propertyId != null && <LinkedProperty user={user} id={propertyId} apply={apply} />}
      <details className="min-w-0 rounded-lg border border-[var(--color-border)] p-3">
        <summary className="cursor-pointer font-medium">Look up RERA and zoning records</summary>
        <div className="mt-3 grid gap-4">
          <p>
            Check the registration and sector before using a record. Searching does not link a
            project to this property.
          </p>
          <Search kind="projects" apply={apply} />
          <Search kind="zoning" apply={apply} />
        </div>
      </details>
      <div className="grid gap-3 sm:grid-cols-2">
        <Input
          label="Latitude"
          name="lat"
          type="number"
          min={-85}
          max={85}
          step="any"
          required
          value={values.lat}
          onChange={e => apply({ lat: e.target.value })}
        />
        <Input
          label="Longitude"
          name="lng"
          type="number"
          min={-180}
          max={180}
          step="any"
          required
          value={values.lng}
          onChange={e => apply({ lng: e.target.value })}
        />
        <Input
          type="number"
          name="floors"
          label="Floors"
          min={1}
          max={200}
          required
          value={values.floors}
          onChange={e => apply({ floors: e.target.value })}
        />
        <Input
          type="number"
          name="unit"
          value={unit}
          onChange={e => setUnit(e.target.value)}
          label="Unit floor (ground = 1)"
          min={1}
          max={200}
          required
        />
      </div>
      <fieldset className="grid min-w-0 gap-3">
        <legend className="mb-2 font-medium">Building outline</legend>
        <div className="flex flex-wrap gap-x-5 gap-y-2">
          {Object.entries(sources).map(([key, title]) => (
            <label key={key} className="flex items-center gap-2">
              <input
                type="radio"
                name="outlineSource"
                value={key}
                checked={source === key}
                onChange={() => setSource(key as keyof typeof sources)}
              />
              {title}
            </label>
          ))}
        </div>
        {source === 'manual' && (
          <label>
            Enter one x,z pair in metres per line. The pin is 0,0. East is positive x and south is
            positive z.
            <textarea
              name="footprint"
              rows={5}
              required
              value={outline}
              onChange={e => setOutline(e.target.value)}
              placeholder={'0,0\n20,0\n20,10\n0,10'}
              className="mt-2 block w-full rounded-lg border border-[var(--color-border)] bg-[var(--color-background)] p-3 font-mono"
            />
          </label>
        )}
        {source === 'trace' && <SiteTrace onEdit={edit} />}
        {source === 'osm' && (
          <p>
            The builder sends your pin to Overpass when you start the build. It selects a nearby
            OpenStreetMap footprint and may choose a different tower. Draw an outline to specify the
            tower. © OpenStreetMap contributors
          </p>
        )}
      </fieldset>
      <Button
        type="button"
        variant="outline"
        onClick={e => {
          try {
            const data = new FormData(e.currentTarget.form!);
            const body = buildingRequest(data);
            setTraceWidth(String(data.get('traceWidth') ?? ''));
            setError('');
            onReview(body);
          } catch (err) {
            onReview();
            setError(err instanceof Error ? err.message : 'Check the building details.');
          }
        }}
      >
        Review building
      </Button>
      {error && <p role="alert">{error}</p>}
      {review && (
        <section
          aria-label="Building review"
          className="grid gap-1 rounded-lg border border-[var(--color-border)] p-3"
        >
          <h4 className="font-semibold">Review before building</h4>
          <p>
            Pin ({review.lat}, {review.lng}) · {review.floors} floors · Highlight index{' '}
            {review.unit_floor} (ground = 0)
          </p>
          {review.footprint ? (
            <>
              <p>
                {new Set(review.footprint.map(p => p.join(','))).size} corners ·{' '}
                {planArea(review.footprint).toFixed(2)} m² · Estimated height {review.floors * 3}
                &nbsp;m
              </p>
              <p>
                {source === 'trace'
                  ? 'North-up trace · Full width ' + traceWidth + ' m'
                  : 'Entered coordinates in metres'}
              </p>
            </>
          ) : (
            <p>
              Automatic OpenStreetMap selection. Uses mapped height or an estimate of{' '}
              {review.floors * 3}&nbsp;m.
            </p>
          )}
          <RetryCopy body={review} />
        </section>
      )}
    </section>
  );
}
