import { afterEach, it, expect, vi } from 'vitest';
import { aiApi } from '@/api';
import { cancelAssembly, readAssembly, saveAssembly, clearAssembly } from '@/lib/tourAssembly';
import { makeJob } from '../fixtures';

vi.mock('@/api', () => ({
  aiApi: { cancelJob: vi.fn(), getJobStatus: vi.fn(), assembleTour: vi.fn() },
}));
afterEach(() => {
  sessionStorage.clear();
  vi.clearAllMocks();
});

const item = { tourId: 'tour', key: 'original-key', options: { plan: true }, cancel: true };
it('does not discard an unknown cancellation or submit a fresh job to discover an id', async () => {
  saveAssembly(1, item);
  expect(await cancelAssembly(1, item, new AbortController().signal)).toBe(false);
  expect(aiApi.cancelJob).not.toHaveBeenCalled();
  expect(aiApi.assembleTour).not.toHaveBeenCalled();
  expect(readAssembly(1)).toEqual(item);
  expect(readAssembly(2)).toBeNull();
});

it('guards another wizard and a stale response against overwriting an owner cancellation', () => {
  saveAssembly(1, item);
  expect(() => saveAssembly(1, { ...item, key: 'another' })).toThrow();
  expect(() => saveAssembly(1, { ...item, cancel: false })).toThrow();
  clearAssembly(1, { ...item, key: 'another' });
  expect(readAssembly(1)).toEqual(item);
});

it('keeps cancellation through a transient outage and a running response until the final read', async () => {
  const request = { ...item, jobId: 'job-1' };
  const signal = new AbortController().signal;
  saveAssembly(1, request);
  vi.mocked(aiApi.cancelJob).mockRejectedValue(Error('network'));
  vi.mocked(aiApi.getJobStatus)
    .mockRejectedValueOnce(Error('network'))
    .mockResolvedValueOnce({ job: makeJob({ status: 'processing' }), result: null })
    .mockResolvedValueOnce({ job: makeJob({ status: 'completed' }), result: null });
  for (let i = 0; i < 2; i++) {
    expect(await cancelAssembly(1, request, signal)).toBe(false);
    expect(readAssembly(1)).toEqual(request);
  }
  expect(await cancelAssembly(1, request, signal)).toBe(true);
  expect(readAssembly(1)).toBeNull();
});
