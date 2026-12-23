import { useEffect } from 'react';
import { useSearchParams } from 'react-router-dom';
import { ROUTES } from '@/constants/routes';
import { useAuthStore } from '@/stores/authStore';

export const landingModes = {
  model: 'Model',
  inside: 'Inside',
  'open-house': 'Open House',
} as const;
export type LandingMode = keyof typeof landingModes;
const key = 'tour-home-view';

export function landingModeFrom(value: string | null): LandingMode | null {
  return value && Object.prototype.hasOwnProperty.call(landingModes, value)
    ? (value as LandingMode)
    : null;
}
function savedMode() {
  try {
    return landingModeFrom(localStorage.getItem(key));
  } catch {
    return null;
  }
}

export function useLandingActions() {
  const signedIn = useAuthStore(state => state.isAuthenticated);
  const create = signedIn
    ? { to: ROUTES.TOUR_CREATE }
    : { to: ROUTES.REGISTER, state: { from: ROUTES.TOUR_CREATE } };
  return { signedIn, create };
}

export function useLandingMode() {
  const [params, update] = useSearchParams();
  const explicit = landingModeFrom(params.get('view'));
  const mode = explicit ?? savedMode() ?? 'model';
  useEffect(() => {
    if (!explicit) return;
    try {
      localStorage.setItem(key, explicit);
    } catch {
      /* A link still works without storage. */
    }
  }, [explicit]);
  function select(value: string) {
    const next = landingModeFrom(value);
    if (!next) return;
    const query = new URLSearchParams(params);
    query.set('view', next);
    update(query, { replace: true });
    window.scrollTo({ top: 0, behavior: 'instant' });
  }
  return { mode, select };
}
