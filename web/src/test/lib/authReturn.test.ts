import * as fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import { authDestination, authReturnPath } from '@/lib/authReturn';

describe('post-authentication navigation', () => {
  const from = {
    pathname: '/tours/tour-1/edit',
    search: '?walkthrough=1&tab=floor%2F3',
    hash: '#room',
  };
  const url = from.pathname + from.search + from.hash;

  it('preserves the full editor location through recovery and registration', () => {
    const next = authReturnPath({ state: { from }, search: '' });
    expect(next).toBe(url);
    expect(authReturnPath({ state: { from: next }, search: '' })).toBe(url);
    expect(authReturnPath({ state: null, search: '?next=' + encodeURIComponent(url) })).toBe(url);
  });

  it.each([
    'https://outside.example',
    '//outside.example',
    '/\\outside.example',
    '/%5Coutside.example',
    '/%2foutside.example',
    '%2F%2Foutside.example',
    '/%252Foutside.example',
    '/path/..//outside.example',
    '/login?next=/dashboard',
    '/REGISTER/',
    '/forgot-password',
    '/auth/callback?code=test',
    '/%6cogin',
    '/%',
  ])('rejects an unsafe or looping target %s in state and query', path => {
    expect(authDestination(path)).toBeNull();
    expect(authDestination({ pathname: path })).toBeNull();
    expect(authReturnPath({ state: null, search: '?next=' + encodeURIComponent(path) })).toBe(
      '/dashboard'
    );
    expect(authReturnPath({ state: { from }, search: '?next=' + encodeURIComponent(path) })).toBe(
      url
    );
  });
});

it('accepts only a path that stays on this origin and is not a sign-in page', async () => {
  const piece = fc.constantFrom(
    '/', '//', '\\', '.', '..', '%2f', '%5C', '%252F', '%6c', '\t', '\n', ' ', '?', '#', '@', ':',
    'login', 'LOGIN', 'register', 'forgot-password', 'auth/callback', 'tours', 'outside.example'
  );
  const path = fc.oneof(
    fc.array(piece, { maxLength: 7 }).map(parts => '/' + parts.join('')),
    fc.webUrl(),
    fc.string()
  );
  await fc.assert(
    fc.property(path, value => {
      const result = authDestination(value);
      if (result === null) return;
      expect(result).toBe(value);
      const url = new URL(result, 'https://tours.example');
      expect(url.origin).toBe('https://tours.example');
      const route = decodeURIComponent(url.pathname).toLowerCase().replace(/\/+$/, '');
      expect(['/login', '/register', '/forgot-password', '/auth/callback']).not.toContain(route);
      expect(route).not.toMatch(/^[\\/]{2}/);
    }),
    { numRuns: 1000 }
  );
});
