import { describe, it, expect } from 'vitest';
import {
  canContinueToEditor,
  SCENE_UPLOAD_ACCEPT_ATTRIBUTE,
  validateSceneUploadFile,
} from '@/lib/sceneUpload';
describe('sceneUpload helper', () => {
  it('accepts private panorama formats and camera exports for validation', () => {
    for (const ext of ['.heic', '.heif', '.insp', '.insv', '.jpg', '.png', '.webp'])
      expect(SCENE_UPLOAD_ACCEPT_ATTRIBUTE.split(',')).toContain(ext);
  });
  it('uses the shared image validation policy', () => {
    const invalidFile = new File(['not-image'], 'document.pdf', { type: 'application/pdf' });

    expect(
      validateSceneUploadFile(new File(['image'], 'valid.jpg', { type: 'image/jpeg' })).valid
    ).toBe(true);
    expect(validateSceneUploadFile(invalidFile)).toEqual(
      expect.objectContaining({
        valid: false,
        error: expect.stringContaining('Invalid file type'),
      })
    );
  });

  it('blocks Continue to Editor until at least one scene upload succeeds', () => {
    expect(canContinueToEditor([])).toBe(false);
    expect(canContinueToEditor([{ status: 'error' }])).toBe(false);
    expect(canContinueToEditor([{ status: 'pending' }])).toBe(false);
    expect(canContinueToEditor([{ status: 'completed' }, { status: 'uploading' }])).toBe(false);
    expect(canContinueToEditor([{ status: 'completed' }, { status: 'error' }])).toBe(true);
  });
});

it('allows a ready world with no completed scenes, except during an upload', () => {
  const world = { hasReadyWorld: true };
  expect(canContinueToEditor([], world)).toBe(true);
  expect(canContinueToEditor([{ status: 'error' }], world)).toBe(true);
  expect(canContinueToEditor([{ status: 'pending' }], world)).toBe(false);
  expect(canContinueToEditor([{ status: 'uploading' }], world)).toBe(false);
  expect(canContinueToEditor([{ status: 'completed' }], { hasReadyWorld: false })).toBe(true);
});
