/**
 * Links that open the 360 Tours phone app, and the store page links.
 *
 * The universal link is a fixed contract (tours v2 brief, "Fixed contracts"):
 * `https://api.360ghar.com/tours/create/{propertyId}`, with `new` when there is
 * no property. Do not derive it from `API_BASE_URL`: that is localhost in dev.
 */

export const TOURS_APP_CREATE_LINK_BASE = 'https://api.360ghar.com/tours/create';
export const NEW_PROPERTY_SEGMENT = 'new';
export const PROPERTY_ID_PARAM = 'property_id';

const PROPERTY_ID_PATTERN = /^[1-9]\d*$/;

/**
 * Positive safe integer from a number or a decimal string (trimmed); else null.
 * A string must have only the digits 0-9 and no leading zero.
 */
export function parsePropertyId(raw: string | number | null | undefined): number | null {
  if (typeof raw === 'number') {
    return Number.isSafeInteger(raw) && raw > 0 ? raw : null;
  }
  if (typeof raw !== 'string') return null;

  const trimmed = raw.trim();
  if (!PROPERTY_ID_PATTERN.test(trimmed)) return null;

  const value = Number(trimmed);
  return Number.isSafeInteger(value) ? value : null;
}

/**
 * `${TOURS_APP_CREATE_LINK_BASE}/${propertyId}`, or `/new` when the id is null
 * or is not a positive safe integer.
 */
export function buildCreateTourAppLink(propertyId: number | null): string {
  const id = parsePropertyId(propertyId);
  return `${TOURS_APP_CREATE_LINK_BASE}/${id ?? NEW_PROPERTY_SEGMENT}`;
}

/** Trimmed value when it parses as a URL with protocol `https:`; else null. */
export function normalizeHttpsUrl(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;

  const trimmed = raw.trim();
  if (!trimmed) return null;

  try {
    return new URL(trimmed).protocol === 'https:' ? trimmed : null;
  } catch {
    return null;
  }
}

export interface ToursStoreLinks {
  appStore: string | null;
  playStore: string | null;
}

/**
 * Reads VITE_TOURS_APP_STORE_URL and VITE_TOURS_PLAY_STORE_URL at call time.
 * An empty, missing or non-https value gives null (hide that store button).
 */
export function readToursStoreLinks(
  env: Record<string, unknown> = import.meta.env
): ToursStoreLinks {
  return {
    appStore: normalizeHttpsUrl(env.VITE_TOURS_APP_STORE_URL),
    playStore: normalizeHttpsUrl(env.VITE_TOURS_PLAY_STORE_URL),
  };
}
