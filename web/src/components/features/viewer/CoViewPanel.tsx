import { useState, useEffect, useRef } from 'react';
import { useQuery } from '@tanstack/react-query';
import { toursApi } from '@/api/tours';
import { useAuthStore } from '@/stores';
import type { PublicTour, Tour } from '@/types';
import { coView, coViewUrl, invitationFor, dismissInvitation } from '@/lib/coView';
import { copyToClipboard } from '@/utils/copyToClipboard';
import { Button } from '@/components/ui';
type Props = { scene: string; select: (id: string) => void };
export function HostPanel({ tour, scene, select }: Props & { tour: Tour }) {
  const user = useAuthStore(s => s.user?.id);
  const enabled =
    user != null &&
    tour.user_id === user &&
    tour.status === 'published' &&
    tour.visibility !== 'private';
  const [opened, open] = useState(false);
  const query = useQuery({
    queryKey: ['co-view-release', tour.id],
    queryFn: () => toursApi.getPublicTour(tour.id, { track: false }),
    gcTime: 0,
    retry: false,
    enabled: enabled && opened,
    refetchInterval: 60000,
  });
  if (!enabled) return null;
  if (!opened)
    return (
      <Button variant="outline" onClick={() => open(true)}>
        Lead a live tour
      </Button>
    );
  const release = query.data;
  return (
    <section className="space-y-3 rounded-xl border p-4">
      {query.isLoading ? (
        <p role="status">Checking the published rooms…</p>
      ) : query.isError ||
        !release?.release_generation ||
        release.id !== tour.id ||
        !release.scenes.some(s => s.id === scene) ? (
        <p role="alert">Select a currently published room and reopen this panel.</p>
      ) : (
        <Panel
          key={user + ':' + release.id + ':' + release.release_generation}
          release={release}
          scene={scene}
          select={select}
        />
      )}
      <button className="underline" onClick={() => open(false)}>
        Close live panel and disconnect
      </button>
    </section>
  );
}
export function GuestPanel({ release, scene, select }: Props & { release: PublicTour }) {
  const invite = invitationFor(release.id);
  if (!invite || !release.release_generation) return null;
  return (
    <aside className="absolute inset-x-3 bottom-32 z-30 empty:hidden mx-auto max-w-sm rounded-xl bg-slate-950/95 p-3 text-sm text-white shadow-lg">
      <Panel
        key={release.id + ':' + release.release_generation}
        release={release}
        scene={scene}
        select={select}
        invite={invite}
      />
    </aside>
  );
}
function Panel({
  release,
  scene,
  select,
  invite,
}: Props & { release: PublicTour; invite?: string }) {
  const current = useRef<ReturnType<typeof coView> | null>(null);
  const [status, setStatus] = useState('idle');
  const [notice, message] = useState('');
  const [url, setURL] = useState('');
  const [expiry, setExpiry] = useState('');
  const [dismissed, dismiss] = useState(false);
  useEffect(
    () => () => {
      current.current?.stop();
      current.current = null;
    },
    []
  );
  useEffect(() => {
    if (status === 'live') current.current?.room(scene);
  }, [scene, status]);
  function leave(reason: string) {
    current.current?.stop();
    current.current = null;
    setStatus('idle');
    message(reason);
    setURL('');
  }
  function start() {
    if (current.current || !release.release_generation) return;
    setStatus('connecting');
    message('');
    try {
      const rooms = new Set(
        release.scenes.filter(s => s.tour_id === release.id && s.image_url).map(s => s.id)
      );
      current.current = coView(
        release.id,
        release.release_generation,
        rooms,
        invite ? { role: 'viewer', invite } : { role: 'host', scene },
        {
          ready: (code, seconds) => {
            if (code && seconds) {
              setURL(coViewUrl(release.id, code));
              setExpiry(new Date(Date.now() + seconds * 1000).toLocaleTimeString());
            }
            setStatus('live');
          },
          follow: select,
          closed: leave,
        }
      );
    } catch {
      leave('Live viewing is unavailable for this room.');
    }
  }
  if (dismissed) return null;
  const live = status === 'live';
  return (
    <div className={live && invite ? 'flex items-center justify-between gap-2' : 'grid gap-2'}>
      <p role="status" aria-live="polite">
        {status === 'connecting'
          ? 'Connecting…'
          : live
            ? invite
              ? 'Following the host’s rooms'
              : 'Leading · invitation expires at ' + expiry
            : invite
              ? 'Join to follow the host’s room changes. Your camera and microphone stay off.'
              : 'Lead visitors through the released rooms. Only share the private link with invited viewers.'}{' '}
        {notice}
      </p>
      {url && (
        <>
          <Button
            onClick={async () => {
              const active = current.current;
              const copied = await copyToClipboard(url);
              if (active && active === current.current)
                message(copied ? 'Invitation copied.' : 'Clipboard unavailable. Try again.');
            }}
          >
            Copy private invitation
          </Button>
          <label>
            Live room{' '}
            <select
              className="rounded border p-2"
              value={scene}
              onChange={e => select(e.target.value)}
            >
              {release.scenes.map((room, index) => (
                <option key={room.id} value={room.id}>
                  {room.title || 'Room ' + (index + 1)}
                </option>
              ))}
            </select>
          </label>
        </>
      )}
      <div className="flex gap-4">
        {status === 'idle' ? (
          <Button onClick={start}>{invite ? 'Join live tour' : 'Start live tour'}</Button>
        ) : (
          <Button onClick={() => leave('Disconnected.')}>
            {invite ? 'Leave live tour' : 'End live tour'}
          </Button>
        )}
        {invite && status === 'idle' && (
          <button
            onClick={() => {
              dismissInvitation();
              dismiss(true);
            }}
          >
            Dismiss
          </button>
        )}
      </div>
    </div>
  );
}
