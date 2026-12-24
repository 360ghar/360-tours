import { it, expect } from 'vitest';
import { describeSceneFailure, sceneProcessingState } from '@/lib/sceneState';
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
