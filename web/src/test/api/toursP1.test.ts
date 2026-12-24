import { parsePlan } from '@/lib/tourBuild';
import { beforeAll, afterAll, afterEach, it, expect, vi } from 'vitest';
import { setupServer } from 'msw/node';
import { http, HttpResponse } from 'msw';
import { API_BASE_URL } from '@/constants';
import { toursApi } from '@/api/tours';
import { aiApi } from '@/api/ai';

vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: { getSession: () => null, getTokens: () => null, getAccessToken: async () => null },
}));
const server = setupServer();
beforeAll(() => server.listen({ onUnhandledRequest: 'error' }));
afterEach(() => server.resetHandlers());
afterAll(() => server.close());
it.each([0, 51])('rejects %i uploads before sending', async n => {
  await expect(
    toursApi.createScenesFromUploads('t', Array(n).fill({ original_key: 'x' }))
  ).rejects.toThrow(RangeError);
});
it('sends declared methods, keys and query parameters and unwraps location', async () => {
  const calls: unknown[] = [];
  server.use(
    http.all(API_BASE_URL + '/*', async ({ request }) => {
      const url = new URL(request.url);
      const body = await request.text();
      calls.push([
        request.method,
        url.pathname.split('/api/v1')[1] + url.search,
        body ? JSON.parse(body) : null,
        request.headers.get('Idempotency-Key'),
      ]);
      return HttpResponse.json({ location: { latitude: 28 }, items: [] });
    })
  );
  await toursApi.createTour({ title: 'Kitchen' }, 'draft-key');
  const items = [{ original_key: 'private/kitchen', provenance: 'camera_360' as const }];
  await toursApi.createScenesFromUploads('t', items);
  await toursApi.preprocessScene('s');
  expect(await toursApi.getTourLocation('t')).toEqual({ latitude: 28 });
  expect(await toursApi.updateTourLocation('t', { heading_deg: null })).toEqual({ latitude: 28 });
  const positions = { items: [{ scene_id: 's', x: 0, y: 1, z: 2 }] };
  await toursApi.putScenePositions('t', positions);
  await toursApi.confirmScenePositions('t', null);
  await toursApi.getPlanModel('t');
  await parsePlan('t', { source: 'roomplan', input_key: 'uploaded' }, 'parse-key');
  await toursApi.confirmPlanModel('t', 2, '2026-05-01T17:26:00.123456+00:00', 'confirm-key');
  await toursApi.setTourProperty('t', null);
  await aiApi.assembleTour('t', { hotspots: false }, 'same-key');
  expect(calls).toEqual([
    ['POST', '/tours', { title: 'Kitchen' }, 'draft-key'],
    ['POST', '/tours/t/scenes/from-uploads', { items }, null],
    ['POST', '/scenes/s/preprocess', {}, null],
    ['GET', '/tours/t/location', null, null],
    ['PATCH', '/tours/t/location', { heading_deg: null }, null],
    ['PUT', '/tours/t/scene-positions', positions, null],
    ['POST', '/tours/t/scene-positions/confirm', { scene_ids: null }, null],
    ['GET', '/tours/t/plan-model?floor_index=0', null, null],
    [
      'POST',
      '/tours/t/plan-model/parse',
      { source: 'roomplan', input_key: 'uploaded' },
      'parse-key',
    ],
    [
      'POST',
      '/tours/t/plan-model/confirm?floor_index=2&expected_updated_at=2026-05-01T17:26:00.123456%2B00:00',
      null,
      'confirm-key',
    ],
    ['PUT', '/tours/t/property', { property_id: null }, null],
    ['POST', '/ai/tours/t/assemble', { hotspots: false }, 'same-key'],
  ]);
});
it('treats only the no-plan error as an empty plan', async () => {
  let code = 'PLAN_MODEL_NOT_FOUND';
  server.use(
    http.get(API_BASE_URL + '/tours/t/plan-model', () =>
      HttpResponse.json({ error: { code } }, { status: 404 })
    )
  );
  expect(await toursApi.getPlanModel('t')).toBeNull();
  code = 'TOUR_NOT_FOUND';
  await expect(toursApi.getPlanModel('t')).rejects.toThrow();
});
it('reads all pages for both open statuses and deduplicates transitions', async () => {
  const queries: unknown[] = [];
  server.use(
    http.get(API_BASE_URL + '/ai/jobs', ({ request }) => {
      const params = new URL(request.url).searchParams;
      const status = params.get('status'),
        cursor = params.get('cursor');
      queries.push([params.get('tour_id'), status, cursor]);
      return HttpResponse.json({
        items: [{ id: cursor ? status : 'same', status }],
        has_more: !cursor,
        next_cursor: cursor ? null : 'next',
      });
    })
  );
  const jobs = await aiApi.getOpenTourJobs('t');
  expect(queries).toEqual([
    ['t', 'pending', null],
    ['t', 'pending', 'next'],
    ['t', 'processing', null],
    ['t', 'processing', 'next'],
  ]);
  expect(jobs.map(j => j.id)).toEqual(['same', 'pending', 'processing']);
  expect(jobs[0].status).toEqual('processing');
});
