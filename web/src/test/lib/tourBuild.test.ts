import { it, vi, expect } from 'vitest';
import { atlasFiles, buildBody, submitBuild, planArea } from '@/lib/tourBuild';
import { apiClient } from '@/api/client';
vi.mock('@/api/client', () => ({ apiClient: { post: vi.fn() } }));
it('requires current confirmed geometry before building', () => {
  const fields = new FormData();
  expect(() => buildBody('floor_plan', fields)).toThrow(/Confirm/);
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
  for (const [key, v] of Object.entries({ lat: '0', lng: '77', floors: '4', unit: '1' }))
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
