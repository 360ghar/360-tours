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
