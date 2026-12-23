import { it, expect } from 'vitest';
import { planRequestKey } from '@/lib/planRequest';
import { purgeAccountStorage } from '@/lib/accountStorage';

it('shares a revision across confirmation surfaces and isolates requests and account lifetimes', () => {
  const revision = { floor_index: 0, expected_updated_at: 'v1' };
  const key = planRequestKey(1, 't', revision);
  expect(key).toEqual(expect.stringMatching(/^[\da-f-]{36}$/));
  expect(planRequestKey(1, 't', { ...revision })).toBe(key);
  const parse = { ...revision, input_key: 'asset' };
  const distinct = [
    key,
    planRequestKey(1, 't', { ...revision, floor_index: 1 }),
    planRequestKey(1, 't', { ...revision, expected_updated_at: 'v2' }),
    planRequestKey(2, 't', revision),
    planRequestKey(1, 'other', revision),
    planRequestKey(1, 't', parse),
    planRequestKey(1, 't', { ...parse, source: 'roomplan' }),
    planRequestKey(1, 't', { ...parse, area_m2: 40 }),
    planRequestKey(1, 't', { ...parse, input_key: 'new' }),
  ];
  expect(new Set(distinct).size).toBe(distinct.length);
  purgeAccountStorage();
  expect(planRequestKey(1, 't', revision)).not.toBe(key);
});
