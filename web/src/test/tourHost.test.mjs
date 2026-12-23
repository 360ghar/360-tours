import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import worker from '../../edge/tour-host.mjs';

const path = '/view/08f58709-7572-4eb9-8856-7330f3ec11ad';
const owner = 'https://view.builder.example';
const env = { TOUR_HOST_EDGE_SECRET: 'a'.repeat(32) };
const upstream = vi.fn();

describe('Optional verified tour hostname', () => {
  beforeEach(() => vi.stubGlobal('fetch', upstream.mockReset()));
  afterEach(() => vi.unstubAllGlobals());
  it('forwards only a fixed request to the authorization endpoint', async () => {
    upstream.mockResolvedValueOnce(
      new Response('<iframe></iframe>', {
        headers: { 'Content-Type': 'Text/HTML  ; charset=utf-8', 'Set-Cookie': 'bad=1' },
      })
    );
    const request = new Request(owner + path + '?token=ignore', {
      headers: {
        cookie: 'secret',
        authorization: 'Bearer ignore',
        'X-Forwarded-Host': 'tours.360ghar.com',
      },
    });
    const result = await worker.fetch(request, env);
    expect(upstream).toHaveBeenCalledWith(
      'https://api.360ghar.com/tours-host/view.builder.example' + path,
      {
        headers: { 'X-Tour-Host-Secret': env.TOUR_HOST_EDGE_SECRET },
        redirect: 'manual',
        cache: 'no-store',
        signal: expect.any(AbortSignal),
      }
    );
    expect(result.status).toBe(200);
    expect(await result.text()).toBe('<iframe></iframe>');
    expect(result.headers.has('set-cookie')).toBe(false);
    expect(result.headers.get('cache-control')).toContain('no-store');
    expect(result.headers.get('content-security-policy')).toContain(
      'frame-src https://tours.360ghar.com/embed/;'
    );
  });
  it('requires credentials and a valid third party URL before fetching', async () => {
    for (const url of [
      'https://360ghar.com' + path,
      'https://api.360ghar.com' + path,
      'https://127.0.0.1' + path,
      'https://a.b:8443' + path,
      'http://example.org' + path,
      owner + '/login',
      owner + path + '%2fextra',
    ]) {
      expect((await worker.fetch(new Request(url), env)).status).toBe(404);
    }
    expect((await worker.fetch(new Request(owner + path), {})).status).toBe(404);
    expect((await worker.fetch(new Request(owner + path, { method: 'POST' }), env)).status).toBe(
      404
    );
    expect(upstream).not.toHaveBeenCalled();
  });
  it('rejects other formats, redirects, withdrawn releases and failures', async () => {
    upstream
      .mockResolvedValueOnce(new Response('{}'))
      .mockResolvedValueOnce(Response.redirect(owner + '/other'))
      .mockResolvedValueOnce(new Response('withdrawn', { status: 404 }))
      .mockRejectedValueOnce(new Error('unavailable'));
    for (let i = 0; i < 4; i++) {
      const result = await worker.fetch(new Request(owner + path), env);
      expect(result.status).toBe(404);
      expect(result.headers.get('cache-control')).toContain('no-store');
      expect(await result.text()).toBe('');
    }
  });
});
