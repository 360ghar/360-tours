import { useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { Button } from '@/components/ui';
import { errorText } from '@/api/errors';
import { QUERY_KEYS } from '@/constants';
import { useAuthStore } from '@/stores';
import { accountSignal } from '@/lib/accountStorage';
import { submitBuild, currentBuild, stageScope, clearBuild } from '@/lib/tourBuild';
import { AIJobStatus } from './ai/AIJobStatus';
import type { Scene } from '@/types';
export function StageRoom({ scene }: { scene: Scene }) {
  const user = useAuthStore(s => s.user?.id);
  const web = scene.assets?.web;
  if (!user || !scene.is_processed || web?.width !== 4096 || web.height !== 2048) return null;
  return <Stage key={user + ':' + scene.id + ':' + scene.updated_at} user={user} scene={scene} />;
}
function Stage({ scene, user }: { scene: Scene; user: number }) {
  const client = useQueryClient();
  const scope = stageScope(scene.tour_id, scene.id);
  const [job, setJob] = useState(() => currentBuild(user, scope)?.job?.job_id);
  const [checkFailed, setCheckFailed] = useState(false);
  const [approved, allow] = useState(false);
  const [message, setMessage] = useState('');
  const owner = accountSignal();
  const request = useMutation({
    mutationFn: async (data: FormData) => {
      owner.throwIfAborted();
      if (!approved) throw Error('Consent required.');
      const style = data.get('style');
      const result = await submitBuild(user, scene.tour_id, {
        scene_id: scene.id,
        mode: data.get('mode') === 'stage' ? 'stage' : 'declutter',
        style: style === 'premium' || style === 'minimal' ? style : 'modern',
        consent: true,
      });
      if (!owner.aborted) setJob(result.job_id);
    },
  });
  function finish(success: boolean) {
    if (!job || owner.aborted) return;
    clearBuild(user, scope, job);
    setJob(undefined);
    allow(false);
    setMessage(
      success
        ? 'Processing complete. Review the room styles before publishing.'
        : 'The room edit did not finish.'
    );
    for (const key of [QUERY_KEYS.TOUR, QUERY_KEYS.SCENES])
      void client.invalidateQueries({ queryKey: [key, scene.tour_id] });
  }
  // A failed status lookup cannot prove a paid build has stopped. Keep
  // its receipt and retry the same job instead of submitting a new one.
  if (job && checkFailed)
    return (
      <div role="alert">
        Could not check the room edit.
        <Button type="button" variant="outline" onClick={() => setCheckFailed(false)}>
          Retry status
        </Button>
      </div>
    );
  if (job)
    return (
      <AIJobStatus
        jobId={job}
        onComplete={() => finish(true)}
        onCancel={() => finish(false)}
        onError={j => {
          if (j?.status === 'failed' || j?.status === 'cancelled') finish(false);
          else setCheckFailed(true);
        }}
      />
    );
  return (
    <details className="rounded-lg border p-4">
      <summary className="cursor-pointer">AI staging for {scene.title || 'this room'}</summary>
      <form
        onSubmit={e => {
          e.preventDefault();
          if (approved && !request.isPending) request.mutate(new FormData(e.currentTarget));
        }}
      >
        <fieldset disabled={request.isPending} className="mt-3 grid max-w-md gap-3">
          <label>
            Edit{' '}
            <select name="mode" className="rounded border p-2" onChange={() => allow(false)}>
              <option value="stage">Stage room</option>
              <option value="declutter">Declutter</option>
            </select>
          </label>
          <label>
            Style{' '}
            <select name="style" className="rounded border p-2" onChange={() => allow(false)}>
              <option value="modern">Modern</option>
              <option value="minimal">Minimal</option>
              <option value="premium">Premium</option>
            </select>
          </label>
          <label>
            <input
              type="checkbox"
              required
              checked={approved}
              onChange={e => allow(e.target.checked)}
            />{' '}
            I consent to AI editing and applicable credit charges. Buyers can compare the labelled
            edit with the base room.
          </label>
          <Button disabled={!approved} type="submit">
            Create room style
          </Button>
          {request.isError && <p role="alert">{errorText(request.error, request.error.message)}</p>}
          {message && <p role="status">{message}</p>}
        </fieldset>
      </form>
    </details>
  );
}
