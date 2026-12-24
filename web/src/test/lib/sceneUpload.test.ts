import { expect, it } from 'vitest';
import { SCENE_UPLOAD_ACCEPT_ATTRIBUTE } from '@/lib/sceneUpload';
import { PANO_CONTENT_TYPES } from '@/lib/panoIntake';

it('offers all supported panorama extensions and MIME types, plus camera exports for validation', () => {
  const accept = SCENE_UPLOAD_ACCEPT_ATTRIBUTE.split(',');
  expect(new Set(accept).size).toBe(accept.length);
  for (const [extension, mime] of Object.entries(PANO_CONTENT_TYPES)) {
    expect(accept).toContain(extension);
    expect(accept).toContain(mime);
  }
  for (const ext of ['.heic', '.heif', '.insp', '.insv', '.jpg', '.png', '.webp']) {
    expect(accept).toContain(ext);
  }
});
