import { ALLOWED_IMAGE_TYPES, MAX_UPLOAD_SIZE_BYTES } from '@/constants';
import { validateImageFile } from '@/utils/validation';
import { PANO_CONTENT_TYPES } from './panoIntake';

export const SCENE_UPLOAD_ACCEPT_ATTRIBUTE = [
  ...new Set(Object.values(PANO_CONTENT_TYPES)),
  ...Object.keys(PANO_CONTENT_TYPES),
  '.insp',
  '.insv',
].join(',');

// The legacy AI generator still uses the image endpoint until the wizard migration.
export const SCENE_UPLOAD_MAX_FILE_COUNT = 50;
export const SCENE_UPLOAD_MAX_SIZE_MB = MAX_UPLOAD_SIZE_BYTES / (1024 * 1024);

const MIME_TYPE_EXTENSIONS: Record<string, string[]> = {
  'image/jpeg': ['.jpg', '.jpeg'],
  'image/png': ['.png'],
  'image/webp': ['.webp'],
};

const sceneUploadAllowedImageTypes: string[] = ALLOWED_IMAGE_TYPES;

export const SCENE_UPLOAD_ACCEPT: Record<string, string[]> = {};
for (const mimeType of sceneUploadAllowedImageTypes) {
  SCENE_UPLOAD_ACCEPT[mimeType] = MIME_TYPE_EXTENSIONS[mimeType] ?? [];
}

export interface SceneUploadValidation {
  valid: boolean;
  error?: string;
}

export function validateSceneUploadFile(file: File): SceneUploadValidation {
  return validateImageFile(file);
}

export type SceneUploadRowStatus = 'pending' | 'uploading' | 'completed' | 'error';

/** A ready world can stand alone. Wait for pending work in either case. */
export function canContinueToEditor(
  files: Array<{ status: SceneUploadRowStatus }>,
  { hasReadyWorld = false }: { hasReadyWorld?: boolean } = {}
): boolean {
  return (
    (hasReadyWorld || files.some(file => file.status === 'completed')) &&
    !files.some(file => file.status === 'pending' || file.status === 'uploading')
  );
}
