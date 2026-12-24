import { it, expect } from 'vitest';
import { describeSceneFailure, indexSceneStates, sceneProcessingState } from '@/lib/sceneState';
import { makeScene } from '../fixtures';

it('uses only a matching open scene job, and a ready image wins', () => {
  const scene = makeScene({ image_url: '', processing_error: 'fail', assets: null, vr_url: null });
  const job = { status: 'pending', job_type: 'pano_derive', scene_id: scene.id } as const;
  expect(sceneProcessingState(scene, [job])).toBe('processing');
  expect(sceneProcessingState({ ...scene, image_url: 'room.jpg' }, [job])).toBe('ready');
  expect(
    sceneProcessingState(scene, [
      { ...job, status: 'completed' },
      { ...job, scene_id: 'another' },
      { ...job, job_type: 'generate_tour' },
    ])
  ).toBe('failed');
  expect(sceneProcessingState({ ...scene, processing_error: null }, [])).toBe('not_processed');
  for (const job_type of ['pano_stitch_v3', 'pano_preprocess'] as const)
    expect(sceneProcessingState(scene, [{ ...job, job_type, status: 'processing' }])).toBe(
      'processing'
    );
});
it('matches individual scene checks across status combinations and overlapping jobs', () => {
  const scenes = Array.from({ length: 24 }, (_, i) =>
    makeScene({ id: String(i), image_url: i % 3 ? '' : 'room.jpg', processing_error: i % 2 ? 'x' : null })
  );
  const jobs = scenes.flatMap((scene, i) => [
    { scene_id: scene.id, status: 'completed', job_type: 'pano_derive' } as const,
    {
      scene_id: scene.id,
      status: i % 4 ? 'pending' : 'failed',
      job_type: i % 5 ? 'pano_derive' : 'generate_tour',
    } as const,
  ]);
  for (const batch of [[], jobs, [...jobs].reverse(), jobs.slice(0, 15)]) {
    const states = indexSceneStates(scenes, batch);
    expect(states.size).toBe(scenes.length);
    expect(states.get('4')).toBe('not_processed'); // failed job, no scene error
    expect(states.get('5')).toBe('failed'); // unrelated job type
    expect(states.get('1')).toBe(batch.length ? 'processing' : 'failed');
    for (const scene of scenes) expect(states.get(scene.id)).toBe(sceneProcessingState(scene, batch));
  }
});

it('does not rescan unrelated jobs while computing each scene state', () => {
  let reads = 0;
  const scenes = Array.from({ length: 20 }, (_, i) =>
    makeScene({ id: String(i), image_url: '', processing_error: null })
  );
  const jobs = scenes.map(scene => ({
    get scene_id() {
      reads++;
      return scene.id;
    },
    status: 'pending' as const,
    job_type: 'pano_derive' as const,
  }));
  const states = indexSceneStates(scenes, jobs);
  for (const scene of scenes) expect(states.get(scene.id)).toBe('processing');
  expect(reads).toBeLessThanOrEqual(5 * jobs.length);
});

it.each([
  'NOT_A_PANORAMA',
  'INSTA360_EXPORT_REQUIRED',
  'STITCH_QUALITY_FAILED',
  'FRAME_GEOMETRY_MISMATCH',
])('explains %s', code => {
  const result = describeSceneFailure(code + ': worker detail');
  expect(result.code).toEqual(code);
  expect(result.text).not.toContain('worker detail');
  expect(result.text.length).toBeGreaterThan(10);
});
it('keeps plain text', () =>
  expect(describeSceneFailure('Try again')).toEqual({ code: null, text: 'Try again' }));
