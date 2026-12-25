import * as fc from 'fast-check';
import { QueryClient } from '@tanstack/react-query';
import { QUERY_KEYS } from '@/constants';
import { invalidateTourPublication } from '@/lib/tourMediaCache';
import { describe, expect, it } from 'vitest';
import { isPlayablePublicTour, ownerShareBlock } from '@/utils/publicTour';

describe('isPlayablePublicTour', () => {
  it('allows published public and unlisted tours', () => {
    expect(isPlayablePublicTour({ status: 'published', visibility: 'public' })).toBe(true);
    expect(isPlayablePublicTour({ status: 'published', visibility: 'unlisted' })).toBe(true);
  });

  it('rejects drafts, archives, private tours, and missing payloads', () => {
    expect(isPlayablePublicTour({ status: 'draft', visibility: 'public' })).toBe(false);
    expect(isPlayablePublicTour({ status: 'archived', visibility: 'public' })).toBe(false);
    expect(isPlayablePublicTour({ status: 'published', visibility: 'private' })).toBe(false);
    expect(isPlayablePublicTour(null)).toBe(false);
    expect(isPlayablePublicTour(undefined)).toBe(false);
  });
});

it('keeps an anonymous projection playable without exposing owner sharing controls', () => {
  const visitor = { status: 'published', visibility: 'unlisted' } as const;
  expect(isPlayablePublicTour(visitor)).toBe(true);
  expect(ownerShareBlock(visitor)).toMatch(/owner/);
  expect(ownerShareBlock({ ...visitor, user_id: 2 })).toBeNull();
  expect(isPlayablePublicTour({ ...visitor, moderation_status: 'flagged' })).toBe(false);
});
it('invalidates owner, gallery and viewer metadata for only the changed tour', () => {
  const client = new QueryClient();
  const affected = [
    [QUERY_KEYS.TOUR, 'one'],
    [QUERY_KEYS.PUBLIC_TOUR, 'one'],
    [QUERY_KEYS.TOURS, { status: 'published' }],
  ];
  const other = [QUERY_KEYS.TOUR, 'two'];
  for (const key of [...affected, other]) client.setQueryData(key, {});
  invalidateTourPublication(client, 'one');
  for (const key of affected) expect(client.getQueryState(key)?.isInvalidated).toBe(true);
  expect(client.getQueryState(other)?.isInvalidated).toBe(false);
  client.clear();
});

it('blocks sharing for legacy owner records without released media', () => {
  const legacy = {
    status: 'published',
    visibility: 'public',
    user_id: 1,
    media_release_ready: false,
  } as const;
  expect(ownerShareBlock(legacy)).toMatch(/republish/);
  expect(
    ownerShareBlock({
      status: legacy.status,
      visibility: legacy.visibility,
      user_id: legacy.user_id,
    })
  ).toBeNull();
  expect(ownerShareBlock({ ...legacy, media_release_ready: true })).toBeNull();
});

it('blocks playback and sharing for every moderation status it does not know', async () => {
  const status = fc.oneof(
    fc.constantFrom(null, '', 'pending', 'flagged', 'rejected', 'APPROVED', 'approved '),
    fc.string()
  );
  await fc.assert(
    fc.property(status, fc.constantFrom('public', 'unlisted'), (moderation, visibility) => {
      fc.pre(moderation !== 'none' && moderation !== 'approved');
      const tour = {
        status: 'published',
        visibility,
        moderation_status: moderation,
        user_id: 1,
      } as Parameters<typeof ownerShareBlock>[0];
      expect(isPlayablePublicTour(tour)).toBe(false);
      expect(ownerShareBlock(tour)).toMatch(/unavailable/i);
    })
  );
});
