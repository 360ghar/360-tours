import { PanoramaSource } from '@/components/features/PanoramaSource';
import type { SceneFromUpload } from '@/types';
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Sparkles, FolderOpen, Images } from 'lucide-react';
import { useQueryClient } from '@tanstack/react-query';
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
  DialogFooter,
  Button,
  Input,
  Textarea,
  Label,
  Progress,
} from '@/components/ui';
import { aiApi, toursApi, readTourGenerationResult, type GeneratedTourSummary } from '@/api';
import { errorText, parseApiError } from '@/api/errors';
import { QUERY_KEYS } from '@/constants';
import { useAuthStore, confirm } from '@/stores';
import { usePanoUploadQueue } from '@/hooks/usePanoUploadQueue';
import { filesFromList, filesFromDataTransfer } from '@/lib/folderFiles';
import { SCENE_UPLOAD_ACCEPT_ATTRIBUTE } from '@/lib/sceneUpload';
import { sceneProcessingState, describeSceneFailure } from '@/lib/sceneState';
import { accountGeneration, accountSignal } from '@/lib/accountStorage';
import {
  readAssembly,
  saveAssembly,
  clearAssembly,
  cancelAssembly,
  type PendingAssembly,
} from '@/lib/tourAssembly';
import { API_LIMITS } from '@/lib/api/limits.gen';
import type { Scene, AIProcessingJob } from '@/types';
import { AssemblyReview } from './AssemblyReview';

interface AITourWizardProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onComplete: (tourId: string) => void;
  propertyId?: number | null;
}
const optionsLabels = {
  generate_titles: 'Generate scene titles',
  generate_descriptions: 'Generate descriptions',
  hotspots: 'Place hotspots',
  positions: 'Estimate positions',
  plan: 'Estimate floor plan',
};
const steps = ['Upload', 'Details', 'Options', 'Processing', 'Review'] as const;
const wait = () => new Promise<void>(resolve => window.setTimeout(resolve, 3000));

export function AITourWizard(props: AITourWizardProps) {
  const owner = useAuthStore(s => s.user?.id);
  // Discard the old result and its sketch action even if storage is purged
  // before the auth store reports a different user (or the same user returns).
  const generation = useSyncExternalStore(notify => {
    const signal = accountSignal();
    signal.addEventListener('abort', notify);
    return () => signal.removeEventListener('abort', notify);
  }, accountGeneration);
  return props.open && owner != null ? (
    <Wizard key={`${owner}:${generation}`} owner={owner} {...props} />
  ) : null;
}

function Wizard({
  owner,
  propertyId,
  onOpenChange,
  onComplete,
}: AITourWizardProps & { owner: number }) {
  const client = useQueryClient();
  const [initial] = useState(() => readAssembly(owner));
  const [step, setStep] = useState<(typeof steps)[number]>(initial ? 'Processing' : 'Upload');
  const [tourId, setTourId] = useState(initial?.tourId ?? null);
  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [options, setOptions] = useState({
    generate_titles: true,
    generate_descriptions: true,
    hotspots: true,
    positions: true,
    plan: true,
  });
  const [consent, setConsent] = useState(false);
  const [message, setMessage] = useState(initial ? 'Checking job…' : '');
  const [progress, setProgress] = useState(0);
  const [error, setError] = useState('');
  const [warning, setWarning] = useState('');
  const [result, setResult] = useState<GeneratedTourSummary | null>(null);
  const [candidates, setCandidates] = useState<AIProcessingJob[]>([]);
  const [failed, setFailed] = useState<Scene[]>([]);
  const [allowSkip, setAllowSkip] = useState(false);
  const [ready, setReady] = useState(false);
  const [busy, setBusy] = useState(!!initial);
  const [reading, setReading] = useState(false);
  const [pending, setPending] = useState(initial);
  const [session] = useState(accountSignal);
  const owned = useRef(initial);
  function ownReceipt() {
    const current = readAssembly(owner);
    const expected = owned.current;
    return current &&
      expected &&
      current.tourId === expected.tourId &&
      (expected.key ? current.key === expected.key : current.jobId === expected.jobId)
      ? current
      : null;
  }
  const stopped = useRef(false);
  const working = useRef(false);
  const attempt = useRef<string | null>(null);
  const files = useRef<HTMLInputElement>(null);
  const folder = useRef<HTMLInputElement>(null);
  const [provenance, setProvenance] = useState<SceneFromUpload['provenance']>('camera_360');
  const queue = usePanoUploadQueue(tourId, {
    provenance,
    userId: owner,
    generateTitles: options.generate_titles,
    attach: toursApi.createScenesFromUploads,
  });

  // Poll only this assembly. Network errors keep its receipt for the next check.
  useEffect(() => {
    if (!pending) return;
    let disposed = false;
    async function follow(item: PendingAssembly) {
      if (item.cancel) {
        // Never replay an unacknowledged paid request just to discover its ID.
        // The owner can identify a job using this draft's own job history.
        if (!item.jobId) {
          const receipt = readAssembly(owner);
          if (!receipt || receipt.jobId) {
            if (!disposed && !session.aborted) {
              setPending(receipt);
              if (!receipt) {
                setError('The job was reconciled.');
                setBusy(false);
              }
            }
            return;
          }
          try {
            const page = await aiApi.getJobs({ tour_id: item.tourId, limit: 100 });
            if (disposed || session.aborted) return;
            setCandidates(
              page.items.filter(
                job => job.job_type === 'generate_tour' && job.tour_id === item.tourId
              )
            );
            setError(
              'No job ID was received. Check the draft jobs below. Select the matching job to finish stopping it, or check again later.'
            );
          } catch {
            if (disposed || session.aborted) return;
            setError('Could not read the draft jobs. Check again later.');
          }
          setBusy(false);
          return;
        }
        const done = await cancelAssembly(owner, item, session);
        if (disposed || session.aborted) return;
        if (done) setPending(null);
        setError(
          done
            ? 'Assembly stopped or already finished.'
            : 'Cancellation is pending. Check again before starting another build.'
        );
        setBusy(false);
        return;
      }
      if (!item.jobId) {
        setError(
          previous =>
            previous || 'The assembly response was interrupted. Retry with the same request.'
        );
        setBusy(false);
        return;
      }
      try {
        while (!disposed && !session.aborted) {
          const { job, result: output } = await aiApi.getJobStatus(item.jobId);
          if (disposed || session.aborted || stopped.current) return;
          if (job.status === 'processing' || job.status === 'pending') {
            setMessage('Building your tour…');
            setProgress(job.progress);
            await wait();
            continue;
          }
          clearAssembly(owner, item);
          setPending(null);
          setBusy(false);
          void client.invalidateQueries({ queryKey: [QUERY_KEYS.SCENES, item.tourId] });
          if (job.status === 'completed') {
            const generated = readTourGenerationResult(output);
            if (!generated || generated.tour_id !== item.tourId || !generated.scenes.length) {
              setError('Tour generation finished without usable results.');
              return;
            }
            setResult(generated);
            setStep('Review');
          } else
            setError(
              job.error_message ||
                (job.status === 'cancelled' ? 'Processing was cancelled' : 'Processing failed')
            );
          return;
        }
      } catch (e) {
        if (!disposed && !session.aborted) {
          setBusy(false);
          setError(errorText(e, 'Could not read the job. Check again.'));
        }
      }
    }
    void follow(pending);
    return () => {
      disposed = true;
    };
  }, [owner, pending, session, client]);

  useEffect(() => {
    stopped.current = false;
    return () => {
      stopped.current = true;
    };
  }, []);

  const inactive = () => session.aborted || stopped.current;
  async function recover(job: AIProcessingJob) {
    if (!pending?.cancel || pending.jobId || job.tour_id !== pending.tourId) return;
    const ok = await confirm({
      title: 'Check and stop this job?',
      message:
        'If this job is still running, the server will try to cancel it. Your draft will stay in My Tours.',
      confirmLabel: 'Check and stop',
    });
    if (!ok || inactive()) return;
    const current = readAssembly(owner);
    if (!current || current.key !== pending.key || current.jobId) {
      setError('The job changed. Check again.');
      return;
    }
    const identified = { ...pending, jobId: job.id };
    try {
      saveAssembly(owner, identified);
    } catch {
      setError('Could not save the job. Check again.');
      return;
    }
    setBusy(true);
    setCandidates([]);
    setPending(identified);
  }

  async function submit(item: PendingAssembly) {
    if (!item.key || !item.options) throw Error("Check the assembly request before retrying.");
    saveAssembly(owner, item);
    owned.current = item;
    setMessage('Starting assembly…');
    const response = await aiApi.assembleTour(item.tourId, item.options, item.key);
    if (session.aborted) return;
    const saved = ownReceipt();
    if (!saved || saved.key !== item.key) return;
    const next = { ...item, jobId: response.job.id, cancel: saved.cancel };
    saveAssembly(owner, next);
    if (next.cancel) await cancelAssembly(owner, next, session);
    else if (!inactive()) setPending(next);
  }

  async function process(
    action: 'start' | 'uploads' | 'retry' | 'skip' = 'start',
    sceneId?: string
  ) {
    if (working.current || inactive() || (!consent && !pending)) return;
    working.current = true;
    setBusy(true);
    setStep('Processing');
    setError('');
    setProgress(0);
    setAllowSkip(false);
    try {
      if (pending) {
        if (pending.jobId || pending.cancel) setPending({ ...pending });
        else await submit(pending);
        return;
      }
      let id = tourId;
      if (!id) {
        setMessage('Creating your private draft…');
        attempt.current ??= crypto.randomUUID();
        const tour = await toursApi.createTour(
          {
            title: title.trim() || 'Untitled tour',
            description: description.trim() || undefined,
            source_mode: 'upload',
            visibility: 'private',
          },
          attempt.current
        );
        if (inactive()) return;
        id = tour.id;
        setTourId(id);
        void client.invalidateQueries({ queryKey: [QUERY_KEYS.TOURS] });
        if (propertyId != null) {
          try {
            await toursApi.setTourProperty(id, propertyId);
          } catch {
            setWarning('Your draft was saved. Link the property in the editor.');
          }
        }
      }
      if (inactive()) return;
      setMessage('Uploading photos…');
      if (sceneId) await toursApi.preprocessScene(sceneId, {});
      else if (action === 'uploads') await queue.retryFailed();
      else if (action === 'start' || queue.snapshot().rows.some(row => row.status === 'queued'))
        await queue.start(id);
      if (inactive()) return;
      const rows = queue.snapshot().rows;
      const ids = new Set(rows.flatMap(row => (row.sceneId ? [row.sceneId] : [])));
      const request = {
        tourId: id,
        options: { ...options, skip_processing_scenes: action === 'skip' },
        key: crypto.randomUUID(),
      };
      let conflicts = 0;
      while (!inactive()) {
        setMessage('Checking room photos…');
        const jobs = await aiApi.getOpenTourJobs(id);
        if (inactive()) return;
        const all = await toursApi.getScenes(id);
        if (inactive()) return;
        client.setQueryData([QUERY_KEYS.SCENES, id], all);
        const scenes = all.filter(scene => ids.has(scene.id));
        const state = (scene: Scene) => sceneProcessingState(scene, jobs);
        if (scenes.some(s => state(s) === 'processing')) {
          await wait();
          continue;
        }
        const failedScenes = scenes.filter(s => state(s) !== 'ready');
        setFailed(failedScenes);
        const hasReady = scenes.some(s => state(s) === 'ready');
        setReady(hasReady);
        if (!hasReady) {
          const worlds = await toursApi.getWorlds(id);
          if (inactive()) return;
          if (worlds.some(w => w.status === 'ready')) {
            onComplete(id);
            onOpenChange(false);
            return;
          }
          throw Error('No processed rooms yet. Check your photos and retry.');
        }
        if (action !== 'skip' && scenes.length < ids.size) setAllowSkip(true);
        if (
          action !== 'skip' &&
          (failedScenes.length || rows.some(row => row.error) || scenes.length < ids.size)
        ) {
          throw Error('Some rooms failed. Retry or build with the ready rooms.');
        }
        try {
          await submit(request);
          return;
        } catch (e) {
          if (session.aborted) return;
          const code = parseApiError(e).code;
          const status = (e as { response?: { status?: number } })?.response?.status;
          if (
            code === 'SCENES_PROCESSING' ||
            code === 'SCENE_NOT_READY' ||
            code === 'QUOTA_EXCEEDED' ||
            status === 402 ||
            status === 422
          ) {
            clearAssembly(owner, request);
            if (code === 'SCENES_PROCESSING' && conflicts >= 2) setAllowSkip(true);
            if (code === 'SCENES_PROCESSING' && conflicts++ < 2 && !inactive()) {
              await wait();
              continue;
            }
          }
          throw e;
        }
      }
    } catch (e) {
      if (inactive()) return;
      const saved = ownReceipt();
      if (saved && !pending) setPending(saved);
      const status = (e as { response?: { status?: number } })?.response?.status;
      setError(
        status === 402
          ? errorText(e, 'You need 10 credits to build this tour.') + ' Your draft is saved.'
          : status === 429
            ? 'Too many attempts. Wait a minute before retrying.'
            : errorText(e, e instanceof Error ? e.message : 'Could not build this tour.')
      );
      setBusy(false);
    } finally {
      working.current = false;
    }
  }

  async function close() {
    if (step === 'Processing' && (busy || pending || ownReceipt())) {
      const stop = await confirm({
        title: 'Stop building the tour?',
        message:
          'Stop uploads and cancel assembly. Your draft and uploaded rooms will stay in My Tours.',
        confirmLabel: 'Stop and close',
        cancelLabel: 'Keep working',
      });
      if (!stop || inactive()) return;
      const item = ownReceipt();
      if (item) {
        item.cancel = true;
        try {
          saveAssembly(owner, item);
        } catch {
          setError('Could not save cancellation. Try again.');
          return;
        }
        if (item.jobId) void cancelAssembly(owner, item, session);
      }
      stopped.current = true;
      void queue.cancelAll();
    }
    onOpenChange(false);
  }

  function pick(event: React.ChangeEvent<HTMLInputElement>) {
    if (event.target.files?.length) {
      setConsent(false);
      queue.addFiles(filesFromList(event.target.files));
    }
    event.target.value = '';
  }
  async function drop(event: React.DragEvent) {
    event.preventDefault();
    if (reading) return;
    setConsent(false);
    setReading(true);
    setError('');
    try {
      queue.addFiles(await filesFromDataTransfer(event.dataTransfer));
    } catch {
      setError('Could not read the folder. Choose the photos directly.');
    } finally {
      setReading(false);
    }
  }
  return (
    <Dialog
      open
      onOpenChange={open => {
        if (!open) void close();
      }}
    >
      <DialogContent className="flex max-h-[90vh] max-w-2xl flex-col overflow-hidden">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <Sparkles size={20} /> AI Tour Generation
          </DialogTitle>
          <DialogDescription>
            Step {steps.indexOf(step) + 1} of 5 · {step}
          </DialogDescription>
        </DialogHeader>
        <div className="min-h-0 space-y-4 overflow-y-auto p-1">
          {step === 'Upload' && (
            <PanoramaSource
              value={provenance}
              disabled={queue.isBusy || reading || queue.rows.length > 0}
              onChange={source => {
                setProvenance(source);
                setConsent(false);
              }}
            />
          )}
          {step === 'Upload' && (
            <div
              className="rounded-xl border-2 border-dashed border-[var(--color-border)] p-6 text-center"
              onDragOver={e => e.preventDefault()}
              onDrop={drop}
            >
              <input
                hidden
                multiple
                type="file"
                accept={SCENE_UPLOAD_ACCEPT_ATTRIBUTE}
                ref={files}
                onChange={pick}
              />
              <input
                hidden
                multiple
                type="file"
                ref={node => {
                  folder.current = node;
                  node?.setAttribute('webkitdirectory', '');
                }}
                onChange={pick}
              />
              <p className="mb-4 font-medium">Drag &amp; drop 360° images</p>
              <div className="flex flex-wrap justify-center gap-2">
                <Button variant="outline" disabled={reading} onClick={() => files.current?.click()}>
                  <Images size={16} />
                  Choose files
                </Button>
                <Button
                  variant="outline"
                  disabled={reading}
                  onClick={() => folder.current?.click()}
                >
                  <FolderOpen size={16} />
                  Choose folder
                </Button>
              </div>
              <p className="mt-3 text-sm">
                One photo per room. JPEG, PNG, WebP, HEIC or HEIF up to 200 MiB each.
              </p>
            </div>
          )}
          {step === 'Processing' && busy && (
            <div role="status">
              {message}
              {pending && <Progress value={progress} />}
            </div>
          )}
          {(step === 'Upload' || step === 'Processing') && (
            <>
              {queue.skippedCount > 0 && <p>{queue.skippedCount} files skipped</p>}
              <ul className="space-y-2">
                {queue.rows.map(row => (
                  <li
                    key={row.id}
                    className="flex items-center justify-between gap-2 rounded-lg border border-[var(--color-border)] p-2 text-sm"
                  >
                    <div className="min-w-0 break-all">
                      {row.relativePath} · {row.error?.message ?? row.status}
                      {row.status === 'uploading' && <Progress value={row.progress * 100} />}
                    </div>
                    {step === 'Upload' && (
                      <Button
                        size="sm"
                        variant="ghost"
                        onClick={() => {
                          setConsent(false);
                          void queue.remove(row.id);
                        }}
                      >
                        Remove
                      </Button>
                    )}
                  </li>
                ))}
              </ul>
            </>
          )}
          {step === 'Upload' && queue.rows.length > 0 && (
            <label className="flex items-start gap-2 text-sm">
              <input
                type="checkbox"
                checked={consent}
                onChange={e => setConsent(e.target.checked)}
              />
              The source above matches these photos. I have permission to upload them and consent to processing faces and licence
              plates for blurring. EXIF location may become public. I can delete the tour and its
              files from My Tours.
            </label>
          )}
          {step === 'Details' && (
            <>
              <Label htmlFor="ai-title">Tour title</Label>
              <Input
                id="ai-title"
                value={title}
                onChange={e => setTitle(e.target.value)}
                placeholder="Untitled tour"
                maxLength={API_LIMITS.tour.titleMax}
              />
              <Label htmlFor="ai-description">Description (optional)</Label>
              <Textarea
                id="ai-description"
                value={description}
                onChange={e => setDescription(e.target.value)}
                maxLength={API_LIMITS.tour.descriptionMax}
              />
            </>
          )}
          {step === 'Options' && (
            <>
              {(Object.keys(optionsLabels) as Array<keyof typeof optionsLabels>).map(key => (
                <label className="flex gap-2" key={key}>
                  <input
                    type="checkbox"
                    checked={options[key]}
                    onChange={e => setOptions({ ...options, [key]: e.target.checked })}
                  />
                  {optionsLabels[key]}
                </label>
              ))}
              <p className="text-sm">
                Assembly costs 10 credits. Check estimated positions, hotspots and the floor plan
                before publishing.
              </p>
            </>
          )}
          {step === 'Review' && result && <AssemblyReview result={result} owner={session} />}
          {pending?.cancel &&
            !pending.jobId &&
            !busy &&
            candidates.map(job => (
              <Button variant="outline" key={job.id} onClick={() => void recover(job)}>
                Check job {job.id} · {job.status} · {new Date(job.created_at).toLocaleString()}
              </Button>
            ))}
          {warning && <p role="status">{warning}</p>}
          {error && <p role="alert">{error}</p>}
          {step === 'Processing' &&
            !busy &&
            !pending &&
            failed.map(scene => (
              <div key={scene.id} className="flex items-center justify-between gap-2 text-sm">
                <p>
                  {scene.title} ·{' '}
                  {describeSceneFailure(scene.processing_error).text || 'Not processed'}
                </p>
                <Button variant="outline" size="sm" onClick={() => void process('retry', scene.id)}>
                  Retry processing
                </Button>
              </div>
            ))}
        </div>
        <DialogFooter className="flex-wrap">
          {step === 'Upload' && (
            <Button
              disabled={!consent || !queue.rows.length || reading}
              onClick={() => setStep('Details')}
            >
              Next
            </Button>
          )}
          {step === 'Details' && (
            <>
              <Button variant="outline" onClick={() => setStep('Upload')}>
                Back
              </Button>
              <Button onClick={() => setStep('Options')}>Next</Button>
            </>
          )}
          {step === 'Options' && (
            <>
              <Button variant="outline" onClick={() => setStep('Details')}>
                Back
              </Button>
              <Button onClick={() => void process()}>Generate Tour</Button>
            </>
          )}
          {step === 'Processing' && !busy && (
            <>
              {pending ? (
                <Button onClick={() => void process('retry')}>
                  {pending.jobId || pending.cancel ? 'Check again' : 'Retry assembly'}
                </Button>
              ) : (
                consent && (
                  <>
                    {queue.rows.some(r => r.retryable) && (
                      <Button variant="outline" onClick={() => void process('uploads')}>
                        Retry failed uploads
                      </Button>
                    )}
                    {ready &&
                    (allowSkip || failed.length > 0 || queue.rows.some(row => row.error)) ? (
                      <Button onClick={() => void process('skip')}>Build with ready rooms</Button>
                    ) : (
                      !failed.length &&
                      !queue.rows.some(row => row.error) && (
                        <Button onClick={() => void process()}>Retry</Button>
                      )
                    )}
                  </>
                )
              )}
            </>
          )}
          {step === 'Review' && result && (
            <Button
              onClick={() => {
                onComplete(result.tour_id);
                onOpenChange(false);
              }}
            >
              Open the editor
            </Button>
          )}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
