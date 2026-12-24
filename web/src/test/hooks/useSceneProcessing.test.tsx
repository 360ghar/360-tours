import { it, vi, expect, afterEach } from 'vitest';
import { act, renderHook } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { aiApi, toursApi } from '@/api';
import { useSceneProcessing } from '@/hooks/useSceneProcessing';
import { makeScene, makeJob } from '../fixtures';
vi.mock('@/api', () => ({
  aiApi: { getOpenTourJobs: vi.fn() },
  toursApi: { preprocessScene: vi.fn() },
}));
afterEach(() => vi.useRealTimers());
it('keeps looking for late jobs until every image is present', async () => {
  vi.useFakeTimers();
  const client = new QueryClient({ defaultOptions: { queries: { retry: false, gcTime: 0 } } });
  const invalidate = vi.spyOn(client, 'invalidateQueries');
  const job = makeJob();
  const list = vi
    .mocked(aiApi.getOpenTourJobs)
    .mockResolvedValueOnce([])
    .mockResolvedValueOnce([job])
    .mockResolvedValue([]);
  vi.mocked(toursApi.preprocessScene).mockResolvedValue({ job });
  const scene = makeScene({ id: 'scene-1', image_url: '', processing_error: 'failed' });
  const advance = async (ms: number) =>
    act(async () => {
      await vi.advanceTimersByTimeAsync(ms);
    });
  const { result, rerender, unmount } = renderHook((image: string) => useSceneProcessing('tour-1', [{ ...scene, image_url: image }]), {
    initialProps: '',
    wrapper: ({ children }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    ),
  });
  await advance(20);
  expect(result.current.stateOf(scene.id)).toBe('failed');
  expect(invalidate).toHaveBeenCalledTimes(1);
  await act(async () => {
    await result.current.retry('scene-1');
  });
  await advance(20);
  expect(result.current.stateOf(scene.id)).toBe('processing');
  await advance(4010);
  expect(invalidate).toHaveBeenCalledTimes(2);
  list.mockResolvedValueOnce([job]);
  await advance(4010);
  expect(result.current.stateOf(scene.id)).toBe('processing');
  rerender('https://example.com/done.webp');
  await advance(9000);
  expect(list).toHaveBeenCalledTimes(4);
  unmount();
});
