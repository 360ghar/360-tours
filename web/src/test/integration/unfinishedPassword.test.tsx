/**
 * A correct code opens a session before the new password is saved. Leaving the
 * page in between must end that session, whatever way the person leaves.
 * The whole app with the real auth store and Supabase client.
 */
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { InternalAxiosRequestConfig } from 'axios';
import { STORAGE_KEYS } from '@/constants';
import { makeUser } from '@/test/fixtures';

// The Supabase client is made when its module loads.
vi.hoisted(() => {
  vi.stubEnv('VITE_SUPABASE_URL', 'https://example.supabase.co');
  vi.stubEnv('VITE_SUPABASE_PUBLISHABLE_KEY', 'test-publishable-key');
});

const user = { id: 'user-1', aud: 'authenticated', app_metadata: {}, user_metadata: {} };
const session = {
  access_token: 'access',
  refresh_token: 'refresh',
  token_type: 'bearer',
  expires_in: 3600,
  expires_at: Math.floor(Date.now() / 1000) + 3600,
  user,
};

/** Does the account exist, with a password? */
let known = false;
/** The answer to a code waits for this. */
let codeGate: Promise<void> = Promise.resolve();
let codeIsRight = true;
let passwordIsRight = true;
const codeAsked = vi.fn();
const signedOutWith = vi.fn();

async function answer(config: InternalAxiosRequestConfig) {
  const status = {
    exists: known,
    verified: known,
    has_password: known,
    channel: 'email',
    next_step: known ? 'password' : 'otp',
  };
  const data = config.url === '/auth/identifier-status' ? status : makeUser();
  return { status: 200, data, statusText: '', headers: {}, config };
}

/** Load every module again, like a page load. The storage stays. */
async function loadPage(path: string) {
  vi.resetModules();
  const [{ default: App }, { apiClient }, { router }, { supabaseAuth }, { useAuthStore }] =
    await Promise.all([
      import('@/App'),
      import('@/api'),
      import('@/lib/router'),
      import('@/lib/supabaseAuth'),
      import('@/stores'),
    ]);
  apiClient.defaults.adapter = answer;
  await act(() => router.navigate(path));
  const view = render(<App />);
  await waitFor(() => expect(useAuthStore.getState().isLoading).toBe(false));
  return { ...view, router, supabaseAuth, store: useAuthStore };
}
type Page = Awaited<ReturnType<typeof loadPage>>;
type Auth = Page['supabaseAuth'];

beforeEach(() => {
  localStorage.clear();
  codeGate = Promise.resolve();
  codeIsRight = true;
  passwordIsRight = true;
  codeAsked.mockClear();
  signedOutWith.mockClear();
  vi.stubGlobal('fetch', async (input: RequestInfo | URL) => {
    const url = String(input);
    if (url.includes('/verify')) {
      codeAsked();
      await codeGate;
      return codeIsRight
        ? Response.json(session)
        : Response.json({ code: 'otp_expired', msg: 'expired' }, { status: 403 });
    }
    if (/grant_type=(password|pkce)/.test(url))
      return passwordIsRight
        ? Response.json(session)
        : Response.json({ code: 'invalid_credentials', msg: 'wrong' }, { status: 400 });
    if (url.includes('/logout')) signedOutWith(new URL(url).searchParams.get('scope'));
    if (url.includes('/user')) return Response.json(user);
    return Response.json({});
  });
});

const click = (role: string, name: string | RegExp) =>
  userEvent.click(screen.getByRole(role, { name }));

/** Ask for a code and fill it in; the caller submits it. */
async function enterCode() {
  await click('tab', 'Email');
  const name = screen.queryByLabelText('Full name');
  if (name) {
    await userEvent.type(name, 'Jane Doe');
    await userEvent.click(screen.getByRole('checkbox'));
  }
  await userEvent.type(screen.getByLabelText('Email address'), 'a@example.com');
  await click('button', /^(Continue|Send verification code|Send OTP)$/);
  await userEvent.type(await screen.findByLabelText('One-time code'), '123456');
}

const verify = () => click('button', /^Verify/);
const passwordFields = () => screen.findAllByLabelText(/password/i, { selector: 'input' });

function stored() {
  return localStorage.getItem(STORAGE_KEYS.AUTH_TOKENS);
}

async function expectSignedOut(page: Page) {
  await waitFor(() => {
    expect(stored()).toBeNull();
    expect(page.supabaseAuth.getTokens()).toBeNull();
    expect(page.store.getState()).toMatchObject({ user: null, tokens: null, isAuthenticated: false });
  });
}

const PAGES = [
  ['/login', false],
  ['/register', false],
  ['/forgot-password', true],
] as const;

/** Every way out of the page that keeps the tab. */
const WAYS_OUT = [
  ['the logo', () => click('link', '360 Tours home')],
  ['another sign-in page', () => userEvent.click(screen.getAllByRole('link', { name: /sign (in|up)/i })[0])],
  ['the browser', (page: Page) => act(() => page.router.navigate(-1))],
] as const;

describe.each(PAGES)('%s, code accepted and no password saved', (path, exists) => {
  let page: Page;
  beforeEach(async () => {
    known = exists;
    page = await loadPage('/best-360-virtual-tour-software');
    await act(() => page.router.navigate(path));
    await enterCode();
  });

  it('does not count as signed in', async () => {
    await verify();
    await passwordFields();
    expect(stored()).not.toBeNull();
    expect(page.store.getState().isAuthenticated).toBe(false);
    page.unmount();
    await expectSignedOut(page);
  });

  it.each(WAYS_OUT)('leaving by %s ends this session only', async (_, leave) => {
    await verify();
    await passwordFields();
    await leave(page);
    await expectSignedOut(page);
    await waitFor(() => expect(signedOutWith.mock.calls).toEqual([['local']]));
  });

  it.each(WAYS_OUT)('leaving by %s while the code is checked ends it too', async (_, leave) => {
    let accept = () => {};
    codeGate = new Promise(resolve => (accept = resolve));
    await verify();
    await waitFor(() => expect(codeAsked).toHaveBeenCalled());
    await leave(page);
    accept();
    await waitFor(() => expect(signedOutWith.mock.calls).toEqual([['local']]));
    await expectSignedOut(page);
  });

  it('closing or reloading the page ends it at the next page load', async () => {
    await verify();
    await passwordFields();
    // Two copies of the app: the first one never runs its clean-up, as when a tab closes.
    const next = await loadPage('/dashboard');
    await expectSignedOut(next);
    await waitFor(() => expect(next.router.state.location.pathname).toBe('/login'));
  });

  it('a saved password signs in and stays signed in after a reload', async () => {
    await verify();
    for (const field of await passwordFields()) await userEvent.type(field, 'Str0ng!passw0rd');
    await click('button', /^(Set password and continue|Create account|Update password)$/);
    await waitFor(() =>
      expect(page.store.getState()).toMatchObject({
        isAuthenticated: true,
        tokens: { access_token: 'access' },
      })
    );
    page.unmount();
    const next = await loadPage('/best-360-virtual-tour-software');
    expect(next.store.getState().isAuthenticated).toBe(true);
    expect(signedOutWith).not.toHaveBeenCalled();
  });
});

it('Back on the sign-in password step ends the session and asks who signs in', async () => {
  known = false;
  const page = await loadPage('/login');
  await enterCode();
  await verify();
  await passwordFields();
  await click('button', 'Back');
  await expectSignedOut(page);
  expect(screen.getByLabelText('Email address')).toBeInTheDocument();
  expect(signedOutWith.mock.calls).toEqual([['local']]);
});

it('says that the session has ended when another tab ended it', async () => {
  known = false;
  await loadPage('/login');
  await enterCode();
  await verify();
  await passwordFields();
  const other = await loadPage('/best-360-virtual-tour-software');
  await expectSignedOut(other);
  for (const field of await passwordFields()) await userEvent.type(field, 'Str0ng!passw0rd');
  await click('button', 'Set password and continue');
  expect(await screen.findByRole('alert')).toHaveTextContent(
    'Your session has ended. Please sign in again.'
  );
});

it('a wrong reset code leaves the session that was open before', async () => {
  known = true;
  localStorage.setItem(STORAGE_KEYS.AUTH_TOKENS, JSON.stringify(session));
  const page = await loadPage('/forgot-password');
  codeIsRight = false;
  await enterCode();
  await verify();
  await screen.findByRole('alert');
  page.unmount();
  const next = await loadPage('/best-360-virtual-tour-software');
  expect(next.store.getState().isAuthenticated).toBe(true);
  expect(signedOutWith).not.toHaveBeenCalled();
});

describe.each([
  [
    'a password',
    (auth: Auth) => auth.signInWithPassword({ phone: '+910000000000', password: 'x' }),
  ],
  [
    'an email and password',
    (auth: Auth) => auth.signInWithEmailPassword({ email: 'a@example.com', password: 'x' }),
  ],
  ['Google', (auth: Auth) => auth.exchangeCodeForSession('abc')],
  ['a code', (auth: Auth) => auth.verifyEmailOtp({ email: 'a@example.com', token: '123456' })],
  [
    'a code for a new password',
    (auth: Auth) =>
      auth.verifyEmailOtp({ email: 'a@example.com', token: '123456', newPassword: true }),
  ],
])('%s in a tab that was open before', (name, signIn) => {
  let tab: Page;
  beforeEach(async () => {
    tab = await loadPage('/login');
    // Another tab has opened a session with a code and still asks for the new password.
    localStorage.setItem(STORAGE_KEYS.AUTH_TOKENS, JSON.stringify(session));
    localStorage.setItem(STORAGE_KEYS.PASSWORD_PENDING, '1');
    localStorage.setItem(`${STORAGE_KEYS.AUTH_TOKENS}-code-verifier`, JSON.stringify('verifier'));
  });

  it('that is refused does not make the unfinished session count', async () => {
    codeIsRight = passwordIsRight = false;
    await expect(signIn(tab.supabaseAuth)).rejects.toThrow();
    await expectSignedOut(await loadPage('/dashboard'));
  });

  it.skipIf(name === 'a code for a new password')('that is accepted counts at once', async () => {
    await signIn(tab.supabaseAuth);
    // The listener of the store must not take the new session for the unfinished one.
    await waitFor(() => expect(tab.store.getState().isAuthenticated).toBe(true));
    const next = await loadPage('/best-360-virtual-tour-software');
    expect(next.store.getState().isAuthenticated).toBe(true);
  });
});
