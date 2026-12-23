// Run only on the dedicated, operator-configured custom hostname route.
// Never proxy an owner's cookies, bearer token, query, or destination.
const view = /^\/view\/[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/;
const domain = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;
// The style hash matches the fixed full-screen frame in app/api/share.py.
const security = {
  'cloudflare-cdn-cache-control': 'no-store',
  'cache-control': 'private, no-store',
  'content-security-policy':
    "default-src 'none'; frame-src https://tours.360ghar.com/embed/; frame-ancestors 'none'; style-src 'sha256-dMLaFzmRuYSGEJZxiRJ3eNDPvAxUzXGwg3OuhUo9aEk='; base-uri 'none'; form-action 'none'",
  'x-content-type-options': 'nosniff',
  'x-frame-options': 'DENY',
  'referrer-policy': 'no-referrer',
  'x-robots-tag': 'noindex, nofollow',
};

function unavailable() {
  return new Response(null, { status: 404, headers: security });
}

export default {
  async fetch(request, env) {
    const { protocol, hostname, port, pathname } = new URL(request.url);
    const secret = env.TOUR_HOST_EDGE_SECRET;
    if (
      request.method !== 'GET' ||
      protocol !== 'https:' ||
      port ||
      !view.test(pathname) ||
      hostname.length > 253 ||
      !domain.test(hostname) ||
      /(^|\.)360ghar\.com$/.test(hostname) ||
      typeof secret !== 'string' ||
      !/^[!-~]{32,256}$/.test(secret)
    )
      return unavailable();
    try {
      const response = await fetch('https://api.360ghar.com/tours-host/' + hostname + pathname, {
        headers: { 'X-Tour-Host-Secret': secret },
        redirect: 'manual',
        cache: 'no-store',
        signal: AbortSignal.timeout(10000),
      });
      if (
        response.status !== 200 ||
        response.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'text/html'
      ) {
        await response.body?.cancel();
        return unavailable();
      }
      return new Response(response.body, {
        headers: { ...security, 'content-type': 'text/html; charset=utf-8' },
      });
    } catch {
      return unavailable();
    }
  },
};
