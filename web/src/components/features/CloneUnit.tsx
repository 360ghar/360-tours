import { useEffect, useRef, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate, Link } from 'react-router-dom';
import { z } from 'zod';
import { QUERY_KEYS } from '@/constants';
import { apiClient } from '@/api/client';
import { toursApi } from '@/api/tours';
import { errorText } from '@/api/errors';
import {
  accountSignal,
  readAccountItem,
  removeAccountItem,
  writeAccountItem,
} from '@/lib/accountStorage';
import { unitCopy } from '@/lib/unitCopy';
import { Button, Input } from '@/components/ui';
import { useAuthStore } from '@/stores';

const receipt = z.strictObject({
  title: z.string().min(3).max(100),
  key: z.uuid(),
  mirror: z.boolean(),
  revision: z.string().min(1),
});
type Attempt = z.infer<typeof receipt>;
// Keep the same request across component remounts even if session storage is blocked.
// Signing out expires the account signal, so a later owner cannot resume this request.
const fallback = new WeakMap<AbortSignal, Map<string, Attempt>>();

function pending(user: number, scope: string): Attempt | 'invalid' | null {
  const memory = fallback.get(accountSignal())?.get(user + ':' + scope);
  if (memory) return memory;
  const raw = readAccountItem('aiPendingJob', user, scope);
  if (raw === null) return null;
  try {
    return receipt.parse(JSON.parse(raw));
  } catch {
    return 'invalid';
  }
}

export function CloneUnit({ tour }: { tour: string }) {
  const user = useAuthStore(s => s.user?.id);
  return user ? <UnitForm key={user + ':' + tour} tour={tour} user={user} /> : null;
}

function UnitForm({ tour, user }: { tour: string; user: number }) {
  const scope = 'unit-copy:' + tour;
  const [saved, save] = useState(() => pending(user, scope));
  const attempt = saved === 'invalid' ? null : saved;
  const [draft, setDraft] = useState('');
  const navigate = useNavigate();
  const client = useQueryClient();
  const mount = useRef<AbortController | null>(null);
  const [owner] = useState(accountSignal);
  const memoryKey = user + ':' + scope;
  const [temporary, markTemporary] = useState(
    () => !!attempt && readAccountItem('aiPendingJob', user, scope) !== JSON.stringify(attempt)
  );
  function clearRetry() {
    fallback.get(owner)?.delete(memoryKey);
    removeAccountItem('aiPendingJob', user, scope);
  }
  const submitting = useRef(false);
  useEffect(() => {
    const task = new AbortController();
    mount.current = task;
    return () => task.abort();
  }, []);
  const mutation = useMutation({
    onSettled() {
      submitting.current = false;
    },
    mutationFn: async (data: FormData) => {
      const signal = AbortSignal.any([owner, mount.current!.signal]);
      signal.throwIfAborted();
      async function hasPlan(id: string) {
        const existing = await toursApi.getPlanModel(id, 0);
        signal.throwIfAborted();
        return !!existing;
      }
      function finish(id: string) {
        signal.throwIfAborted();
        clearRetry();
        void client.invalidateQueries({ queryKey: [QUERY_KEYS.PLAN_MODEL, id, 0] });
        navigate('/tours/' + id + '?review=plan');
      }
      // A lost PUT response or another editor can leave a plan here. Never overwrite one.
      if (draft && (await hasPlan(draft))) return finish(draft);

      // Recheck the source on every write attempt, even without leaving this page.
      const model = await toursApi.getPlanModel(tour, 0);
      signal.throwIfAborted();
      if (!model?.verified) throw Error('Confirm the first floor plan before creating a unit.');
      if (attempt && attempt.revision !== model.updated_at)
        throw Error('The original plan changed. Check your drafts before starting another copy.');
      const mirror = attempt?.mirror ?? data.has('mirror');
      const plan = unitCopy(model, mirror);
      let current = attempt;
      if (!current) {
        const title = String(data.get('title') ?? '').trim();
        if (title.length < 3) throw Error('Enter a title of at least three characters.');
        current = { title, key: crypto.randomUUID(), mirror, revision: model.updated_at };
        // A lost create response can be replayed in this tab. Never store the plan or media.
        const value = JSON.stringify(current);
        writeAccountItem('aiPendingJob', user, value, scope);
        markTemporary(readAccountItem('aiPendingJob', user, scope) !== value);
        save(current);
      }
      const memory = fallback.get(owner) ?? new Map<string, Attempt>();
      fallback.set(owner, memory);
      memory.set(memoryKey, current);
      const unit = draft
        ? await toursApi.getTour(draft)
        : await toursApi.createTour(
            { title: current.title, visibility: 'private', source_mode: 'floor_plan' },
            current.key
          );
      signal.throwIfAborted();
      if (
        !unit.id ||
        (draft && unit.id !== draft) ||
        unit.status !== 'draft' ||
        unit.visibility !== 'private'
      )
        throw Error('The new unit is no longer a private draft. Check your tours.');
      if (!draft) {
        setDraft(unit.id);
        void client.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
        if (await hasPlan(unit.id)) return finish(unit.id);
      }
      signal.throwIfAborted();
      await apiClient.put('/tours/' + unit.id + '/plan-model', plan, { signal });
      finish(unit.id);
    },
  });
  return (
    <details className="rounded-lg border p-4">
      <summary className="cursor-pointer">Create another unit from this layout</summary>
      <form
        key={attempt?.key ?? 'new'}
        className="mt-3 grid max-w-md gap-3"
        onSubmit={e => {
          e.preventDefault();
          if (submitting.current || saved === 'invalid') return;
          submitting.current = true;
          mutation.mutate(new FormData(e.currentTarget));
        }}
      >
        <p>
          Copy the confirmed first-floor layout and furniture to a private draft. Review the new
          plan before building. Media and listing details stay with this tour.
        </p>
        <Input
          label="New unit title"
          required
          name="title"
          minLength={3}
          maxLength={100}
          pattern=".*\S.*"
          defaultValue={attempt?.title}
          readOnly={!!saved || mutation.isPending}
        />
        <label className="flex items-start gap-2">
          <input
            type="checkbox"
            name="mirror"
            className="mt-1"
            defaultChecked={attempt?.mirror ?? false}
            disabled={!!saved || mutation.isPending}
          />
          <span>
            Mirror left and right, including furniture and the north arrow. Check north and door
            swings in the new unit.
          </span>
        </label>
        {attempt && temporary && (
          <p role="status">Storage is unavailable. Retry before reloading or closing this tab.</p>
        )}
        {saved === 'invalid' && (
          <p role="alert">
            The saved retry is unreadable. Check your drafts before creating another unit.
          </p>
        )}
        {mutation.isError && (
          <p role="alert">{errorText(mutation.error, mutation.error.message)}</p>
        )}
        {draft && <Link to={'/tours/' + draft}>Open created draft</Link>}
        <Button type="submit" disabled={mutation.isPending || saved === 'invalid'}>
          {attempt ? 'Resume unit copy' : 'Create private unit'}
        </Button>
        {saved && !mutation.isPending && (
          <button
            type="button"
            className="underline"
            onClick={() => {
              clearRetry();
              save(null);
              setDraft('');
              mutation.reset();
            }}
          >
            Forget retry and keep any created draft
          </button>
        )}
      </form>
    </details>
  );
}
