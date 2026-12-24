import type { QueryClient } from '@tanstack/react-query';
import { QUERY_KEYS } from '@/constants';

// A media edit can retire the release and return a published tour to draft.
export function invalidateTourPublication(client: QueryClient, tourId?: string) {
  const suffix = tourId ? [tourId] : [];
  for (const queryKey of [
    [QUERY_KEYS.TOUR, ...suffix],
    [QUERY_KEYS.TOURS],
    [QUERY_KEYS.PUBLIC_TOUR, ...suffix],
  ]) {
    void client.invalidateQueries({ queryKey });
  }
}
