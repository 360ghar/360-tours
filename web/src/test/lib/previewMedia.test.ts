import { API_BASE_URL } from '@/constants/config';
import { mediaHeaders } from '@/lib/previewMedia';
import { it, vi, expect } from 'vitest';
vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: { getTokens: () => ({ access_token: 'token' }) },
}));
it('only sends the owner JWT to owner media on the configured API host', () => {
  const path = API_BASE_URL + '/tours/t/preview/media/file';
  expect(mediaHeaders(path)).toEqual({ Authorization: 'Bearer token' });
  expect(mediaHeaders(path + '/tiles/1/0_2.jpg')).toEqual({ Authorization: 'Bearer token' });
  expect(mediaHeaders('https://evil.example' + new URL(path, location.href).pathname)).toEqual({});
  expect(mediaHeaders(API_BASE_URL + '/public/tours/t/media/release/file')).toEqual({});
  expect(mediaHeaders(API_BASE_URL + '/tours/t/preview/media/../../settings')).toEqual({});
});
