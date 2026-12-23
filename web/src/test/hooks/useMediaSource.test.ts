import { act, renderHook, waitFor } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { API_BASE_URL } from '@/constants/config';
import { useMediaSource } from '@/hooks/useMediaSource';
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
