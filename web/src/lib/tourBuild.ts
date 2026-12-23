import { parseApiError } from '@/api/errors';
import { apiClient } from '@/api/client';
import type { components } from '@/lib/api/schema.gen';
import {
  accountSignal,
  readAccountItem,
  writeAccountItem,
  removeAccountItem,
} from '@/lib/accountStorage';
import type { PlanModelResponse } from '@/types';
type Schema = components['schemas'];
export type BuildMode = 'atlas' | 'map' | 'video' | 'floor_plan';
type AtlasInput = Schema['AtlasDraft'];
export function atlasFiles(data: FormData) {
  const files = data.getAll('photos').filter((f): f is File => f instanceof File);
  if (data.get('atlasMode') === 'restyle' && !String(data.get('prompt') ?? '').trim())
    throw Error('Describe the requested style first.');
  if (!data.has('atlasConsent')) throw Error('Consent to Atlas processing first.');
  if (
    files.length < 2 ||
    files.length > 12 ||
    files.some(file => file.type !== 'image/jpeg' || !file.size || file.size > 50 * 1024 ** 2)
  )
    throw Error('Choose 2–12 JPEG photos of up to 50 MiB each.');
  if (
    new Set(files.map(f => JSON.stringify([f.name, f.size, f.lastModified]))).size !== files.length
  )
    throw Error('Use different photos.');
  return files;
}
type Payload = Schema['Dollhouse'] | Schema['Video'] | Schema['Massing'];
export function planArea(points: number[][]) {
  return (
    Math.abs(
      points.reduce((area, [x, z], index) => {
        const next = points[(index + 1) % points.length];
        return area + x * next[1] - z * next[0];
      }, 0)
    ) / 2
  );
}
export function buildBody(
  mode: Exclude<BuildMode, 'atlas'>,
  data: FormData,
  plan?: PlanModelResponse | null,
  file?: { key: string; duration: number }
): Payload {
  if (mode === 'floor_plan') {
    if (!plan?.verified) throw Error('Confirm the current plan first.');
    if (!plan.plan.rooms?.length || !plan.plan.walls?.length)
      throw Error('Replace the plan with one containing rooms and walls.');
    const style = data.get('style');
    return {
      kind: 'dollhouse',
      style: style === 'minimal' || style === 'premium' ? style : 'modern',
      floor_index: plan.floor_index,
      expected_updated_at: plan.updated_at,
      daylight: data.has('daylight'),
    };
  }
  function number(name: string, max: number) {
    const field = String(data.get(name) ?? '').trim(),
      value = Number(field);
    if (!field || !Number.isFinite(value) || Math.abs(value) > max)
      throw Error('Check ' + name + '.');
    return value;
  }
  function pin() {
    return { lat: number('lat', mode === 'map' ? 85 : 90), lng: number('lng', 180) };
  }
  if (mode === 'map') {
    const floors = number('floors', 200),
      unit_floor = number('unit', 200) - 1;
    if (
      !Number.isInteger(floors) ||
      !Number.isInteger(unit_floor) ||
      unit_floor < 0 ||
      unit_floor >= floors
    )
      throw Error('Choose a floor inside the building.');
    const points = String(data.get('footprint') ?? '').trim();
    const footprint = points
      ? points.split(/\n/).map(line => {
          const parts = line.trim().split(/[ ,]+/).map(Number);
          if (parts.length !== 2 || !parts.every(n => Number.isFinite(n) && Math.abs(n) <= 1000))
            throw Error('Use one x,z coordinate pair per line.');
          return parts as [number, number];
        })
      : undefined;
    if (footprint && (!planArea(footprint) || footprint.length > 150))
      throw Error('Check the building outline.');
    return { kind: 'massing', floors, unit_floor, ...pin(), footprint };
  }
  if (!file || !(file.duration > 0 && file.duration <= 600))
    throw Error('Use a video up to ten minutes long.');
  const video = data.get('video');
  const poses = data.get('poses');
  const track =
    poses instanceof File && poses.size ? JSON.parse(String(data.get('poseData'))) : undefined;
  if (track && (!Array.isArray(track) || track.length > 18000))
    throw Error('Check the capture poses.');
  return {
    kind: video === 'drone' ? 'exterior' : 'splat',
    duration_s: file.duration,
    input_key: file.key,
    video_mode: video === 'drone' || video === '360' ? video : 'phone',
    ...(video === 'drone' ? pin() : {}),
    ...(track ? { poses: track } : {}),
  };
}
export async function parsePlan(tour: string, body: Schema['ParsePlan'], key?: string) {
  return (
    await apiClient.post<PlanModelResponse>('/tours/' + tour + '/plan-model/parse', body, {
      timeout: 120000,
      headers: key ? { 'Idempotency-Key': key } : undefined,
    })
  ).data;
}
type StageInput = Schema['StageRoom'];
export function stageScope(tour: string, scene: string) {
  return 'staging:' + tour + ':' + scene;
}
export function currentBuild(user: number, tour: string) {
  const value = readAccountItem('aiPendingJob', user, 'build:' + tour);
  if (!value) return null;
  try {
    const record = JSON.parse(value) as {
      id: string;
      hash: string;
      job?: Schema['BuildReceipt'] | Schema['Queued'];
    };
    if (record?.id && record.hash && (!record.job || record.job.job_id)) return record;
  } catch {
    /* Refuse to issue another paid request against a damaged receipt. */
  }
  return { id: '', hash: '', job: undefined };
}
export function clearBuild(user: number, tour: string, job: string) {
  if (currentBuild(user, tour)?.job?.job_id === job)
    removeAccountItem('aiPendingJob', user, 'build:' + tour);
}
export async function submitBuild(
  user: number,
  tour: string,
  body: Payload | AtlasInput | StageInput
) {
  const signal = accountSignal();
  const digest = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(JSON.stringify(body))
  );
  const hash = Array.from(new Uint8Array(digest)).join('.');
  signal.throwIfAborted();
  const scope = 'scene_id' in body ? stageScope(tour, body.scene_id) : tour;
  const saved = currentBuild(user, scope);
  if (saved && !saved.id)
    throw Error('Unreadable receipt. Check your jobs before starting a new build.');
  if (saved && saved.hash !== hash)
    throw Error('A previous build is pending. Retry with the same settings.');
  if (saved?.job) return saved.job;
  const id = saved?.id ?? crypto.randomUUID(),
    suffix = 'build:' + scope;
  writeAccountItem('aiPendingJob', user, JSON.stringify({ id, hash }), suffix);
  if (currentBuild(user, scope)?.id !== id) throw Error('Enable browser storage before building.');
  try {
    const { data } = await apiClient.post<Schema['BuildReceipt'] | Schema['Queued']>(
      '/tours/' +
        tour +
        ('scene_id' in body ? '/staging' : 'input_keys' in body ? '/atlas' : '/builds'),
      body,
      { headers: { 'Idempotency-Key': id } }
    );
    signal.throwIfAborted();
    if (currentBuild(user, scope)?.id === id)
      writeAccountItem('aiPendingJob', user, JSON.stringify({ id, hash, job: data }), suffix);
    return data;
  } catch (error) {
    const status = (error as { response?: { status: number } }).response?.status;
    if (
      !signal.aborted &&
      status &&
      ([400, 402, 403, 404, 422].includes(status) ||
        [
          'PLAN_MODEL_CHANGED',
          'STAGING_SOURCE_CHANGED',
          'BUILD_NEEDS_DRAFT',
          'WORLD_LIMIT_REACHED',
          'BUILD_REMOVED',
          'WORLD_PROVIDER_NOT_CONFIGURED',
        ].includes(parseApiError(error).code ?? '')) &&
      currentBuild(user, scope)?.id === id
    )
      removeAccountItem('aiPendingJob', user, suffix);
    throw error;
  }
}
