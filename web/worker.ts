// Static assets resolve before this handler. Only registered deep links get the app.
interface Env {
  ASSETS: { fetch(request: Request): Promise<Response> };
}

const app =
  /^\/(?:login|register|forgot-password|auth\/callback|dashboard|media|analytics|profile|settings|tours(?:\/[^/]+(?:\/(?:edit|analytics))?|\/capture\/[^/]+)?|(?:local|showcase|embed|view3d)\/[^/]+)$/;

async function shell(request: Request, env: Env, index = false, status = 200) {
  const asset = await env.ASSETS.fetch(new Request(new URL('/app-shell', request.url)));
  if (!asset.ok) return new Response('Application temporarily unavailable', { status: 503 });
  const headers = new Headers(asset.headers);
  headers.set('Cache-Control', 'no-store');
  headers.delete('X-Robots-Tag');
  if (!index) headers.set('X-Robots-Tag', 'noindex, nofollow');
  return new Response(asset.body, { status, headers });
}

interface TourSummary {
  visibility?: string;
  status?: string;
  title?: string;
  description?: string;
  thumbnail_url?: string;
  worlds?: { status: string; url?: string; format: string }[];
  scenes?: { image_url?: string; thumbnail_url?: string }[];
}

function escapeText(text: string) {
  return text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

async function publicPreview(request: Request, env: Env, path: string, tour: TourSummary) {
  if (
    tour.visibility !== 'public' ||
    tour.status !== 'published' ||
    (!tour.scenes?.some(scene => scene.image_url?.trim()) &&
      !tour.worlds?.some(
        w =>
          w.status === 'ready' && w.url?.trim() && ['glb', 'spz', 'rad', 'sog'].includes(w.format)
      )) ||
    !tour.title
  ) {
    return shell(request, env);
  }
  const page = await shell(request, env, true);
  if (!page.ok) return page;
  const canonical = 'https://tours.360ghar.com' + escapeText(path);
  const title = escapeText(tour.title);
  const description = escapeText(tour.description || 'Explore this 360° virtual tour.');
  const thumbnail = tour.thumbnail_url || tour.scenes?.[0]?.thumbnail_url;
  const image = thumbnail?.startsWith('https://')
    ? escapeText(thumbnail)
    : 'https://tours.360ghar.com/og-image-home.jpg';
  const meta =
    '<title>' +
    title +
    ' | 360 Tours</title>' +
    '<meta name="description" content="' +
    description +
    '">' +
    '<link rel="canonical" href="' +
    canonical +
    '">' +
    '<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="' +
    title +
    '"><meta name="twitter:description" content="' +
    description +
    '"><meta name="twitter:image" content="' +
    image +
    '">' +
    '<meta property="og:title" content="' +
    title +
    '">' +
    '<meta property="og:description" content="' +
    description +
    '">' +
    '<meta property="og:url" content="' +
    canonical +
    '">' +
    '<meta property="og:image" content="' +
    image +
    '">';
  const html = (await page.text())
    .replace('<title>360 Tours</title>', () => meta)
    .replace(
      '<div id="root"></div>',
      () => '<div id="root"><main><h1>' + title + '</h1><p>' + description + '</p></main></div>'
    );
  const headers = new Headers(page.headers);
  for (const h of ['content-length', 'content-encoding', 'etag', 'last-modified'])
    headers.delete(h);
  return new Response(html, { headers });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/$/, '') || '/';
    const viewer = /^\/view\/((?:[a-zA-Z0-9_.~-]|%[A-Fa-f0-9]{2})+)$/.exec(path);
    if (!app.test(path) && !viewer) return shell(request, env, false, 404);
    if (path !== url.pathname) {
      url.pathname = path;
      return Response.redirect(url.href, 308);
    }
    if (!viewer) return shell(request, env);

    // A published unlisted tour is accessible by link but must stay out of search.
    // Do not forward cookies, URL parameters or authorization to the public endpoint.
    try {
      const response = await fetch(
        'https://api.360ghar.com/api/v1/public/tours/' + viewer[1] + '?track=false',
        {
          signal: AbortSignal.timeout(3500),
        }
      );
      if ([403, 404, 410].includes(response.status)) return shell(request, env, false, 404);
      if (!response.ok) return shell(request, env);
      const tour = (await response.json()) as TourSummary;
      return await publicPreview(request, env, path, tour);
    } catch {
      return shell(request, env);
    }
  },
};
