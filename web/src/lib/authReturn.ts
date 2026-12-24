import type { Location } from 'react-router-dom';
import { ROUTES } from '@/constants/routes';
import { isSameOriginPath } from '@/utils/url';

const authPages: readonly string[] = [
  ROUTES.LOGIN,
  ROUTES.REGISTER,
  ROUTES.FORGOT_PASSWORD,
  ROUTES.AUTH_CALLBACK,
];

// ProtectedRoute stores a router Location. Carry only its relative URL through
// subsequent login, recovery and registration links, never unrelated state.
export function authDestination(value: unknown): string | null {
  let path: string;
  if (typeof value === 'string') {
    path = value;
  } else if (value && typeof value === 'object' && 'pathname' in value) {
    const { pathname, search = '', hash = '' } = value as Partial<Location>;
    if (typeof pathname !== 'string' || typeof search !== 'string' || typeof hash !== 'string')
      return null;
    path = pathname + search + hash;
  } else {
    return null;
  }
  if (!isSameOriginPath(path) || path.startsWith('//') || path.split(/[?#]/)[0].includes('\\'))
    return null;
  // Check the normalized pathname as well. Do not decode or rewrite a nested
  // query, which can legitimately contain escaped URL separators.
  const pathname = new URL(path, 'https://viewer.invalid').pathname;
  if (pathname.startsWith('//') || /%(?:25)*(?:2f|5c)/i.test(pathname)) return null;
  try {
    const route = decodeURIComponent(pathname).replace(/\/+$/, '').toLowerCase();
    return authPages.includes(route) ? null : path;
  } catch {
    return null;
  }
}

export function authReturnPath(location: Pick<Location, 'state' | 'search'>): string {
  const state = location.state as { from?: unknown } | null;
  return (
    authDestination(new URLSearchParams(location.search).get('next')) ??
    authDestination(state?.from) ??
    ROUTES.DASHBOARD
  );
}
