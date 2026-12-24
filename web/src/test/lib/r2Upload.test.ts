import { webcrypto } from 'node:crypto';
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { tourUploadsApi } from '@/api/tourUploads';
import {
  uploadTourFile,
  abortTourUpload,
  memoryResumeStore,
  accountResumeStore,
  fileFingerprint,
  TourUploadError,
  xhrPutTransport,
  type PutRequest,
} from '@/lib/r2Upload';
import { purgeAccountStorage } from '@/lib/accountStorage';
import type { TourUploadTicket } from '@/types';

vi.mock('@/api/tourUploads', () => ({
  tourUploadsApi: { createTicket: vi.fn(), refresh: vi.fn(), complete: vi.fn(), abort: vi.fn() },
}));

const now = () => Date.parse('2026-12-20T00:00:00Z');
const basic = {
  key: 'photos/one',
  kind: 'pano_original',
  expires_at: '2026-12-20T01:00:00Z',
} as const;
const single: TourUploadTicket = {
  ...basic,
  multipart: false,
  url: 'https://storage.invalid/once?private=signed',
  headers: { 'Content-Type': 'image/jpeg' },
};
const multi: TourUploadTicket = {
  ...basic,
  multipart: true,
  multipart_upload_id: 'multipart-1',
  part_size: 4,
  parts: [1, 2, 3].map(n => ({
    part_number: n,
    url: 'https://storage.invalid/' + n + '?private=signed',
  })),
};
const image = (contents = 'abcdefghij') =>
  new File([contents], 'room.jpg', { lastModified: 1, type: 'image/jpeg' });
const options = {
  kind: 'pano_original' as const,
  contentType: 'image/jpeg',
  now,
  sleep: vi.fn(async () => {}),
};
const success = { status: 200, etag: '"part"' };
const result = {
  key: basic.key,
  kind: basic.kind,
  content_type: options.contentType,
  size_bytes: 10,
};
const ticket = vi.mocked(tourUploadsApi.createTicket);
const refresh = vi.mocked(tourUploadsApi.refresh);
const complete = vi.mocked(tourUploadsApi.complete);
const abort = vi.mocked(tourUploadsApi.abort);
const once = () => vi.fn<(req: PutRequest) => Promise<typeof success>>().mockResolvedValue(success);
const serviceError = (code: string) => ({
  response: { data: { error: { code, message: 'Cannot accept this upload' } } },
});

beforeEach(() => {
  vi.stubGlobal('crypto', webcrypto);
  vi.resetAllMocks();
  sessionStorage.clear();
  ticket.mockResolvedValue(single);
  refresh.mockResolvedValue(multi);
  complete.mockResolvedValue(result);
});
afterEach(() => vi.unstubAllGlobals());

describe('private tour upload', () => {
  it('uses only the signed single PUT headers, reports progress and clears a finished state', async () => {
    const file = image(),
      resume = memoryResumeStore(),
      onProgress = vi.fn();
    const transport = vi.fn(async (req: PutRequest) => {
      req.onProgress?.(3);
      return success;
    });
    expect(
      await uploadTourFile('one', file, { ...options, transport, onProgress, resume })
    ).toEqual(result);
    expect(ticket.mock.calls[0].slice(0, 2)).toEqual([
      'one',
      { kind: options.kind, filename: file.name, content_type: file.type, size_bytes: file.size },
    ]);
    expect(transport.mock.calls[0][0]).toMatchObject({
      url: single.url,
      headers: single.headers,
      body: file,
    });
    expect(transport.mock.calls[0][0].headers).toEqual(single.headers);
    expect(onProgress).toHaveBeenCalledWith(0.3);
    expect(onProgress).toHaveBeenLastCalledWith(1);
    expect(complete.mock.calls[0][1]).toEqual({ key: basic.key });
    expect(resume.load(fileFingerprint('one', file))).toBeNull();
  });
  it('retains a lost completion and retries the same key without another transfer', async () => {
    const file = image(),
      resume = accountResumeStore(15),
      transport = once();
    complete.mockRejectedValueOnce(new Error('offline'));
    await expect(
      uploadTourFile('one', file, { ...options, transport, resume })
    ).rejects.toMatchObject({ code: 'API' });
    await uploadTourFile('one', file, { ...options, transport, resume: accountResumeStore(15) });
    expect(transport).toHaveBeenCalledTimes(1);
    expect(ticket).toHaveBeenCalledTimes(1);
    expect(complete.mock.calls.map(c => c[1])).toEqual([{ key: basic.key }, { key: basic.key }]);
  });
  it('repeats a single PUT once on an absent object and passes through domain codes', async () => {
    const transport = once();
    complete.mockRejectedValueOnce(serviceError('UPLOAD_NOT_IN_STORAGE'));
    await uploadTourFile('one', image(), { ...options, transport });
    expect(transport).toHaveBeenCalledTimes(2);
    ticket.mockRejectedValueOnce(serviceError('R2_NOT_CONFIGURED'));
    await expect(uploadTourFile('one', image(), { ...options, transport })).rejects.toMatchObject({
      code: 'API',
      apiCode: 'R2_NOT_CONFIGURED',
    });
  });
  it('retries network and transient failures at most three times', async () => {
    const transport = once()
      .mockRejectedValueOnce(new TourUploadError('NETWORK', 'offline'))
      .mockRejectedValueOnce(new TourUploadError('HTTP', 'gateway', 503));
    await uploadTourFile('one', image(), { ...options, transport });
    expect(transport).toHaveBeenCalledTimes(3);
    expect(options.sleep.mock.calls).toEqual([[1000], [2000]]);
    const failed = once().mockRejectedValue(new TourUploadError('HTTP', 'busy', 429));
    await expect(
      uploadTourFile('one', image(), { ...options, transport: failed })
    ).rejects.toMatchObject({ status: 429 });
    expect(failed).toHaveBeenCalledTimes(3);
  });
  it('refreshes expired multipart URLs and preserves completed ETags in the correct account after reload', async () => {
    ticket.mockResolvedValue(multi);
    const file = image(),
      resume = accountResumeStore(15),
      fp = fileFingerprint('one', file);
    const initial = once()
      .mockResolvedValueOnce({ status: 200, etag: '"first"' })
      .mockRejectedValue(new TourUploadError('HTTP', 'denied', 403));
    await expect(
      uploadTourFile('one', file, { ...options, transport: initial, resume })
    ).rejects.toMatchObject({ code: 'HTTP' });
    expect(initial).toHaveBeenCalledTimes(2);
    expect(accountResumeStore(16).load(fp)).toBeNull();
    const saved = sessionStorage.getItem(sessionStorage.key(0)!)!;
    expect(saved).toContain('first');
    expect(saved).not.toMatch(/private=signed|storage.invalid|Authorization/);
    const transport = once();
    refresh.mockResolvedValue({ ...multi, expires_at: '2026-12-23T01:00:00Z' });
    await uploadTourFile('one', file, {
      ...options,
      now: () => now() + 7200000,
      resume: accountResumeStore(15),
      transport,
    });
    expect(ticket).toHaveBeenCalledTimes(1);
    expect(refresh.mock.calls[0].slice(0, 2)).toEqual([
      'one',
      {
        key: multi.key,
        multipart_upload_id: 'multipart-1',
        content_type: file.type,
        size_bytes: 10,
      },
    ]);
    expect(transport.mock.calls.map(([req]) => [req.url, req.headers, req.body.size])).toEqual([
      [multi.parts![1].url, {}, 4],
      [multi.parts![2].url, {}, 2],
    ]);
    expect(complete.mock.calls[0][1]).toEqual({
      key: basic.key,
      multipart_upload_id: 'multipart-1',
      parts: [
        { part_number: 1, etag: '"first"' },
        { part_number: 2, etag: '"part"' },
        { part_number: 3, etag: '"part"' },
      ],
    });
    expect(accountResumeStore(15).load(fp)).toBeNull();
  });
  it('starts again if bytes change under the same file metadata and keeps folder names distinct', async () => {
    const resume = memoryResumeStore();
    ticket.mockResolvedValue(multi);
    const transport = once()
      .mockResolvedValueOnce(success)
      .mockRejectedValueOnce(new TourUploadError('HTTP', 'denied', 403));
    await expect(
      uploadTourFile('one', image(), { ...options, transport, resume })
    ).rejects.toThrow();
    await uploadTourFile('one', image('1234567890'), { ...options, transport, resume });
    expect(abort.mock.calls[0][1]).toEqual({ key: basic.key, multipart_upload_id: 'multipart-1' });
    expect(ticket).toHaveBeenCalledTimes(2);
    expect(transport).toHaveBeenCalledTimes(5);
    const file = image();
    const a = fileFingerprint('one', file, 'a/room.jpg');
    const b = fileFingerprint('one', file, 'b/room.jpg');
    expect(a).not.toEqual(b);
    expect(a).not.toEqual(fileFingerprint('two', file, 'a/room.jpg'));
  });
  it('replaces an expired single PUT ticket once', async () => {
    let clock = now();
    const transport = once().mockImplementationOnce(async () => {
      clock += 7200000;
      throw new TourUploadError('HTTP', 'expired', 403);
    });
    ticket.mockResolvedValueOnce(single).mockResolvedValueOnce({
      ...single,
      key: 'renewed',
      url: 'https://storage.invalid/renewed',
      expires_at: '2026-12-23T01:00:00Z',
    });
    complete.mockResolvedValue({ ...result, key: 'renewed' });
    await uploadTourFile('one', image(), { ...options, transport, now: () => clock });
    expect(ticket).toHaveBeenCalledTimes(2);
    expect(transport.mock.calls[1][0].url).toBe('https://storage.invalid/renewed');
    expect(complete.mock.calls[0][1].key).toBe('renewed');
  });
  it('cancels a pending retry without sending a second part', async () => {
    const controller = new AbortController();
    const transport = once().mockRejectedValue(new TourUploadError('NETWORK', 'offline'));
    await expect(
      uploadTourFile('one', image(), {
        ...options,
        transport,
        signal: controller.signal,
        sleep: async () => controller.abort(),
      })
    ).rejects.toMatchObject({ code: 'ABORTED' });
    expect(transport).toHaveBeenCalledTimes(1);
    expect(complete).not.toHaveBeenCalled();
  });
  it('does not retry a missing ETag, supports explicit removal and purges account state', async () => {
    const resume = accountResumeStore(54),
      file = image(),
      fp = fileFingerprint('one', file);
    ticket.mockResolvedValue(multi);
    const transport = vi.fn(async () => ({ status: 200, etag: null }));
    await expect(
      uploadTourFile('one', file, { ...options, resume, transport })
    ).rejects.toMatchObject({ code: 'ETAG_MISSING' });
    expect(transport).toHaveBeenCalledTimes(1);
    expect(resume.load(fp)).toBeTruthy();
    abort.mockRejectedValueOnce(new Error('offline'));
    await abortTourUpload('one', file, resume);
    expect(abort.mock.calls[0][1]).toEqual({ key: basic.key, multipart_upload_id: 'multipart-1' });
    expect(resume.load(fp)).toBeNull();
    await expect(uploadTourFile('one', file, { ...options, resume, transport })).rejects.toThrow();
    purgeAccountStorage();
    expect(accountResumeStore(54).load(fp)).toBeNull();
  });
  it('never aborts a possibly attached object', async () => {
    const resume = memoryResumeStore(),
      file = image(),
      fp = fileFingerprint('one', file);
    await uploadTourFile('one', file, {
      ...options,
      resume,
      transport: once(),
      retainForScene: true,
    });
    const state = resume.load(fp)!;
    expect(state.stage).toBe('uploaded');
    resume.save({ ...state, stage: 'attaching' });
    await abortTourUpload('one', file, resume);
    expect(abort).not.toHaveBeenCalled();
  });
  it('does not continue with a stale user or an aborted in-flight ticket', async () => {
    const controller = new AbortController(),
      transport = once(),
      resume = memoryResumeStore();
    ticket.mockImplementationOnce(async () => {
      controller.abort();
      return single;
    });
    await expect(
      uploadTourFile('one', image(), { ...options, transport, resume, signal: controller.signal })
    ).rejects.toMatchObject({ code: 'ABORTED' });
    expect(transport).not.toHaveBeenCalled();
    expect(complete).not.toHaveBeenCalled();
    expect(resume.load(fileFingerprint('one', image()))).toBeNull();
  });
});
describe('XHR signed PUT transport', () => {
  class RequestFake {
    static active: RequestFake;
    open = vi.fn();
    setRequestHeader = vi.fn();
    send = vi.fn();
    abort = vi.fn(() => this.onabort());
    onabort = () => {};
    onload = () => {};
    onerror = () => {};
    status = 200;
    withCredentials = true;
    getResponseHeader = vi.fn(() => '"returned"');
    upload = { onprogress: vi.fn<(event: { loaded: number }) => void>() };
    constructor() {
      RequestFake.active = this;
    }
  }
  beforeEach(() => vi.stubGlobal('XMLHttpRequest', RequestFake));
  it('sets only signed headers and reads ETag without API credentials', async () => {
    const onProgress = vi.fn();
    const promise = xhrPutTransport({
      url: single.url!,
      headers: single.headers!,
      body: image(),
      onProgress,
    });
    const req = RequestFake.active;
    expect(req.open.mock.calls[0].slice(0, 2)).toEqual(['PUT', single.url]);
    expect(req.setRequestHeader.mock.calls).toEqual([['Content-Type', 'image/jpeg']]);
    expect(req.withCredentials).toBe(false);
    req.upload.onprogress({ loaded: 6 });
    req.onload();
    expect(onProgress).toHaveBeenCalledWith(6);
    await expect(promise).resolves.toEqual({ status: 200, etag: '"returned"' });
    expect(req.getResponseHeader).toHaveBeenCalledWith('ETag');
  });
  it('aborts an active request and reports HTTP failures', async () => {
    const controller = new AbortController();
    const request = { url: single.url!, headers: {}, body: image() };
    const pending = xhrPutTransport({ ...request, signal: controller.signal });
    controller.abort();
    await expect(pending).rejects.toMatchObject({ code: 'ABORTED' });
    expect(RequestFake.active.abort).toHaveBeenCalledTimes(1);
    const failed = xhrPutTransport(request);
    RequestFake.active.status = 403;
    RequestFake.active.onload();
    await expect(failed).rejects.toMatchObject({ code: 'HTTP', status: 403 });
  });
});
it('does not read a stale in-memory receipt or write it back after sign-out', async () => {
  const resume = accountResumeStore(42);
  const file = image();
  const fp = fileFingerprint('one', file);
  await uploadTourFile('one', file, {
    ...options,
    transport: once(),
    resume,
    retainForScene: true,
  });
  const receipt = resume.load(fp)!;
  purgeAccountStorage();
  expect(resume.load(fp)).toBeNull();
  resume.save(receipt);
  expect(accountResumeStore(42).load(fp)).toBeNull();
});
