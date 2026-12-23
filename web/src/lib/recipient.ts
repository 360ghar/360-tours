// Remove the token before analytics or routing sees the landing page. Keep it in memory only.
let landing: { tour: string; code: string } | undefined;
export function takeRecipientUrl() {
  const url = new URL(window.location.href);
  const code = url.searchParams.get('share_code');
  if (code === null) return;
  url.searchParams.delete('share_code');
  history.replaceState(history.state, '', url.pathname + url.search + url.hash);
  const tour = url.pathname.match(/^\/view\/([^/]+)\/?$/)?.[1];
  if (tour && /^[a-zA-Z0-9_-]{32}$/.test(code)) landing = { tour, code };
}
export function recipientFor(id: string) {
  return landing?.tour === id ? landing.code : undefined;
}
export function clearRecipient() {
  landing = undefined;
}
