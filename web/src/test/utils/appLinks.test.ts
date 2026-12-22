import { describe, expect, it } from 'vitest';
import {
  NEW_PROPERTY_SEGMENT,
  PROPERTY_ID_PARAM,
  TOURS_APP_CREATE_LINK_BASE,
  buildCreateTourAppLink,
  normalizeHttpsUrl,
  parsePropertyId,
  readToursStoreLinks,
} from '@/utils/appLinks';

describe('app link constants', () => {
  it('match the fixed deep link contract', () => {
    expect(TOURS_APP_CREATE_LINK_BASE).toBe('https://api.360ghar.com/tours/create');
    expect(NEW_PROPERTY_SEGMENT).toBe('new');
    expect(PROPERTY_ID_PARAM).toBe('property_id');
  });
});

describe('parsePropertyId', () => {
  it.each([
    [42, 42],
    ['42', 42],
    [' 7 ', 7],
    [1, 1],
    [Number.MAX_SAFE_INTEGER, Number.MAX_SAFE_INTEGER],
    [String(Number.MAX_SAFE_INTEGER), Number.MAX_SAFE_INTEGER],
  ])('accepts %j', (raw, expected) => {
    expect(parsePropertyId(raw)).toBe(expected);
  });

  it.each([
    '0',
    '-1',
    '4.2',
    'abc',
    '42abc',
    'new',
    '',
    '   ',
    '+42',
    '042',
    '1e3',
    '9007199254740992',
    null,
    undefined,
    0,
    -1,
    4.2,
    Number.NaN,
    Number.POSITIVE_INFINITY,
    2 ** 53,
  ])('rejects %j', raw => {
    expect(parsePropertyId(raw)).toBeNull();
  });
});

describe('buildCreateTourAppLink', () => {
  it('uses the new segment when there is no property', () => {
    expect(buildCreateTourAppLink(null)).toBe('https://api.360ghar.com/tours/create/new');
  });

  it('uses the property id', () => {
    expect(buildCreateTourAppLink(42)).toBe('https://api.360ghar.com/tours/create/42');
  });

  it.each([0, -1, 4.2, Number.NaN, 2 ** 53])('uses the new segment for the invalid id %j', id => {
    expect(buildCreateTourAppLink(id)).toBe('https://api.360ghar.com/tours/create/new');
  });
});

describe('normalizeHttpsUrl', () => {
  it('returns a trimmed https URL', () => {
    expect(normalizeHttpsUrl('https://apps.apple.com/app/id123')).toBe(
      'https://apps.apple.com/app/id123'
    );
    expect(normalizeHttpsUrl('  https://play.google.com/store/apps/details?id=x  ')).toBe(
      'https://play.google.com/store/apps/details?id=x'
    );
  });

  it.each([
    'http://apps.apple.com/app/id123',
    '',
    '   ',
    'x',
    'https://',
    123,
    null,
    undefined,
    {},
  ])('returns null for %j', raw => {
    expect(normalizeHttpsUrl(raw)).toBeNull();
  });
});

describe('readToursStoreLinks', () => {
  it('reads both store URLs when they are set', () => {
    expect(
      readToursStoreLinks({
        VITE_TOURS_APP_STORE_URL: 'https://apps.apple.com/app/id123',
        VITE_TOURS_PLAY_STORE_URL: ' https://play.google.com/store/apps/details?id=x ',
      })
    ).toEqual({
      appStore: 'https://apps.apple.com/app/id123',
      playStore: 'https://play.google.com/store/apps/details?id=x',
    });
  });

  it('gives null for empty values', () => {
    expect(
      readToursStoreLinks({ VITE_TOURS_APP_STORE_URL: '', VITE_TOURS_PLAY_STORE_URL: '' })
    ).toEqual({ appStore: null, playStore: null });
  });

  it('gives null for http values', () => {
    expect(
      readToursStoreLinks({
        VITE_TOURS_APP_STORE_URL: 'http://apps.apple.com/app/id123',
        VITE_TOURS_PLAY_STORE_URL: 'http://play.google.com/store/apps/details?id=x',
      })
    ).toEqual({ appStore: null, playStore: null });
  });

  it('gives null for missing values and keeps the two links independent', () => {
    expect(readToursStoreLinks({})).toEqual({ appStore: null, playStore: null });
    expect(
      readToursStoreLinks({ VITE_TOURS_PLAY_STORE_URL: 'https://play.google.com/store' })
    ).toEqual({ appStore: null, playStore: 'https://play.google.com/store' });
  });
});
