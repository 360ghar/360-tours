import { useEffect, useRef, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate, Link } from 'react-router-dom';
import { QUERY_KEYS } from '@/constants';
import { apiClient } from '@/api/client';
import { toursApi } from '@/api/tours';
import { errorText } from '@/api/errors';
import { accountSignal } from '@/lib/accountStorage';
import { Button, Input } from '@/components/ui';
import type { PlanModelResponse } from '@/types';
import type { components } from '@/lib/api/schema.gen';
type Attempt = { title: string; key: string; model: PlanModelResponse };
export function CloneUnit({ tour }: { tour: string }) {
  const [attempt, save] = useState<Attempt>();
  const [draft, setDraft] = useState('');

  const navigate = useNavigate();
  const client = useQueryClient();
  const mount = useRef<AbortController | null>(null);
  useEffect(() => {
    const task = new AbortController();
    mount.current = task;
    return () => task.abort();
  }, []);
  const mutation = useMutation({
    mutationFn: async (title: string) => {
      const signal = AbortSignal.any([accountSignal(), mount.current!.signal]);
      signal.throwIfAborted();
      let current = attempt;
      if (!current) {
        const model = await toursApi.getPlanModel(tour, 0);
        signal.throwIfAborted();
        if (!model?.verified) throw Error('Confirm the first floor plan before creating a unit.');
        current = { title, key: crypto.randomUUID(), model };
        save(current);
      }
      const destination =
        draft ||
        (
          await toursApi.createTour(
            { title: current.title, visibility: 'private', source_mode: 'floor_plan' },
            current.key
          )
        ).id;
      signal.throwIfAborted();
      setDraft(destination);
      void client.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
      // A lost PUT response or another editor can leave a plan here. Never overwrite one.
      const existing = await toursApi.getPlanModel(destination, 0);
      signal.throwIfAborted();
      if (!existing) {
        const body: components['schemas']['PlanModelPut'] = {
          plan: current.model.plan,
          expected_updated_at: null,
          source: current.model.source,
          floor_index: 0,
        };
        await apiClient.put('/tours/' + destination + '/plan-model', body, { signal });
        signal.throwIfAborted();
      }
      void client.invalidateQueries({ queryKey: [QUERY_KEYS.PLAN_MODEL, destination, 0] });
      navigate('/tours/' + destination + '?review=plan');
    },
  });
  return (
    <details className="rounded-lg border p-4">
      <summary className="cursor-pointer">Create another unit from this layout</summary>
      <form
        className="mt-3 grid max-w-md gap-3"
        onSubmit={e => {
          e.preventDefault();
          if (!mutation.isPending)
            mutation.mutate(
              attempt?.title ?? String(new FormData(e.currentTarget).get('title')).trim()
            );
        }}
      >
        <p>
          Copy the confirmed first-floor geometry to a private draft. Review the new plan before
          building. Media and listing details stay with this tour.
        </p>
        <Input
          label="New unit title"
          required
          name="title"
          minLength={3}
          maxLength={100}
          pattern=".*\S.*"
          readOnly={!!attempt}
        />
        {mutation.isError && (
          <p role="alert">{errorText(mutation.error, mutation.error.message)}</p>
        )}
        {draft && <Link to={'/tours/' + draft}>Open created draft</Link>}
        <Button type="submit" disabled={mutation.isPending}>
          {attempt ? 'Resume unit copy' : 'Create private unit'}
        </Button>
      </form>
    </details>
  );
}
