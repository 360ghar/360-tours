import { afterEach, expect, it, vi } from 'vitest';
import { apiClient } from '@/api/client';
import { toursApi } from '@/api/tours';

vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: { getSession: () => null, getTokens: () => null, getAccessToken: async () => null },
}));

const adapter = apiClient.defaults.adapter;
afterEach(() => {
  apiClient.defaults.adapter = adapter;
});

// Inspect the dispatched Axios request, including its config after interceptors.
it.each([
  ['list', (signal: AbortSignal) => toursApi.getFloorPlans('tour', signal)],
  ['generate', (signal: AbortSignal) => toursApi.generateFloorPlan('tour', signal)],
  [
    'create',
    (signal: AbortSignal) =>
      toursApi.createFloorPlan('tour', { name: 'Ground', image_url: 'private/plan' }, signal),
  ],
  [
    'update',
    (signal: AbortSignal) => toursApi.updateFloorPlan('tour', 'plan', { name: 'Renamed' }, signal),
  ],
  ['delete', (signal: AbortSignal) => toursApi.deleteFloorPlan('tour', 'plan', signal)],
] as const)('cancels the in-flight floor-plan %s request', async (_, run) => {
  const owner = new AbortController();
  apiClient.defaults.adapter = async config => {
    expect(config.signal).toBe(owner.signal);
    owner.abort();
    return { config, status: 200, statusText: 'OK', headers: {}, data: {} };
  };
  await expect(run(owner.signal)).rejects.toMatchObject({ code: 'ERR_CANCELED' });
});
