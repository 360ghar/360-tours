/**
 * WebXR headset check and the link to the 360-vr app.
 *
 * TypeScript `lib.dom` has no `navigator.xr`, so this file uses a small local
 * type. The VR link is a fixed contract: `${VITE_VR_BASE_URL}/t/{tourId}`.
 */

export const IMMERSIVE_VR_MODE = 'immersive-vr';

export interface XRSystemLike {
  isSessionSupported(mode: string): Promise<boolean>;
}

type NavigatorWithXr = Navigator & { xr?: Partial<XRSystemLike> | null };

const HTTP_PROTOCOLS = ['http:', 'https:'];

/**
 * False when navigator or navigator.xr or isSessionSupported is missing, or the
 * call throws or rejects. True only for a resolved `true`.
 */
export async function isImmersiveVrSupported(
  nav: Navigator | undefined = globalThis.navigator
): Promise<boolean> {
  try {
    const xr = (nav as NavigatorWithXr | undefined)?.xr;
    if (!xr || typeof xr.isSessionSupported !== 'function') return false;
    // Call it as a method of xr: a real XRSystem needs `this`.
    return (await xr.isSessionSupported(IMMERSIVE_VR_MODE)) === true;
  } catch {
    return false;
  }
}

/**
 * Trimmed http(s) URL without trailing slashes; else null.
 * A value with a query or a fragment is not a base URL, so it gives null.
 */
export function normalizeBaseUrl(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;

  const trimmed = raw.trim();
  if (!trimmed || /[?#]/.test(trimmed)) return null;

  try {
    if (!HTTP_PROTOCOLS.includes(new URL(trimmed).protocol)) return null;
  } catch {
    return null;
  }

  return trimmed.replace(/\/+$/, '');
}

/** Reads VITE_VR_BASE_URL at call time. An empty or invalid value gives null. */
export function readVrBaseUrl(env: Record<string, unknown> = import.meta.env): string | null {
  return normalizeBaseUrl(env.VITE_VR_BASE_URL);
}

/** `${baseUrl}/t/${encodeURIComponent(tourId)}`; null when baseUrl or tourId is empty. */
export function buildVrTourUrl(
  baseUrl: string | null,
  tourId: string | null | undefined
): string | null {
  if (!baseUrl || !tourId) return null;
  return `${baseUrl}/t/${encodeURIComponent(tourId)}`;
}
