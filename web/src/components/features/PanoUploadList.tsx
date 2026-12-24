import { PanoramaSource } from '@/components/features/PanoramaSource';
import type { SceneFromUpload } from '@/types';
import { useEffect, useRef, useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { FolderOpen, Images, X } from 'lucide-react';
import { toursApi } from '@/api';
import { Button, Progress } from '@/components/ui';
import { QUERY_KEYS } from '@/constants';
import { usePanoUploadQueue } from '@/hooks/usePanoUploadQueue';
import { filesFromList, filesFromDataTransfer } from '@/lib/folderFiles';
import { SCENE_UPLOAD_ACCEPT_ATTRIBUTE } from '@/lib/sceneUpload';
import { useAuthStore } from '@/stores';

interface Props {
  tourId: string;
  readyWorld?: boolean;
  onContinue?: () => void;
  onBusy?: (busy: boolean) => void;
  onBack?: () => void;
}

export function PanoUploadList(props: Props) {
  const userId = useAuthStore(s => s.user?.id);
  return <Selection key={JSON.stringify([userId, props.tourId])} {...props} />;
}

function Selection({ tourId, readyWorld, onContinue, onBack, onBusy }: Props) {
  const userId = useAuthStore(s => s.user?.id);
  const client = useQueryClient();
  const [consent, setConsent] = useState(false);
  const [dropError, setDropError] = useState(false);
  const [reading, setReading] = useState(false);
  const files = useRef<HTMLInputElement>(null);
  const folder = useRef<HTMLInputElement>(null);
  const [provenance, setProvenance] = useState<SceneFromUpload['provenance']>('camera_360');
  const queue = usePanoUploadQueue(tourId, {
    provenance,
    userId,
    attach: toursApi.createScenesFromUploads,
    onAttached: refresh,
  });
  const { rows, isBusy, doneCount, skippedCount } = queue;
  const pending = rows.filter(r => r.status === 'queued').length;
  const busy = isBusy || reading;
  const hasBatch = pending > 0 || isBusy || rows.some(row => row.retryable);
  useEffect(() => {
    onBusy?.(busy);
  }, [busy, onBusy]);
  const canSend = userId != null && consent && !busy;
  function refresh() {
    for (const queryKey of [
      [QUERY_KEYS.SCENES, tourId],
      [QUERY_KEYS.TOUR, tourId],
      [QUERY_KEYS.TOURS],
    ]) {
      void client.invalidateQueries({ queryKey });
    }
  }
  function pick(event: React.ChangeEvent<HTMLInputElement>) {
    setConsent(false);
    if (event.target.files) queue.addFiles(filesFromList(event.target.files));
    event.target.value = '';
  }
  async function drop(event: React.DragEvent) {
    event.preventDefault();
    if (busy) return;
    setConsent(false);
    setReading(true);
    setDropError(false);
    try {
      queue.addFiles(await filesFromDataTransfer(event.dataTransfer));
    } catch {
      setDropError(true);
    } finally {
      setReading(false);
    }
  }
  return (
    <div className="space-y-4">
      <PanoramaSource
        value={provenance}
        disabled={reading || hasBatch}
        onChange={source => {
          setProvenance(source);
          setConsent(false);
        }}
      />
      <div
        onDragOver={e => e.preventDefault()}
        onDrop={drop}
        className="rounded-xl border-2 border-dashed border-[var(--color-border)] p-5 text-center"
      >
        <input
          ref={files}
          type="file"
          multiple
          hidden
          accept={SCENE_UPLOAD_ACCEPT_ATTRIBUTE}
          onChange={pick}
        />
        <input
          ref={node => {
            folder.current = node;
            node?.setAttribute('webkitdirectory', '');
          }}
          type="file"
          multiple
          hidden
          onChange={pick}
        />
        <div className="flex flex-wrap justify-center gap-2">
          <Button disabled={busy} variant="outline" onClick={() => files.current?.click()}>
            <Images size={16} />
            Choose files
          </Button>
          <Button disabled={busy} variant="outline" onClick={() => folder.current?.click()}>
            <FolderOpen size={16} />
            Choose folder
          </Button>
        </div>
        <p className="mt-3 text-sm text-[var(--color-text-muted)]">
          Drop 360° photos or folders here. JPEG, PNG, WebP, HEIC or HEIF, up to 200 MiB each.
        </p>
      </div>
      {dropError && <p role="alert">Could not read the folder. Choose the photos directly.</p>}
      {skippedCount > 0 && (
        <p role="status">
          {skippedCount} {skippedCount === 1 ? 'file' : 'files'} skipped
        </p>
      )}
      {rows.length > 0 && (
        <>
          <p aria-live="polite">
            {rows.length} {rows.length === 1 ? 'file' : 'files'} selected · {doneCount} uploaded
          </p>
          <ul className="max-h-60 space-y-2 overflow-y-auto">
            {rows.map(row => (
              <li
                role="group"
                aria-label={row.file.name}
                key={row.id}
                className="flex items-center gap-2 rounded-lg border border-[var(--color-border)] p-3 text-sm"
              >
                <div className="min-w-0 flex-1">
                  <p className="break-all font-medium">{row.relativePath}</p>
                  {row.check?.status === 'partial' && <p>Partial panorama</p>}
                  {row.error ? (
                    <p role="alert" className="text-[var(--color-danger-600)]">
                      {row.error.message}
                    </p>
                  ) : (
                    <p>{row.status === 'done' ? 'Uploaded for processing' : row.status}</p>
                  )}
                  {row.status === 'uploading' && (
                    <Progress value={Math.round(row.progress * 100)} />
                  )}
                </div>
                {row.retryable && (
                  <Button
                    size="sm"
                    variant="outline"
                    disabled={!canSend}
                    aria-label={'Retry ' + row.file.name}
                    onClick={() => void queue.retry(row.id)}
                  >
                    Retry
                  </Button>
                )}
                {row.status !== 'done' && row.status !== 'creating' && (
                  <Button
                    variant="ghost"
                    size="icon"
                    aria-label={'Remove ' + row.file.name}
                    onClick={() => void queue.remove(row.id)}
                  >
                    <X size={16} />
                  </Button>
                )}
              </li>
            ))}
          </ul>
          {hasBatch && (
            <label className="flex items-start gap-2 text-sm">
              <input
                type="checkbox"
                disabled={busy}
                checked={consent}
                onChange={e => setConsent(e.target.checked)}
              />
              The source above matches these photos. I have permission to upload them and consent to processing faces and licence
              plates for blurring. EXIF location may become public. I can delete the tour and its
              files from My Tours.
            </label>
          )}
          {!busy && !pending && !doneCount && <p>No scenes were uploaded</p>}
        </>
      )}
      <div className="flex flex-wrap items-center justify-end gap-2">
        {onBack && (
          <Button disabled={busy} variant="outline" onClick={onBack}>
            Edit Info
          </Button>
        )}
        {pending > 0 && (
          <Button disabled={!canSend} onClick={() => void queue.start()}>
            Upload {pending} {pending === 1 ? 'file' : 'files'}
          </Button>
        )}
        {rows.some(r => r.retryable) && (
          <Button disabled={!canSend} onClick={() => void queue.retryFailed()}>
            Retry failed uploads
          </Button>
        )}
        {onContinue &&
          !busy &&
          !pending &&
          (readyWorld || doneCount > 0 ? (
            <Button data-testid="continue-to-editor" onClick={onContinue}>
              Continue to Editor
            </Button>
          ) : (
            <p data-testid="upload-continue-hint">Upload a panorama to open the editor.</p>
          ))}
      </div>
    </div>
  );
}
