import { useRef, useState } from 'react';
import { useInfiniteQuery, useMutation } from '@tanstack/react-query';
import { publication } from '@/api/tourPublication';
import { errorText } from '@/api/errors';
import { accountSignal } from '@/lib/accountStorage';
import { useAuthStore } from '@/stores';
import { Button } from '@/components/ui';

type LinkOptions = { tour: string; property?: number | null; revokeOnly?: boolean };
export function RecipientLinks({ tour, property, revokeOnly }: LinkOptions) {
  const owner = useAuthStore(s => s.user?.id);
  if (owner == null) return null;
  return (
    <Links
      key={owner + ':' + tour}
      tour={tour}
      property={property}
      owner={owner}
      revokeOnly={revokeOnly}
    />
  );
}
function Links({ tour, property, owner, revokeOnly }: LinkOptions & { owner: number }) {
  const key = useRef<string | null>(null);
  const signal = accountSignal();
  const [open, setOpen] = useState(false);
  const [notice, setNotice] = useState('');
  const [fresh, setFresh] = useState<string>();
  const links = useInfiniteQuery({
    queryKey: ['recipient-links', owner, tour],
    initialPageParam: null as string | null,
    queryFn: ({ pageParam }) => publication.list(tour, pageParam),
    getNextPageParam: last => last.next_cursor ?? undefined,
    enabled: open,
    gcTime: 0,
  });
  const change = useMutation({
    mutationFn: async (action: () => Promise<void>) => {
      signal.throwIfAborted();
      setNotice('');
      await action();
    },
  });
  const busy = change.isPending || links.isFetching;
  function create() {
    change.mutate(async () => {
      key.current ??= crypto.randomUUID();
      const created = await publication.link(tour, key.current);
      signal.throwIfAborted();
      key.current = null;
      setFresh(created.id);
      await links.refetch();
    });
  }
  return (
    <div className="space-y-2 rounded-lg border p-3 text-sm">
      <button
        className="font-semibold underline"
        aria-expanded={open}
        onClick={() => setOpen(!open)}
      >
        {revokeOnly ? 'Manage previous recipient links' : 'WhatsApp recipient links'}
      </button>
      {open && (
        <>
          {revokeOnly ? (
            <p>Revoke links you no longer want to work when the tour is available again.</p>
          ) : (
            <>
              <p>
                Create one link per recipient. Opens count consenting sessions, including forwarded
                links.
              </p>
              <Button disabled={busy} onClick={create}>
                Create a link
              </Button>
            </>
          )}
          {links.isError && (
            <button onClick={() => void links.refetch()}>Retry loading links</button>
          )}
          {links.data?.pages[0]?.items.length === 0 && <p>No recipient links yet.</p>}
          <ul className="max-h-40 overflow-auto">
            {links.data?.pages
              .flatMap(page => page.items)
              .map(link => (
                <li key={link.id} className="flex flex-wrap items-center gap-2 border-b py-2">
                  <span>
                    {fresh === link.id ? 'New · ' : ''}
                    {link.code.slice(-6)} · {link.opens} opens
                  </span>
                  {link.revoked_at ? (
                    'Revoked'
                  ) : (
                    <>
                      {!revokeOnly && (
                        <a
                          className="underline"
                          target="_blank"
                          rel="noopener noreferrer"
                          href={'https://wa.me/?text=' + encodeURIComponent(link.url)}
                        >
                          WhatsApp
                        </a>
                      )}
                      <button
                        className="underline"
                        disabled={busy}
                        onClick={() =>
                          change.mutate(async () => {
                            await publication.revoke(tour, link.id);
                            signal.throwIfAborted();
                            await links.refetch();
                          })
                        }
                      >
                        Revoke
                      </button>
                    </>
                  )}
                </li>
              ))}
          </ul>
          {links.hasNextPage && (
            <button disabled={busy} onClick={() => void links.fetchNextPage()}>
              More links
            </button>
          )}
        </>
      )}
      {!revokeOnly && property != null && (
        <div className="flex flex-wrap gap-2">
          {[tour, null].map(id => (
            <Button
              key={id ?? 'auto'}
              variant="outline"
              size="sm"
              disabled={busy}
              onClick={() =>
                change.mutate(async () => {
                  await publication.feature(property, id);
                  signal.throwIfAborted();
                  setNotice('Property gallery updated.');
                })
              }
            >
              {id ? 'Feature on property' : 'Use latest tour'}
            </Button>
          ))}
        </div>
      )}
      {notice && <p role="status">{notice}</p>}
      {change.isError && (
        <p role="alert">{errorText(change.error, 'Could not save. Please retry.')}</p>
      )}
    </div>
  );
}
