import * as fc from 'fast-check';
import { describe, expect, it, vi } from 'vitest';
import { captureLanding, landing, isAuthReturn, hasAttribution, recordSession, clearSessionTouch } from './customerTouch';

describe('campaign attribution', () => {
  it('keeps campaign labels without retaining sensitive parameters or slugs', () => {
    const url = new URL('https://360ghar.com/hi/property/123?utm_source=launch&utm_campaign=delhi&token=secret&ref=9999999999&utm_term=me@example.org');
    expect(landing(url, '')).toEqual({ landing: 'property', source: 'launch', campaign: 'delhi' });
  });

  it('restricts referral signals to known channels', () => {
    const url = new URL('https://360ghar.com/');
    expect(landing(url, 'https://www.google.co.in/?q=private').source).toBe('google.co.in');
    expect(landing(url, 'https://fakegoogle.co.in/').source).toBe('External');
    expect(landing(url, 'https://360ghar.com/account').source).toBe('Unknown');
  });
});

it('recognizes OAuth and token callbacks', () => {
  for (const path of ['/auth/callback', '/?code=abc', '/#access_token=secret']) {
    expect(isAuthReturn(new URL('https://example.org' + path))).toBe(true);
  }
});
it('discards formatted phone numbers', () => {
  expect(landing(new URL('https://example.org/?ref=%2B91-98765-43210'), '')).not.toHaveProperty('referral');
});

it('accepts login landing campaigns and discards free-text search terms', () => {
  const login = new URL('https://example.org/login?utm_source=instagram&utm_term=home+near+work');
  expect(isAuthReturn(login)).toBe(false);
  expect(landing(login, '')).toEqual({ source: 'instagram', landing: 'login' });
});

it('distinguishes a campaign without a source from ordinary internal navigation', () => {
  expect(hasAttribution(landing(new URL('https://example.org/?utm_campaign=winter'), ''))).toBe(true);
  expect(hasAttribution(landing(new URL('https://example.org/search'), ''))).toBe(false);
});

it('recognizes external arrivals without explicit campaign tags', () => {
  const page = new URL('https://example.org/property/123');
  expect(hasAttribution(landing(page, 'https://www.google.com/'))).toBe(true);
  expect(hasAttribution(landing(page, 'https://example.org/search'))).toBe(false);
});

it('scopes delivered sessions to the restored account after navigation', async () => {
  const saved = new Map<string, string>();
  vi.stubEnv('PROD', true);
  vi.stubGlobal('window', {});
  vi.stubGlobal('navigator', {});
  vi.stubGlobal('sessionStorage', {
    getItem: (key: string) => saved.get(key) ?? null,
    setItem: (key: string, value: string) => saved.set(key, value),
    removeItem: (key: string) => saved.delete(key),
  });
  vi.stubGlobal('crypto', { subtle: { digest: async (_name: string, bytes: Uint8Array) => bytes } });
  try {
    const send = vi.fn().mockResolvedValue(undefined);
    await recordSession('first', send);
    await recordSession('first', send);
    expect(send).toHaveBeenCalledTimes(1);
    await recordSession('second', send);
    expect(send).toHaveBeenCalledTimes(2);
    clearSessionTouch();
    expect(saved.size).toBe(0);
  } finally {
    vi.unstubAllGlobals();
    vi.unstubAllEnvs();
  }
});

it('drops seven-digit numbers and sentences from campaign labels', () => {
  const url = new URL('https://example.org/?ref=555-1234&utm_campaign=ad5551234&utm_content=Alice+Smith+needs+a+room');
  expect(landing(url, '')).toEqual({landing: 'Home',source: 'Unknown'});
});

it('normalizes assistant referrals without exposing queries or personal links', () => {
  const page = new URL('https://example.org/guides?utm_source=chatgpt.com');
  expect(landing(page, '')).toEqual({ source: 'ChatGPT', landing: 'guides' });
  page.search = '';
  expect(landing(page, 'https://gemini.google.com/app/private')).toEqual({ source: 'Gemini', landing: 'guides' });
  expect(landing(page, 'https://www.perplexity.ai/search/private')).toEqual({source:'Perplexity',landing:'guides'});
  expect(landing(page, 'https://claude.ai/chat/secret')).toEqual({source:'Claude',landing:'guides'});
  expect(landing(page, 'https://copilot.microsoft.com/')).toEqual({source:'Copilot',landing:'guides'});
  expect(landing(page, 'https://chatgpt.com.example.org/').source).toBe('External');
});

it('keeps only short slugs without phone-like digits, whatever the link carries', async () => {
  const value = fc.oneof(
    fc.string(),
    fc.stringMatching(/^[A-Za-z][A-Za-z0-9 _.+-]{0,70}$/),
    fc.stringMatching(/^[a-z][0-9-]{5,12}$/),
    fc.emailAddress()
  );
  await fc.assert(
    fc.property(value, value, value, fc.constantFrom('', 'https://www.google.com/?q=secret'), (source, campaign, ref, from) => {
      const url = new URL('https://example.org/tours/secret-id');
      url.search = new URLSearchParams({ utm_source: source, utm_campaign: campaign, ref, utm_term: 'secret' }).toString();
      for (const [name, label] of Object.entries(landing(url, from))) {
        if (name === 'source' && ['google.com', 'Google Ads'].includes(label)) continue;
        expect(label).toMatch(/^[A-Za-z][A-Za-z0-9_-]{0,63}$/);
        expect(label.replace(/\D/g, '').length).toBeLessThan(7);
        expect(label).not.toMatch(/^secret/);
      }
    })
  );
});

// One tab, any order of landings, session reports, failures, waits and sign-outs. Each
// report must send the campaign of the last landing once per account and 30 minutes.
it('sends each campaign once per account and never uses an expired label', async () => {
  const half = 30 * 60 * 1000;
  const step = fc.oneof(
    fc.record({ kind: fc.constant('land' as const), campaign: fc.constantFrom('', 'winter', 'summer') }),
    fc.record({
      kind: fc.constant('report' as const),
      account: fc.constantFrom('a', 'b'),
      delivered: fc.boolean(),
    }),
    fc.record({ kind: fc.constant('wait' as const), ms: fc.constantFrom(1, half - 1, half) }),
    fc.record({ kind: fc.constant('signOut' as const) })
  );
  vi.useFakeTimers();
  vi.stubEnv('PROD', true);
  vi.stubGlobal('crypto', { subtle: { digest: async (_name: string, bytes: Uint8Array) => bytes } });
  try {
    await fc.assert(
      fc.asyncProperty(fc.array(step, { maxLength: 14 }), async steps => {
        clearSessionTouch();
        let label: { tags: Record<string, string>; until: number } | undefined;
        let last: { account: string; tags: string; until: number } | undefined;
        for (const s of steps) {
          const now = Date.now();
          if (s.kind === 'wait') vi.advanceTimersByTime(s.ms);
          if (s.kind === 'signOut') {
            clearSessionTouch();
            label = last = undefined;
          }
          if (s.kind === 'land') {
            history.replaceState(null, '', '/' + (s.campaign && '?utm_campaign=' + s.campaign));
            captureLanding();
            if (s.campaign || !label || label.until <= now) {
              const tags: Record<string, string> = { landing: 'Home', source: 'Unknown' };
              label = {
                tags: s.campaign ? { campaign: s.campaign, ...tags } : tags,
                until: now + half,
              };
            }
          }
          if (s.kind === 'report') {
            const send = vi.fn(async () => {
              if (!s.delivered) throw new Error('offline');
            });
            await recordSession(s.account, send);
            const tags = label && label.until > now ? label.tags : { source: 'Unknown' };
            const fresh = last && last.until > now && last.account === s.account ? last : undefined;
            if (fresh && (!('campaign' in tags) || fresh.tags === JSON.stringify(tags))) {
              expect(send).not.toHaveBeenCalled();
              label = undefined;
            } else {
              expect(send.mock.calls).toEqual([[tags]]);
              if (s.delivered) {
                last = { account: s.account, tags: JSON.stringify(tags), until: now + half };
                label = undefined;
              }
            }
          }
        }
      }),
      { numRuns: 300 }
    );
  } finally {
    clearSessionTouch();
    history.replaceState(null, '', '/');
    vi.useRealTimers();
    vi.unstubAllGlobals();
    vi.unstubAllEnvs();
  }
});
