import { webcrypto } from 'node:crypto';
import { act, renderHook } from '@testing-library/react';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { usePanoUploadQueue } from '@/hooks/usePanoUploadQueue';
import { purgeAccountStorage } from '@/lib/accountStorage';
import { accountResumeStore, fileFingerprint } from '@/lib/r2Upload';
import { tourUploadsApi } from '@/api/tourUploads';
import { makeScene } from '@/test/fixtures';

vi.mock('@/api/tourUploads', () => ({
  tourUploadsApi: { createTicket: vi.fn(), complete: vi.fn(), abort: vi.fn() },
}));
const photo = (relativePath: string) => ({
  relativePath,
  file: new File(['abc'], relativePath.split('/').at(-1)!, { lastModified: 1 }),
});
const a = photo('floor1/room.jpg'),
  b = photo('floor2/room.jpg');
const transport = vi.fn(async () => ({ status: 200, etag: 'ok' }));
const attach = vi.fn(async (_tour: string, items: { original_key: string }[]) => ({
  items: items
    .map(({ original_key }, index) => ({
      index,
      original_key,
      scene: makeScene({ id: original_key }),
    }))
    .reverse(),
}));
function setup() {
  return renderHook(({ userId }) => usePanoUploadQueue('tour', { userId, transport, attach, provenance: 'ai_generated' }), {
    initialProps: { userId: 1 },
  }).result;
}
beforeEach(() => {
  vi.stubGlobal('crypto', webcrypto);
  vi.clearAllMocks();
  sessionStorage.clear();
  let n = 0;
  vi.mocked(tourUploadsApi.createTicket).mockImplementation(async () => ({
    key: 'private/' + ++n,
    kind: 'pano_original',
    multipart: false,
    url: 'https://storage.invalid',
    headers: { 'Content-Type': 'image/jpeg' },
    expires_at: '2099-01-01T00:00:00Z',
  }));
  vi.mocked(tourUploadsApi.complete).mockImplementation(async (_id, { key }) => ({
    key,
    kind: 'pano_original',
    size_bytes: 3,
    content_type: 'image/jpeg',
  }));
});
afterEach(() => vi.unstubAllGlobals());
it('retains each key before sending and replays a lost reply without repeating PUT', async () => {
  const result = setup();
  const receipt = () => accountResumeStore(1).load(fileFingerprint('tour', a.file, a.relativePath));
  attach.mockImplementationOnce(async () => {
    expect(receipt()?.stage).toBe('attaching');
    throw Error('lost reply');
  });
  await act(async () => {
    result.current.addFiles([b, a, photo('folder/note.txt'), photo('floor1/.hidden.jpg')]);
    await result.current.start();
  });
  expect(result.current.skippedCount).toBe(2);
  expect(result.current.rows.map(r => r.status)).toEqual(['error', 'error']);
  expect(receipt()?.stage).toBe('attaching');
  await act(async () => result.current.retryFailed());
  expect(attach.mock.calls[1]).toEqual(attach.mock.calls[0]);
  expect(attach.mock.calls[0][1][0]).toMatchObject({ provenance: 'ai_generated' });
  expect(transport).toHaveBeenCalledTimes(2);
  expect(result.current.rows.map(r => r.sceneId)).toEqual(
    attach.mock.calls[0][1].map(i => i.original_key)
  );
  expect(receipt()).toBeNull();
});
it('rejects camera projects before transfer and splits valid photos into batches of 50', async () => {
  const result = setup();
  await act(async () => {
    result.current.addFiles([
      photo('bad.insp'),
      ...Array.from({ length: 51 }, (_, i) => photo(i + '/pic.jpg')),
    ]);
    await result.current.start();
  });
  expect(result.current.rows.find(r => r.status === 'rejected')?.error?.message).toMatch(
    /Insta360/
  );
  expect(attach.mock.calls.map(c => c[1].length)).toEqual([50, 1]);
  expect(result.current.doneCount).toBe(51);
});
it('does not attach after sign-out during the PUT', async () => {
  const result = setup();
  transport.mockImplementationOnce(async () => {
    purgeAccountStorage();
    return { status: 200, etag: 'ok' };
  });
  await act(async () => {
    result.current.addFiles([a]);
    await result.current.start();
  });
  expect(attach).not.toHaveBeenCalled();
  expect(tourUploadsApi.complete).not.toHaveBeenCalled();
});
it('never aborts an original after a possible partial commit', async () => {
  const result = setup();
  attach.mockRejectedValueOnce(Error('lost reply'));
  await act(async () => {
    result.current.addFiles([a]);
    await result.current.start();
  });
  await act(async () => result.current.remove(result.current.rows[0].id));
  expect(tourUploadsApi.abort).not.toHaveBeenCalled();
  expect(result.current.rows).toEqual([]);
});

it('fails closed when browser quota would leave an abortable receipt on disk', async () => {
  const result = setup();
  const set = vi.mocked(sessionStorage.setItem).getMockImplementation()!;
  const spy = vi.spyOn(sessionStorage, 'setItem').mockImplementation(function (
    this: Storage,
    k,
    v
  ) {
    if (v.includes('"attaching"')) throw Error('full');
    set.call(this, k, v);
  });
  try {
    await act(async () => {
      result.current.addFiles([a]);
      await result.current.start();
    });
    expect(attach).not.toHaveBeenCalled();
    expect(result.current.rows[0].error?.message).toContain('browser storage');
  } finally {
    spy.mockImplementation(set);
  }
  await act(async () => result.current.retryFailed());
  expect(transport).toHaveBeenCalledTimes(1);
  expect(result.current.doneCount).toBe(1);
});

it('reuses the same original after closing the dialog before attachment returns', async () => {
  const dialog = renderHook(() => usePanoUploadQueue('tour', { userId: 1, transport, attach, provenance: 'ai_generated' }));
  const reply = attach.getMockImplementation()!;
  attach.mockImplementationOnce(async (tour, items) => {
    dialog.unmount();
    return reply(tour, items);
  });
  await act(async () => {
    dialog.result.current.addFiles([a]);
    await dialog.result.current.start();
  });
  const reopened = setup();
  await act(async () => {
    reopened.current.addFiles([a]);
    await reopened.current.start();
  });
  expect(attach.mock.calls[1]).toEqual(attach.mock.calls[0]);
  expect(attach.mock.calls[0][1][0]).toMatchObject({ provenance: 'ai_generated' });
  expect(transport).toHaveBeenCalledTimes(1);
  expect(reopened.current.rows[0].sceneId).toBe('private/1');
  expect(accountResumeStore(1).load(fileFingerprint('tour', a.file, a.relativePath))).toBeNull();
});
