import { act, renderHook, waitFor } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { API_BASE_URL } from '@/constants/config';
import { useMediaRequest, useMediaSource } from '@/hooks/useMediaSource';
import { purgeAccountStorage } from '@/lib/accountStorage';
vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: { getTokens: () => ({ access_token: 'owner' }) },
}));
afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});
it('releases private preview object URLs on owner changes and leaves public URLs anonymous', async () => {
  const media = API_BASE_URL + '/tours/t/preview/media/token';
  const publicUrl = 'https://example.com/other.jpg';
  const request = vi.fn(async () => new Response('image'));
  vi.stubGlobal('fetch', request);
  const revoke = vi.fn();
  vi.stubGlobal(
    'URL',
    class extends URL {
      static createObjectURL() {
        return 'blob:preview';
      }
      static revokeObjectURL = revoke;
    }
  );
  const { result, rerender } = renderHook(src => useMediaSource(src), { initialProps: media });
  await waitFor(() => expect(result.current).toBe('blob:preview'));
  expect(request).toHaveBeenCalledWith(
    media,
    expect.objectContaining({ headers: { Authorization: 'Bearer owner' }, redirect: 'error' })
  );
  act(() => purgeAccountStorage());
  expect(revoke).toHaveBeenCalledWith('blob:preview');
  expect(result.current).toBeUndefined();
  rerender(publicUrl);
  expect(result.current).toBe(publicUrl);
  expect(request).toHaveBeenCalledTimes(1);
});

it('never reuses a revoked object URL when the same source is selected again', async () => {
  const privateSrc = API_BASE_URL + '/tours/t/preview/media/one';
  const request = vi.fn().mockResolvedValueOnce(new Response('image')).mockReturnValueOnce(new Promise(() => undefined));
  vi.stubGlobal('fetch', request);
  const revokeObjectURL = vi.fn();
  vi.stubGlobal('URL', Object.assign(class extends URL {}, { createObjectURL: () => 'blob:first', revokeObjectURL }));
  const { result, rerender } = renderHook(src => useMediaSource(src), { initialProps: privateSrc });
  await waitFor(() => expect(result.current).toBe('blob:first'));
  rerender('https://example.org/placeholder.png');
  rerender(privateSrc);
  expect(result.current).toBeUndefined();
  expect(revokeObjectURL).toHaveBeenCalledTimes(1);
  expect(request).toHaveBeenCalledTimes(2);
});

it('reports a failed clip, retries, and rejects oversized video before buffering the response', async () => {
  const media = API_BASE_URL + '/tours/t/preview/media/token';
  const large = new Response('video', { headers: { 'content-length': String(33 * 1024 ** 2) } });
  const reader = vi.spyOn(large.body!, 'getReader');
  const request = vi.fn().mockResolvedValueOnce(new Response(null, { status: 403 })).mockResolvedValueOnce(large);
  vi.stubGlobal('fetch', request);
  const { result } = renderHook(() => useMediaRequest(media, true));
  expect(result.current.loading).toBe(true);
  await waitFor(() => expect(result.current.error).toContain('Could not load'));
  act(() => result.current.retry());
  await waitFor(() => expect(result.current.error).toContain('32 MiB'));
  expect(reader).not.toHaveBeenCalled();
  expect(result.current.url).toBeUndefined();
});
