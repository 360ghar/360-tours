import { useEffect, useMemo, useState } from 'react';
import { parseApiError } from '@/api/errors';
import type { SceneFromUpload } from '@/types';
import type { components } from '@/lib/api/schema.gen';
import { API_LIMITS } from '@/lib/api/limits.gen';
import { accountSignal } from '@/lib/accountStorage';
import {
  isSkippedPath,
  sceneTitleFromPath,
  sortPickedFiles,
  type PickedFile,
} from '@/lib/folderFiles';
import { checkPanoFile, panoContentType, type PanoCheck } from '@/lib/panoIntake';
import {
  abortTourUpload,
  accountResumeStore,
  fileFingerprint,
  TourUploadError,
  uploadTourFile,
  type PutTransport,
} from '@/lib/r2Upload';

type Schema = components['schemas'];
export type PanoRowStatus =
  'checking' | 'rejected' | 'queued' | 'uploading' | 'creating' | 'done' | 'error';
export interface PanoRow extends PickedFile {
  id: string;
  status: PanoRowStatus;
  progress: number;
  check: PanoCheck | null;
  error: { code: string; message: string } | null;
  retryable: boolean;
  sceneId: string | null;
  jobId: string | null;
}
interface Options {
  provenance: SceneFromUpload['provenance'];
  userId: number | undefined;
  transport?: PutTransport;
  concurrency?: number;
  generateTitles?: boolean;
  onAttached?: () => void;
  attach: (
    tourId: string,
    items: SceneFromUpload[],
    signal?: AbortSignal
  ) => Promise<Schema['SceneBatchDeriveResponse']>;
}
function failure(error: unknown) {
  const parsed = parseApiError(error);
  const code =
    (error instanceof TourUploadError ? (error.apiCode ?? error.code) : parsed.code) ??
    'UPLOAD_FAILED';
  const message =
    code === 'R2_NOT_CONFIGURED'
      ? 'Photo storage is not set up on the server yet. Try again later.'
      : (parsed.message ??
        (error instanceof Error ? error.message : 'Could not upload the photo.'));
  return { code, message };
}

function makeQueue(userId: number | undefined, notify: () => void) {
  const resume = accountResumeStore(userId);
  const owner = accountSignal();
  const controllers = new Map<string, AbortController>();
  let rows: PanoRow[] = [];
  let skippedCount = 0;
  let nextId = 0;
  let running = false;
  function update(id: string, patch: Partial<PanoRow>) {
    if (owner.aborted || !controllers.has(id)) return;
    rows = rows.map(row => (row.id === id ? { ...row, ...patch } : row));
    notify();
  }
  function addFiles(files: PickedFile[]) {
    if (owner.aborted || running) return;
    const seen = new Set(rows.map(r => fileFingerprint('', r.file, r.relativePath)));
    for (const entry of sortPickedFiles(files)) {
      const { file, relativePath } = entry;
      const fp = fileFingerprint('', file, relativePath);
      if (
        isSkippedPath(relativePath) ||
        seen.has(fp) ||
        (!panoContentType(file) && !/\.ins[pv]$/i.test(file.name))
      ) {
        skippedCount++;
        continue;
      }
      seen.add(fp);
      const id = String(++nextId);
      controllers.set(id, new AbortController());
      rows = [
        ...rows,
        {
          ...entry,
          id,
          status: 'queued',
          progress: 0,
          check: null,
          error: null,
          retryable: false,
          sceneId: null,
          jobId: null,
        },
      ];
    }
    notify();
  }
  async function remove(tourId: string | null, id: string) {
    const row = rows.find(r => r.id === id);
    if (!row) return;
    controllers.get(id)?.abort();
    controllers.delete(id);
    rows = rows.filter(r => r.id !== id);
    notify();
    if (tourId && !owner.aborted && row.status !== 'done')
      await abortTourUpload(tourId, row.file, resume, row.relativePath, owner);
  }
  async function run(tourId: string | null, opts: Options, selected: (r: PanoRow) => boolean) {
    if (userId == null || !tourId || running || owner.aborted) return;
    running = true;
    notify();
    const selectedRows = rows.filter(selected);
    const uploaded = new Map<string, string>();
    let cursor = 0;
    async function worker(tour: string) {
      while (cursor < selectedRows.length && !owner.aborted) {
        const { file, id, relativePath } = selectedRows[cursor++];
        const controller = controllers.get(id);
        if (!controller) continue;
        const signal = AbortSignal.any([owner, controller.signal]);
        try {
          update(id, { status: 'checking', error: null, retryable: false, progress: 0 });
          const check = await checkPanoFile(file);
          if (signal.aborted) continue;
          if (check.status === 'rejected') {
            update(id, { status: 'rejected', check, error: check });
            continue;
          }
          update(id, { status: 'uploading', check });
          const result = await uploadTourFile(tour, file, {
            kind: 'pano_original',
            contentType: panoContentType(file)!,
            signal,
            relativePath,
            resume,
            transport: opts.transport,
            retainForScene: true,
            onProgress: progress => update(id, { progress }),
          });
          uploaded.set(id, result.key);
        } catch (error) {
          update(id, { status: 'error', error: failure(error), retryable: true });
        }
      }
    }
    try {
      await Promise.all(
        Array.from(
          { length: Math.min(3, Math.max(1, opts.concurrency ?? 3), selectedRows.length) },
          () => worker(tourId)
        )
      );
      // Keep folder order even when later files finish first.
      const ready = selectedRows.filter(r => uploaded.has(r.id));
      for (let i = 0; i < ready.length && !owner.aborted; i += 50) {
        const batch = ready.slice(i, i + 50).filter(r => controllers.has(r.id));
        if (!batch.length) continue;
        try {
          const items = batch.map(({ id, file, relativePath }) => {
            const fp = fileFingerprint(tourId, file, relativePath);
            const saved = resume.load(fp);
            if (!saved || saved.key !== uploaded.get(id))
              throw Error('Upload receipt changed. Retry this photo.');
            // Once sent, a timeout can mean the server already attached this original.
            resume.save({ ...saved, stage: 'attaching' });
            update(id, { status: 'creating' });
            const title = sceneTitleFromPath(relativePath, API_LIMITS.scene.titleMax);
            return { original_key: saved.key, provenance: opts.provenance, ...(!opts.generateTitles && title ? { title } : {}) };
          });
          const response = await opts.attach(tourId, items, owner);
          if (owner.aborted) return;
          if (response.items.some(i => i.scene)) opts.onAttached?.();
          batch.forEach(({ id, file, relativePath }, index) => {
            // A closed dialog cannot show the acknowledgement. Keep the key for reselect.
            if (!controllers.has(id)) return;
            const item = response.items.find(
              x => x.index === index && x.original_key === items[index].original_key
            );
            if (!item?.scene || item.error) {
              update(id, {
                status: 'error',
                retryable: true,
                error: item?.error ?? failure(Error('No scene acknowledgement. Retry this photo.')),
              });
              return;
            }
            const fp = fileFingerprint(tourId, file, relativePath);
            if (resume.load(fp)?.key === item.original_key) resume.clear(fp);
            update(id, { status: 'done', sceneId: item.scene.id, jobId: item.job?.id ?? null });
          });
        } catch (error) {
          for (const { id } of batch)
            update(id, { status: 'error', retryable: true, error: failure(error) });
        }
      }
    } finally {
      running = false;
      notify();
    }
  }
  return {
    snapshot: () => ({
      rows,
      skippedCount,
      isBusy: running,
      doneCount: rows.filter(r => r.status === 'done').length,
    }),
    addFiles,
    run,
    remove,
    stop: () => {
      controllers.forEach(c => c.abort());
      controllers.clear();
      rows = [];
      skippedCount = 0;
    },
  };
}

export function usePanoUploadQueue(tourId: string | null, options: Options) {
  const [, render] = useState(0);
  const queue = useMemo(
    () => makeQueue(options.userId, () => render(n => n + 1)),
    [options.userId]
  );
  useEffect(() => () => queue.stop(), [queue]);
  const snapshot = queue.snapshot();
  return {
    ...snapshot,
    addFiles: queue.addFiles,
    snapshot: queue.snapshot,
    start: (id = tourId) => queue.run(id, options, r => r.status === 'queued'),
    retry: (id: string) => queue.run(tourId, options, r => r.id === id && r.retryable),
    retryFailed: () => queue.run(tourId, options, r => r.retryable),
    remove: (id: string) => queue.remove(tourId, id),
    cancelAll: async () => {
      await Promise.all(queue.snapshot().rows.map(r => queue.remove(tourId, r.id)));
    },
  };
}
