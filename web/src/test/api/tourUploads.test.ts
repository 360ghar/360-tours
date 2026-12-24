import { beforeAll, afterAll, afterEach, it, expect, vi } from 'vitest';
import { setupServer } from 'msw/node';
import { http, HttpResponse } from 'msw';
import { API_BASE_URL } from '@/constants';
import { tourUploadsApi } from '@/api/tourUploads';

const active = vi.hoisted(() => ({ subject: 'current-owner', token: 'owner-token' }));
vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: {
    getTokens: () => ({ access_token: active.token }),
    getSession: () => ({ user: { id: active.subject } }),
    getAccessToken: async () => active.token,
  },
}));

const server = setupServer();
beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());

it('creates, renews, completes and aborts at the owner endpoints with only declared keys', async () => {
  const calls: unknown[] = [];
  server.use(
    http.post(API_BASE_URL + '/tours/demo/uploads*', async ({ request }) => {
      const path = new URL(request.url).pathname.split('/uploads')[1];
      calls.push([path, request.headers.get('authorization'), await request.json()]);
      return path === '/abort'
        ? new HttpResponse(null, { status: 204 })
        : HttpResponse.json({ key: 'source' });
    })
  );
  const dimensions = { content_type: 'image/jpeg', size_bytes: 8 };
  const upload = { key: 'source', multipart_upload_id: 'parts' };
  const create = { ...dimensions, filename: 'kitchen.jpg', kind: 'pano_original' as const };
  const finish = { ...upload, parts: [{ part_number: 1, etag: 'abc' }] };
  expect(await tourUploadsApi.createTicket('demo', create)).toEqual({ key: 'source' });
  expect(await tourUploadsApi.refresh('demo', { ...dimensions, ...upload })).toEqual({
    key: 'source',
  });
  expect(await tourUploadsApi.complete('demo', finish)).toEqual({ key: 'source' });
  await tourUploadsApi.abort('demo', upload);
  expect(calls).toEqual([
    ['', 'Bearer owner-token', create],
    ['/refresh', 'Bearer owner-token', { ...dimensions, ...upload }],
    ['/complete', 'Bearer owner-token', finish],
    ['/abort', 'Bearer owner-token', upload],
  ]);
});

it.each([200, 401])(
  'does not deliver or replay a ticket for the wrong account after a %i',
  async status => {
    let calls = 0;
    server.use(
      http.post(API_BASE_URL + '/tours/demo/uploads', () => {
        calls++;
        active.subject = 'next-owner';
        active.token = 'other-token';
        return HttpResponse.json({ key: 'private' }, { status });
      })
    );
    try {
      await expect(
        tourUploadsApi.createTicket('demo', {
          kind: 'pano_original',
          filename: 'room.jpg',
          size_bytes: 4,
          content_type: 'image/jpeg',
        })
      ).rejects.toThrow(/account changed/i);
      expect(calls).toBe(1);
    } finally {
      active.subject = 'current-owner';
      active.token = 'owner-token';
    }
  }
);
it('binds the original owner before Axios hands a request to its async interceptor', async () => {
  let calls = 0;
  server.use(
    http.post(API_BASE_URL + '/tours/demo/uploads', () => {
      calls++;
      return HttpResponse.json({ key: 'source' });
    })
  );
  try {
    const pending = tourUploadsApi.createTicket('demo', {
      kind: 'pano_original',
      filename: 'room.jpg',
      size_bytes: 4,
      content_type: 'image/jpeg',
    });
    active.subject = 'next-owner';
    await expect(pending).rejects.toThrow(/account changed/i);
    expect(calls).toBe(0);
  } finally {
    active.subject = 'current-owner';
  }
});
