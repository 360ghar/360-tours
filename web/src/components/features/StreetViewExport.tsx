import { useEffect, useRef, useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { accountSignal } from '@/lib/accountStorage';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { API_BASE_URL } from '@/constants/config';
import { toursApi } from '@/api/tours';
import { Button } from '@/components/ui';
import type { Tour } from '@/types';

type GoogleClient = {
  initTokenClient: (options: {
    client_id: string;
    scope: string;
    callback: (response: { access_token?: string }) => void;
    error_callback: () => void;
  }) => { requestAccessToken: () => void };
};
function oauth() {
  return (window as Window & { google?: { accounts?: { oauth2?: GoogleClient } } }).google?.accounts
    ?.oauth2;
}
async function loadClient() {
  if (oauth()) return;
  await new Promise<void>((resolve, reject) => {
    const script = document.createElement('script');
    script.src = 'https://accounts.google.com/gsi/client';
    script.async = true;
    script.onload = () => resolve();
    script.onerror = () => reject(Error());
    document.head.appendChild(script);
  });
  if (!oauth()) throw Error();
}
export function StreetViewExport({ tour, scene }: { tour: Tour; scene: string }) {
  const id = import.meta.env.VITE_GOOGLE_STREET_VIEW_CLIENT_ID;
  const enabled =
    !!id &&
    tour.status === 'published' &&
    tour.is_public &&
    tour.visibility === 'public' &&
    tour.moderation_status === 'approved';
  const release = useQuery({
    queryKey: ['street-view-release', tour.id],
    enabled,
    queryFn: () => toursApi.getPublicTour(tour.id, { track: false }),
    retry: false,
    gcTime: 0,
    refetchInterval: 60000,
  });
  const generation = release.data?.release_generation;
  const room = release.data?.scenes.find(s => s.id === scene);
  if (
    !enabled ||
    !generation ||
    release.isError ||
    !room?.verified_capture ||
    !release.data?.is_public ||
    release.data?.visibility !== 'public'
  )
    return null;
  return (
    <Export
      key={generation + ':' + scene}
      client={id}
      tour={tour.id}
      scene={scene}
      generation={generation}
      title={room.title ?? scene}
    />
  );
}
function Export({
  client,
  tour,
  scene,
  generation,
  title,
}: {
  client: string;
  tour: string;
  scene: string;
  generation: string;
  title: string;
}) {
  const [ready, setReady] = useState(false);
  const [allowed, allow] = useState(false);
  const [pending, busy] = useState(false);
  const [photo, done] = useState('');
  const [issue, setIssue] = useState('');
  const [key] = useState(() => crypto.randomUUID());
  const lifetime = useRef<AbortController | null>(null);
  useEffect(() => {
    const task = new AbortController();
    lifetime.current = task;
    return () => task.abort();
  }, []);
  async function start() {
    if (!allowed || pending || photo) return;
    const signal = AbortSignal.any([accountSignal(), lifetime.current!.signal]);
    busy(true);
    setIssue('');
    try {
      if (!ready) {
        await loadClient();
        if (!signal.aborted) setReady(true);
        return;
      }
      const owner = supabaseAuth.getTokens()?.access_token;
      const service = oauth();
      if (!owner || !service) throw Error();
      const token = await new Promise<string>((resolve, reject) => {
        service
          .initTokenClient({
            client_id: client,
            scope: 'https://www.googleapis.com/auth/streetviewpublish',
            callback: response =>
              response.access_token ? resolve(response.access_token) : reject(Error()),
            error_callback: () => reject(Error()),
          })
          .requestAccessToken();
      });
      signal.throwIfAborted();
      const response = await fetch(
        API_BASE_URL + '/tours/' + encodeURIComponent(tour) + '/street-view',
        {
          signal,
          method: 'POST',
          redirect: 'error',
          headers: {
            Authorization: 'Bearer ' + owner,
            'X-Google-Access-Token': token,
            'Idempotency-Key': key,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            scene_id: scene,
            release_generation: generation,
            consent: true,
            external_publication_acknowledged: true,
          }),
        }
      );
      if (!response.ok) throw Error();
      const result = await response.json();
      if (!signal.aborted && result?.photo_id) done(result.photo_id);
    } catch {
      if (!signal.aborted)
        setIssue('Publication not confirmed. Check Google Street View before retrying.');
    } finally {
      if (!signal.aborted) busy(false);
    }
  }
  return (
    <details className="rounded-lg border p-4">
      <summary>Publish {title} on Google Street View</summary>
      {photo ? (
        <p>Google photo ID {photo}</p>
      ) : (
        <div className="grid max-w-lg gap-3 pt-3">
          <label>
            <input
              type="checkbox"
              checked={allowed}
              disabled={pending}
              onChange={e => allow(e.target.checked)}
            />{' '}
            I agree to publish this panorama, GPS location and capture time publicly on Google.
            Unpublishing this tour cannot remove Google’s copy. I must manage removal on Google.
          </label>
          <Button disabled={!allowed || pending} onClick={() => void start()}>
            {ready ? 'Authorise Google and publish' : 'Load Google sign-in'}
          </Button>
          {issue && <p role="alert">{issue}</p>}
        </div>
      )}
    </details>
  );
}
