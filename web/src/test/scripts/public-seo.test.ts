import { readFileSync } from 'node:fs';
import { matchPath } from 'react-router-dom';
import { afterEach, expect, it, vi } from 'vitest';
import worker from '../../../worker';
import { BEST_PAGES } from '@/content/bestPages';
import { guideSlugs } from '@/content/guideRoutes';
import { router } from '@/lib/router';

const serve = (path: string) =>
  worker.fetch(
    new Request('https://example.org' + path, {
      headers: { Cookie: 'private=abc', Authorization: 'Bearer private' },
    }),
    {
      ASSETS: {
        fetch: async request =>
          new URL(request.url).pathname === '/app-shell'
            ? new Response('<title>360 Tours</title><div id="root"></div>', {
                headers: { 'X-Robots-Tag': 'noindex' },
              })
            : new Response(null, { status: 404 }),
      },
    }
  );
afterEach(() => {
  vi.unstubAllGlobals();
  vi.unstubAllEnvs();
});

it('serves private deep links and distinguishes unknown URLs', async () => {
  for (const path of ['/login', '/dashboard']) {
    const response = await serve(path);
    expect(response.status).toBe(200);
    expect(response.headers.get('X-Robots-Tag')).toContain('noindex');
  }
  expect((await serve('/bogus')).status).toBe(404);
  expect((await serve('/login/?next=1')).headers.get('Location')).toBe(
    'https://example.org/login?next=1'
  );
});

it('only indexes published public tours, without forwarding credentials or tracking views', async () => {
  const api = vi
    .fn()
    .mockResolvedValueOnce(
      Response.json({ visibility: 'public', status: 'published', title: 'A <b> $&', scenes: [{image_url:'https://example.org/pano.jpg'}] })
    )
    .mockResolvedValueOnce(Response.json({ visibility: 'unlisted', status: 'published' }))
    .mockResolvedValueOnce(Response.json({ visibility: 'public', status: 'draft' }))
    .mockResolvedValueOnce(new Response(null, { status: 404 }))
    .mockRejectedValueOnce(new Error('timeout'));
  vi.stubGlobal('fetch', api);
  const response = await serve('/view/test-id?token=private');
  expect(response.status).toBe(200);
  expect(response.headers.has('X-Robots-Tag')).toBe(false);
  const html = await response.text();
  expect(html).toContain('<h1>A &lt;b&gt; $&amp;</h1>');
  expect(html).toContain('href="https://tours.360ghar.com/view/test-id"');
  expect(html).not.toContain('token');
  expect(api.mock.calls[0][0]).toBe(
    'https://api.360ghar.com/api/v1/public/tours/test-id?track=false'
  );
  expect(api.mock.calls[0][1].headers).toBeUndefined();
  for (const path of ['/view/test-id', '/view/test-id', '/embed/test-id']) {
    const privateResponse = await serve(path);
    expect(privateResponse.status).toBe(200);
    expect(privateResponse.headers.get('X-Robots-Tag')).toContain('noindex');
  }
  expect((await serve('/view/missing')).status).toBe(404);
  const fallback = await serve('/view/outage');
  expect(fallback.status).toBe(200);
  expect(fallback.headers.get('X-Robots-Tag')).toContain('noindex');
});

it('renders public world-only tours with playable media', async () => {
  vi.stubGlobal(
    'fetch',
    vi
      .fn()
      .mockResolvedValue(
        Response.json({
          visibility: 'public',
          status: 'published',
          title: 'World',
          scenes: [],
          worlds: [{ status: 'ready', format: 'glb', url: 'https://example.org/model.glb' }],
        })
      )
  );
  const response = await serve('/view/world');
  expect(response.status).toBe(200);
  expect(response.headers.has('X-Robots-Tag')).toBe(false);
  expect(await response.text()).toContain('<h1>World</h1>');
});

it('serves every address the router knows and nothing next to it', async () => {
  const pages = router.routes
    .flatMap(route => [route, ...(route.children ?? [])])
    .map(route => route.path)
    .filter((path): path is string => !!path && path !== '*');
  // These are built as HTML files, so they never reach the worker.
  const files = new Set(['/', ...[...guideSlugs, ...BEST_PAGES.map(p => p.slug)].map(s => '/' + s)]);
  const linked = pages.filter(path => !files.has(path));
  expect(linked.length).toBeGreaterThan(15);
  vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response(null, { status: 503 })));
  for (const path of linked) {
    const address = path.replace(/:\w+/g, 'abc-1');
    expect([address, (await serve(address)).status]).toEqual([address, 200]);
    expect([address, (await serve(address + '/extra/more')).status]).toEqual([address, 404]);
    expect((await serve('/x' + address)).status).toBe(404);
  }
  // Every address of up to three parts, made of an id and each name that the
  // router or the pattern of the worker holds.
  const pattern = /const app =\s+\/(.+)\/;/.exec(readFileSync('worker.ts', 'utf8'))![1];
  const names = (linked.join() + pattern.replace(/\[\^\/\]/g, '')).match(/(?<!:)\b[a-z0-9]+(-[a-z0-9]+)*/g)!;
  const parts = [...new Set([...names, 'abc-1'])].map(name => '/' + name);
  expect(parts).toContain('/forgot-password');
  const two = parts.flatMap(a => parts.map(b => a + b));
  const wrong = [];
  for (const address of [...parts, ...two, ...two.flatMap(a => parts.map(b => a + b))]) {
    if (files.has(address)) continue;
    const known = linked.some(path => matchPath(path, address));
    if ((await serve(address)).status !== (known ? 200 : 404)) wrong.push(address);
  }
  expect(wrong).toEqual([]);
}, 20_000);
