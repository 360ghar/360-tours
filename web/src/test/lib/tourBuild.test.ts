import { makePlanModel } from '../fixtures';
import { it, vi, expect } from 'vitest';
import { atlasFiles, buildBody, submitBuild, planArea } from '@/lib/tourBuild';
import { apiClient } from '@/api/client';
vi.mock('@/api/client', () => ({ apiClient: { post: vi.fn() } }));
it('requires current confirmed geometry before building', () => {
  const fields = new FormData();
  expect(() => buildBody('floor_plan', fields)).toThrow(/Confirm/);
  const plan = makePlanModel({ verified: true });
  plan.plan.rooms = [
    {
      id: 'room',
      polygon: [
        [0, 0],
        [1, 0],
        [1, 1],
        [0, 1],
      ],
    },
  ];
  expect(() => buildBody('floor_plan', fields, plan)).toThrow(/walls/);
  plan.plan.walls = [{ id: 'wall', a: [0, 0], b: [1, 0], thickness_m: 0.14 }];
  expect(buildBody('floor_plan', fields, plan)).toMatchObject({
    kind: 'dollhouse',
    expected_updated_at: plan.updated_at,
  });
  expect(
    planArea([
      [0, 0],
      [0, 2],
      [4, 2],
      [4, 0],
    ])
  ).toBe(8);
});
it('maps first floor to index zero and rejects a floor above the roof', () => {
  const data = new FormData();
  for (const [key, v] of Object.entries({
    lat: '0',
    lng: '77',
    floors: '4',
    unit: '1',
    outlineSource: 'osm',
  }))
    data.set(key, v);
  expect(buildBody('map', data)).toEqual({
    kind: 'massing',
    floors: 4,
    unit_floor: 0,
    lat: 0,
    lng: 77,
  });
  data.set('unit', '5');
  expect(() => buildBody('map', data)).toThrow(/floor/);
});
it('reuses the pending build key on lost receipt and refuses changed input', async () => {
  const body = { kind: 'massing' as const, floors: 4, unit_floor: 0, lat: 0, lng: 77 };
  vi.mocked(apiClient.post)
    .mockRejectedValueOnce(Error('network'))
    .mockResolvedValueOnce({ data: { job_id: 'job', world_id: 'w' } });
  await expect(submitBuild(5, 't', body)).rejects.toThrow('network');
  await expect(submitBuild(5, 't', { ...body, floors: 2 })).rejects.toThrow(/pending/);
  expect(await submitBuild(5, 't', body)).toEqual({ job_id: 'job', world_id: 'w' });
  expect(vi.mocked(apiClient.post).mock.calls[1]).toEqual(vi.mocked(apiClient.post).mock.calls[0]);
});
it('requires explicit Atlas consent and multiple separate JPEGs', () => {
  const data = new FormData();
  const photo = new File(['abc'], 'a.jpg', { type: 'image/jpeg' });
  data.append('photos', photo);
  expect(() => atlasFiles(data)).toThrow(/Consent/);
  data.set('atlasConsent', 'on');
  expect(() => atlasFiles(data)).toThrow(/JPEG/);
  data.append('photos', photo);
  expect(() => atlasFiles(data)).toThrow(/different/);
  data.delete('photos');
  data.append('photos', photo);
  data.append('photos', new File(['b'], 'b.jpg', { type: 'image/jpeg' }));
  expect(atlasFiles(data)).toHaveLength(2);
});
it('keeps staging retries independent for each room and the tour build', async () => {
  const body = { scene_id: 'a', mode: 'stage', style: 'modern', consent: true } as const;
  const post = vi.mocked(apiClient.post);
  post.mockClear();
  post
    .mockRejectedValueOnce(Error('lost response'))
    .mockResolvedValueOnce({ data: { job_id: 'j2' } })
    .mockResolvedValueOnce({ data: { job_id: 'j1' } });
  await expect(submitBuild(1, 'draft', body)).rejects.toThrow('lost response');
  expect(await submitBuild(1, 'draft', { ...body, scene_id: 'b' })).toEqual({ job_id: 'j2' });
  expect(await submitBuild(1, 'draft', body)).toEqual({ job_id: 'j1' });
  expect(post.mock.calls[2]).toEqual(post.mock.calls[0]);
  expect(post.mock.calls[0][0]).toBe('/tours/draft/staging');
});
