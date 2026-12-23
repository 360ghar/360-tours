import { planRequestKey } from '@/lib/planRequest';
import { useRef, useState, useEffect } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toursApi } from '@/api/tours';
import { errorText, parseApiError } from '@/api/errors';
import { useAuthStore } from '@/stores';
import { QUERY_KEYS } from '@/constants';
import { accountSignal } from '@/lib/accountStorage';
import { accountResumeStore, uploadTourFile, fileFingerprint } from '@/lib/r2Upload';
import {
  atlasFiles,
  buildBody,
  clearBuild,
  currentBuild,
  parsePlan,
  planArea,
  submitBuild,
  type BuildMode,
} from '@/lib/tourBuild';
import { planViewBox } from '@/lib/planGeometry';
import { PositionMap } from './scenePositions/PositionMap';
import { AIJobStatus } from './ai/AIJobStatus';
import { BuildingForm } from './building/BuildingForm';
import type { Massing } from '@/lib/buildingDraft';
import { Input, Button } from '@/components/ui';
import type { PlanModelResponse } from '@/types';

function duration(file: File) {
  return new Promise<number>((resolve, reject) => {
    const el = document.createElement('video');
    const url = URL.createObjectURL(file);
    function finish() {
      clearTimeout(timer);
      URL.revokeObjectURL(url);
      if (el.duration > 0 && el.duration <= 600) resolve(el.duration);
      else reject(Error('Choose a playable video up to ten minutes long.'));
    }
    const timer = setTimeout(finish, 20000);
    el.preload = 'metadata';
    el.onloadedmetadata = finish;
    el.onerror = finish;
    el.src = url;
  });
}
function Review({ model }: { model: PlanModelResponse }) {
  const rooms = model.plan.rooms ?? [];
  const view = planViewBox(rooms.flatMap(r => r.polygon.map(([x, z]) => ({ x, z }))));
  const area = rooms.reduce((sum, r) => sum + planArea(r.polygon), 0);
  const declared = model.plan.declared_carpet_area_m2;
  return (
    <section>
      <h3>
        {model.verified ? 'Confirmed' : 'Estimated'} · {rooms.length} rooms · {area.toFixed(1)} m²
      </h3>
      {declared != null && (
        <p>
          Declared carpet area {declared} m². Difference {Math.abs(declared - area).toFixed(1)} m².
        </p>
      )}
      <PositionMap
        plan={model.plan}
        scenes={[]}
        rooms={rooms}
        view={view}
        scale={Math.max(...view.split(' ').slice(2).map(Number)) / 22}
        locked
        point={() => null}
        move={() => {}}
      />
    </section>
  );
}
function Pin() {
  return (
    <div className="grid grid-cols-2 gap-2">
      <Input label="Latitude" name="lat" type="number" min={-90} max={90} step="any" required />
      <Input label="Longitude" name="lng" type="number" min={-180} max={180} step="any" required />
    </div>
  );
}
export function WorldBuilder({
  tour,
  mode,
  propertyId,
  onDone,
}: {
  tour: string;
  mode: BuildMode;
  propertyId?: number | null;
  onDone: () => void;
}) {
  const user = useAuthStore(s => s.user?.id);
  return user == null ? (
    <p>Sign in to build.</p>
  ) : (
    <Builder
      key={[user, tour, mode, mode === 'map' ? propertyId : null].join(':')}
      propertyId={propertyId}
      user={user}
      tour={tour}
      mode={mode}
      onDone={onDone}
    />
  );
}
function Builder({
  tour,
  user,
  mode,
  propertyId,
  onDone,
}: {
  tour: string;
  user: number;
  mode: BuildMode;
  propertyId?: number | null;
  onDone: () => void;
}) {
  const client = useQueryClient();
  const [job, setJob] = useState(() => currentBuild(user, tour)?.job?.job_id);
  const [checkFailed, setCheckFailed] = useState(false);
  const [progress, setProgress] = useState<number>();
  const [store] = useState(() => accountResumeStore(user));
  const [video, setVideo] = useState('phone');
  const [mapReview, setMapReview] = useState<Massing>();
  const [approved, approve] = useState<string>();
  const [failure, setFailure] = useState<string>();
  const [file, setFile] = useState<File>();
  const fileInput = useRef<HTMLInputElement>(null);
  // Never carry a replacement choice over a background revision change.
  const [replacing, replace] = useState<string>();
  const active = useRef<AbortController | null>(null);
  useEffect(() => () => active.current?.abort(), []);
  const owner = accountSignal();
  const planMode = mode === 'floor_plan';
  const planKey = [QUERY_KEYS.PLAN_MODEL, tour, 0];
  const plan = useQuery({
    queryKey: planKey,
    queryFn: () => toursApi.getPlanModel(tour, 0),
    enabled: planMode && !job,
  });
  const model = plan.data;
  const version = planMode ? (model?.updated_at ?? 'new') : mode;
  const needsReview = mode === 'map' && !mapReview;
  const consent = !needsReview && approved === version;
  function setConsent(value: boolean) {
    approve(value ? version : undefined);
  }
  const needPlan = planMode && (!model || replacing === model.updated_at);
  const needFile = mode === 'video' || needPlan;
  const confirm = planMode && !needPlan && !model?.verified;
  const minimapOnly =
    planMode && !needPlan && (!model?.plan.walls?.length || !model.plan.rooms?.length);
  const blocked = minimapOnly && !confirm;
  const submit = useMutation({
    mutationFn: async (data: FormData) => {
      const controller = new AbortController();
      active.current = controller;
      const signal = AbortSignal.any([owner, controller.signal]);
      signal.throwIfAborted();
      if (confirm && model) {
        const key = planRequestKey(user, tour, {
          floor_index: model.floor_index,
          expected_updated_at: model.updated_at,
        });
        await toursApi.confirmPlanModel(tour, model.floor_index, model.updated_at, key);
        signal.throwIfAborted();
        setConsent(false);
        // A replay response can arrive after a newer edit in another tab.
        await client.invalidateQueries({ queryKey: planKey });
        return;
      }
      let clip;
      if (mode === 'atlas') {
        if (import.meta.env.VITE_ATLAS_ENABLED !== 'true' || !consent)
          throw Error('Atlas disabled.');
        const photos = atlasFiles(data);
        const keys: string[] = [];
        for (const file of photos) {
          signal.throwIfAborted();
          const result = await uploadTourFile(tour, file, {
            signal,
            kind: 'capture_frame',
            contentType: 'image/jpeg',
            retainForScene: true,
            resume: store,
            onProgress: f => setProgress((keys.length + f) / photos.length),
          });
          keys.push(result.key);
        }
        signal.throwIfAborted();
        const result = await submitBuild(user, tour, {
          input_keys: keys,
          consent: true,
          mode: data.get('atlasMode') === 'restyle' ? 'restyle' : 'draft',
          prompt: String(data.get('prompt') ?? '').trim() || undefined,
        });
        signal.throwIfAborted();
        photos.forEach(f => store.clear(fileFingerprint(tour, f)));
        setJob(result.job_id);
        return;
      }
      if (needFile) {
        if (!file) throw Error('Choose a file.');
        const json = planMode && file.name.toLowerCase().endsWith('.json');
        const contentType = json ? 'application/json' : file.type;
        const formats = planMode
          ? ['image/jpeg', 'image/png', 'image/webp', 'application/json']
          : ['video/mp4', 'video/quicktime'];
        if (
          !formats.includes(contentType) ||
          !file.size ||
          file.size > (planMode ? 16 * 1024 ** 2 : 4 * 1024 ** 3)
        )
          throw Error('Check the file type and size.');
        const seconds = planMode ? 0 : await duration(file);
        const poses = data.get('poses');
        if (poses instanceof File && poses.size) {
          if (poses.size > 8 * 1024 ** 2) throw Error('Keep the pose file below 8 MiB.');
          data.set('poseData', await poses.text());
        }
        signal.throwIfAborted();
        setProgress(0);
        const uploaded = await uploadTourFile(tour, file, {
          kind: json ? 'roomplan' : planMode ? 'floor_plan' : 'video',
          contentType,
          signal,
          retainForScene: true,
          resume: store,
          onProgress: setProgress,
        });
        signal.throwIfAborted();
        if (planMode) {
          const body: Parameters<typeof parsePlan>[1] = {
            source: json ? 'roomplan' : 'image',
            input_key: uploaded.key,
            expected_updated_at: model?.updated_at,
            area_m2: data.get('area') ? Number(data.get('area')) : undefined,
          };
          await parsePlan(tour, body, planRequestKey(user, tour, body));
          signal.throwIfAborted();
          store.clear(fileFingerprint(tour, file));
          replace(undefined);
          setFile(undefined);
          setConsent(false);
          await client.invalidateQueries({ queryKey: planKey });
          return;
        }
        clip = { key: uploaded.key, duration: seconds };
      }
      signal.throwIfAborted();
      const body = buildBody(mode, data, model, clip);
      if (mode === 'map' && (!mapReview || JSON.stringify(body) !== JSON.stringify(mapReview))) {
        setConsent(false);
        setMapReview(undefined);
        throw Error('The building details changed. Review them again.');
      }
      const result = await submitBuild(user, tour, body);
      signal.throwIfAborted();
      if (file) store.clear(fileFingerprint(tour, file));
      setJob(result.job_id);
    },
    onError: e => {
      if (owner.aborted || active.current?.signal.aborted) return;
      const code = parseApiError(e).code;
      if (code === 'PLAN_MODEL_CHANGED' || code === 'PLAN_INPUT_CHANGED') {
        setConsent(false);
        if (planMode) {
          if (file) store.clear(fileFingerprint(tour, file));
          if (fileInput.current) fileInput.current.value = '';
          replace(undefined);
          setFile(undefined);
          void plan.refetch();
        }
      }
    },
    onSettled: () => {
      active.current = null;
      setProgress(undefined);
    },
  });
  const running = submit.isError && parseApiError(submit.error).code === 'PLAN_PARSE_RUNNING';
  function finish(success: boolean) {
    if (!job || owner.aborted) return;
    clearBuild(user, tour, job);
    setJob(undefined);
    setMapReview(undefined);
    setConsent(false);
    for (const key of [
      QUERY_KEYS.TOUR,
      QUERY_KEYS.SCENES,
      QUERY_KEYS.TOUR_WORLDS,
      QUERY_KEYS.PLAN_MODEL,
    ])
      void client.invalidateQueries({ queryKey: [key, tour] });
    if (success) onDone();
    else setFailure('The build did not finish. Review the settings before starting again.');
  }
  // Keep the paid job receipt until the server reports a terminal state.
  if (job && checkFailed)
    return (
      <div role="alert">
        Could not check the build. It may still be running.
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
          else if (!owner.aborted) setCheckFailed(true);
        }}
      />
    );
  if (planMode && plan.isError)
    return <Button onClick={() => void plan.refetch()}>Retry loading the plan</Button>;
  return (
    <form
      onSubmit={e => {
        e.preventDefault();
        if (!active.current && consent && !blocked && !(planMode && plan.isFetching))
          submit.mutate(new FormData(e.currentTarget));
      }}
    >
      {failure && <p role="alert">{failure}</p>}
      <fieldset disabled={submit.isPending || (planMode && plan.isFetching)} className="grid gap-4">
        {mode === 'atlas' && (
          <>
            <p>
              Use ordinary photos taken from different positions. Exclude people, personal
              information and panoramas. Atlas results are AI visualisations.
            </p>
            <Input
              label="JPEG photos (2–12)"
              name="photos"
              type="file"
              multiple
              accept="image/jpeg"
              required
              onChange={() => setConsent(false)}
            />
            <label>
              Atlas output{' '}
              <select name="atlasMode" onChange={() => setConsent(false)}>
                <option value="draft">Quick 3D draft</option>
                <option value="restyle">Restyle</option>
              </select>
            </label>
            <Input
              name="prompt"
              label="Style notes (required for restyling)"
              maxLength={600}
              onChange={() => setConsent(false)}
            />
          </>
        )}
        {mode === 'map' && (
          <BuildingForm
            tour={tour}
            user={user}
            propertyId={propertyId}
            review={mapReview}
            onReview={request => {
              if (submit.isError) submit.reset();
              setFailure(undefined);
              setMapReview(request);
              setConsent(false);
            }}
          />
        )}
        {mode === 'video' && (
          <>
            <label>
              Video type{' '}
              <select
                name="video"
                className="rounded border p-2"
                value={video}
                onChange={e => {
                  setConsent(false);
                  setVideo(e.target.value);
                }}
              >
                <option value="phone">Phone walkthrough</option>
                <option value="360">360° video</option>
                <option value="drone">Drone exterior</option>
              </select>
            </label>
            {video === 'drone' && <Pin />}
            {video === 'phone' && (
              <Input
                label="Optional camera poses (JSON)"
                type="file"
                name="poses"
                accept=".json"
                onChange={() => setConsent(false)}
              />
            )}
          </>
        )}
        {needFile && (
          <Input
            ref={fileInput}
            label={
              planMode
                ? 'Floor drawing or RoomPlan JSON, up to 16 MiB'
                : 'MP4 or MOV, up to 4 GiB and 10 minutes'
            }
            type="file"
            required
            accept={planMode ? '.png,.jpg,.jpeg,.webp,.json' : '.mp4,.mov'}
            onChange={e => {
              setConsent(false);
              submit.reset();
              setFile(e.target.files?.[0]);
            }}
          />
        )}
        {needPlan && (
          <Input
            label="Declared carpet area (m², optional)"
            type="number"
            name="area"
            onChange={() => {
              setConsent(false);
              submit.reset();
            }}
            step="any"
            min={0.01}
            max={1000000}
          />
        )}
        {planMode && model && !needPlan && (
          <>
            <Review model={model} />
            {!minimapOnly && (
              <a className="text-sm underline" href={'/tours/' + tour + '/edit?walkthrough=1'}>
                Inspect doors and furniture in 3D
              </a>
            )}
            <Button
              type="button"
              variant="outline"
              onClick={() => {
                setConsent(false);
                replace(model.updated_at);
              }}
            >
              Replace plan
            </Button>
            {minimapOnly && (
              <p role="status">
                This estimate works for the minimap. Replace the plan with a drawing or RoomPlan
                containing rooms and walls to build a 3D tour.
              </p>
            )}
            {model.verified && !blocked && (
              <>
                <label>
                  Style{' '}
                  <select name="style" className="rounded border p-2">
                    <option value="modern">Modern</option>
                    <option value="minimal">Minimal</option>
                    <option value="premium">Premium</option>
                  </select>
                </label>
                <label>
                  <input type="checkbox" name="daylight" defaultChecked /> Daylight
                </label>
              </>
            )}
          </>
        )}
        {!blocked && (
          <label>
            <input
              type="checkbox"
              required
              disabled={needsReview}
              checked={consent}
              name={mode === 'atlas' ? 'atlasConsent' : undefined}
              onChange={e => setConsent(e.target.checked)}
            />{' '}
            {mode === 'atlas'
              ? 'I authorise the paid transfer of these photos and notes to Atlas for AI processing with model training disabled. I have permission to share these materials.'
              : mode === 'map'
                ? 'I checked the pin, floor, outline source and scale. I have permission to use these details and consent to processing and applicable credit charges.'
                : confirm
                  ? 'I checked the room layout and dimensions.'
                  : 'I have permission to use these materials and consent to processing and applicable credit charges. Remove personal information before uploading.'}
          </label>
        )}
        {submit.isError && (
          <p role="alert">
            {running
              ? 'Plan import is still running. Check again with the same file and settings.'
              : errorText(
                  submit.error,
                  submit.error instanceof Error
                    ? submit.error.message
                    : 'Could not complete the request.'
                )}
          </p>
        )}
        {!blocked && (
          <Button type="submit" disabled={!consent}>
            {needPlan
              ? running
                ? 'Check import'
                : 'Read plan'
              : confirm
                ? 'Confirm plan'
                : 'Start build'}
          </Button>
        )}
      </fieldset>
      {progress !== undefined && <progress aria-label="File upload" value={progress} max={1} />}
      {progress !== undefined && progress < 1 && (
        <Button type="button" onClick={() => active.current?.abort()}>
          Pause upload
        </Button>
      )}
    </form>
  );
}
