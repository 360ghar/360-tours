import { beforeEach, describe, expect, it, vi } from 'vitest';

const auth = vi.hoisted(() => ({ getSession: vi.fn(), refreshSession: vi.fn() }));

vi.mock('@supabase/supabase-js', () => ({ createClient: () => ({ auth }) }));
vi.mock('@/constants', async importOriginal => ({
  ...(await importOriginal<typeof import('@/constants')>()),
  SUPABASE_URL: 'https://example.supabase.co',
  SUPABASE_PUBLISHABLE_KEY: 'test-publishable-key',
}));

auth.getSession.mockResolvedValue({ data: { session: null } });
const { supabaseAuth } = await import('@/lib/supabaseAuth');

const session = (access_token: string) => ({ access_token, refresh_token: 'r', expires_in: 3600 });

describe('supabaseAuth.getAccessToken', () => {
  beforeEach(() => {
    auth.getSession.mockReset().mockResolvedValue({ data: { session: session('cached') } });
    auth.refreshSession.mockReset();
  });

  it('returns the stored token without a refresh', async () => {
    await expect(supabaseAuth.getAccessToken()).resolves.toBe('cached');
    expect(auth.refreshSession).not.toHaveBeenCalled();
  });

  // The token has not expired on this device, so getSession() returns it again.
  it('refreshes when the server rejected the stored token', async () => {
    auth.refreshSession.mockResolvedValue({ data: { session: session('new') }, error: null });
    await expect(supabaseAuth.getAccessToken('cached')).resolves.toBe('new');
    expect(supabaseAuth.getTokens()?.access_token).toBe('new');
  });

  it('uses a token that already replaced the rejected one', async () => {
    await expect(supabaseAuth.getAccessToken('older')).resolves.toBe('cached');
    expect(auth.refreshSession).not.toHaveBeenCalled();
  });

  it('reports a failed refresh', async () => {
    const error = new Error('revoked');
    auth.refreshSession.mockResolvedValue({ data: { session: null }, error });
    await expect(supabaseAuth.getAccessToken('cached')).rejects.toBe(error);
  });
});
