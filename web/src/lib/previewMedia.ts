import { API_BASE_URL } from '@/constants/config';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { accountSignal } from '@/lib/accountStorage';

// A tour can reference third-party images. Only the configured owner gateway gets credentials.
export function isOwnerMedia(value: string) {
  try {
    const api = new URL(API_BASE_URL, window.location.href);
    const url = new URL(value, window.location.href);
    const prefix = api.pathname.replace(/\/$/, '') + '/tours/';
    return (
      api.origin === url.origin &&
      !url.username &&
      !url.password &&
      url.pathname.startsWith(prefix) &&
      /^[a-zA-Z0-9_-]+\/preview\/media\/[a-zA-Z0-9_-]+(?:\/tiles\/\d+\/\d+_\d+\.jpg)?$/.test(
        url.pathname.slice(prefix.length)
      )
    );
  } catch {
    return false;
  }
}
export function mediaHeaders(value: string): Record<string, string> {
  if (!isOwnerMedia(value)) return {};
  const token = supabaseAuth.getTokens()?.access_token;
  return token ? { Authorization: 'Bearer ' + token } : {};
}
export function getMedia(value: string, signal: AbortSignal) {
  return fetch(value, {
    signal: isOwnerMedia(value) ? AbortSignal.any([signal, accountSignal()]) : signal,
    headers: mediaHeaders(value),
    cache: 'no-store',
    redirect: 'error',
  });
}
