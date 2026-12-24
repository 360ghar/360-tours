import type { AIJobType, AIProcessingJob, Scene } from '@/types';
export type SceneProcessingState = 'ready' | 'processing' | 'failed' | 'not_processed';
export const SCENE_JOB_TYPES: readonly AIJobType[] = [
  'pano_stitch_v3',
  'pano_preprocess',
  'pano_derive',
];

export function sceneProcessingState(
  scene: Pick<Scene, 'id' | 'image_url' | 'processing_error'>,
  openJobs: ReadonlyArray<Pick<AIProcessingJob, 'scene_id' | 'status' | 'job_type'>>
): SceneProcessingState {
  if (scene.image_url) return 'ready';
  if (
    openJobs.some(
      job =>
        job.scene_id === scene.id &&
        (job.status === 'pending' || job.status === 'processing') &&
        job.job_type &&
        SCENE_JOB_TYPES.includes(job.job_type)
    )
  )
    return 'processing';
  return scene.processing_error ? 'failed' : 'not_processed';
}

const failureText = {
  INSTA360_EXPORT_REQUIRED: 'Export as 360 photo from the Insta360 app first.',
  NOT_A_PANORAMA: 'Use a 2:1 panorama or a photo with GPano crop data.',
  STITCH_QUALITY_FAILED: 'The frames did not align. Capture the room again with more overlap.',
  FRAME_GEOMETRY_MISMATCH:
    'The frames have different dimensions. Capture the room again with one camera setting.',
};
export function describeSceneFailure(message: string | null | undefined): {
  code: string | null;
  text: string;
} {
  for (const [code, text] of Object.entries(failureText))
    if (message?.startsWith(code + ':')) return { code, text };
  return { code: null, text: message ?? '' };
}
