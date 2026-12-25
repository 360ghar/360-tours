import { it, expect } from 'vitest';
import type { AIJobStatus, AIJobType } from '@/types';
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
it('follows the rule for every job status, job type, picture and error', () => {
  const open: Record<AIJobStatus, boolean> = {
    pending: true, processing: true, completed: false, failed: false, cancelled: false,
  };
  const makesPicture: Record<AIJobType, boolean> = {
    pano_stitch_v3: true, pano_preprocess: true, pano_derive: true,
    analyze_scene: false, analyze_scenes: false, generate_description: false,
    generate_descriptions: false, generate_tour: false, optimize_tour: false,
    spatial_connect: false, analyze_floor_plan: false, suggest_hotspots: false,
    suggest_tour_hotspots: false, panorama_stitch: false, tour_media_purge: false,
    floorplan_build: false, floorplan_render: false, video_to_tour: false,
    video_to_world: false, depth: false, blur: false, inpaint: false,
    floorplan_parse: false, building_massing: false, atlas_draft: false, stage_room: false,
  };
  const statuses = Object.keys(open) as AIJobStatus[];
  const types = [null, ...(Object.keys(makesPicture) as AIJobType[])];
  for (const image_url of ['', 'room.jpg'])
    for (const processing_error of [null, 'x'])
      for (const scene_id of ['room', 'other', null])
        for (const status of statuses)
          for (const job_type of types) {
            const job = { scene_id, status, job_type };
            const scene = { id: 'room', image_url, processing_error };
            const busy = scene_id === 'room' && open[status] && !!job_type && makesPicture[job_type];
            const expected = image_url
              ? 'ready'
              : busy ? 'processing' : processing_error ? 'failed' : 'not_processed';
            expect([job, sceneProcessingState(scene, [job])]).toEqual([job, expected]);
            expect([job, indexSceneStates([scene], [job]).get('room')]).toEqual([job, expected]);
          }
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
