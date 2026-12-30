/**
 * The whole app with the real API client, auth store and Supabase client, when
 * the server refuses the stored or new session, or fails for a moment.
 */
import { beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axios from 'axios';
import type { InternalAxiosRequestConfig } from 'axios';
import App from '@/App';
import { apiClient } from '@/api';
import { STORAGE_KEYS } from '@/constants';
import { router } from '@/lib/router';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { useAuthStore } from '@/stores';
import { makePublicScene, makePublicTour, makeUser } from '@/test/fixtures';

// The Supabase client is made when its module loads.
vi.hoisted(() => {
  vi.stubEnv('VITE_SUPABASE_URL', 'https://example.supabase.co');
  vi.stubEnv('VITE_SUPABASE_PUBLISHABLE_KEY', 'test-publishable-key');
});

vi.mock('@/components/features/PanoramaViewer', () => ({
  PanoramaViewer: () => <div data-testid="panorama-viewer" />,
}));

const INACTIVE = { status: 403, code: 'USER_INACTIVE', message: 'This account is deactivated.' };
const REVOKED = { status: 401, code: 'TOKEN_INVALID', message: 'Invalid token.' };

/** Not an answer about the session: the account is fine. */
const DOWN = { status: 503, code: 'SERVICE_UNAVAILABLE', message: 'Try again later.' };

const session = {
  access_token: 'access',
  refresh_token: 'refresh',
  token_type: 'bearer',
  expires_in: 3600,
  expires_at: Math.floor(Date.now() / 1000) + 3600,
  user: { id: 'user-1', aud: 'authenticated', app_metadata: {}, user_metadata: {} },
};

const secondSession = {
  ...session,
  access_token: 'access-2',
  refresh_token: 'refresh-2',
  user: { ...session.user, id: 'user-2' },
};

/** The answer to every call of the signed-in account; null gives the profile of the token. */
let refusal: typeof INACTIVE | null = INACTIVE;
/** Each answer waits for its gate. */
let tourGate: Promise<void> = Promise.resolve();
let accountGate: Promise<void> = Promise.resolve();
let secondGate: Promise<void> = Promise.resolve();
const tourAsked = vi.fn();
const accountAsked = vi.fn();
const secondAsked = vi.fn();
const hardRedirect = vi.fn();

async function answer(config: InternalAxiosRequestConfig) {
  const reply = (status: number, data: unknown, headers = {}) => ({
    status,
    data,
    statusText: '',
    headers,
    config,
  });
  if (config.url?.startsWith('/public/tours/')) {
    tourAsked();
    await tourGate;
    return reply(
      200,
      makePublicTour({ id: 'tour-1', title: 'Demo Flat', scenes: [makePublicScene()] })
    );
  }
  const second = config.headers.Authorization === 'Bearer access-2';
  (second ? secondAsked : accountAsked)();
  await (second ? secondGate : accountGate);
  if (!refusal) {
    const user = second ? { id: 2, supabase_user_id: 'user-2' } : { supabase_user_id: 'user-1' };
    return reply(200, makeUser(user));
  }
  const { status, code, message } = refusal;
  // Without the header the client waits seconds before each of its retries.
  const response = reply(status, { error: { code, message } }, { 'retry-after': '0' });
  throw new axios.AxiosError(message, String(status), config, undefined, response);
}

beforeAll(async () => {
  // Its first load can take longer than a test waits.
  await import('@/pages/PublicTourPage');
  vi.spyOn(console, 'error').mockImplementation(() => {});
  apiClient.defaults.adapter = answer;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL) => {
    const url = String(input);
    if (url.includes('grant_type=pkce')) return Response.json(session);
    if (url.includes('grant_type=password')) return Response.json(secondSession);
    if (url.includes('grant_type=refresh_token'))
      return Response.json({ code: 'refresh_token_not_found', msg: 'gone' }, { status: 400 });
    return new Response(null, { status: 204 });
  });
  // jsdom cannot load another page: record the attempt.
  const real = window.location;
  Object.defineProperty(window, 'location', {
    configurable: true,
    value: {
      get origin() {
        return real.origin;
      },
      get href() {
        return real.href;
      },
      get pathname() {
        return real.pathname;
      },
      get search() {
        return real.search;
      },
      get hash() {
        return real.hash;
      },
      replace: hardRedirect,
    },
  });
});

beforeEach(() => {
  hardRedirect.mockClear();
  refusal = INACTIVE;
  tourGate = Promise.resolve();
  accountGate = Promise.resolve();
  secondGate = Promise.resolve();
  accountAsked.mockClear();
  secondAsked.mockClear();
  useAuthStore.setState(useAuthStore.getInitialState());
});

/** Open `path` like a page load of a browser that has a stored session. */
async function openSignedIn(path: string) {
  localStorage.setItem(STORAGE_KEYS.AUTH_TOKENS, JSON.stringify(session));
  await supabaseAuth.getAccessToken();
  await act(() => router.navigate(path));
  render(<App />);
}

const signedOut = () =>
  waitFor(() => {
    expect(supabaseAuth.getTokens()).toBeNull();
    expect(useAuthStore.getState()).toMatchObject({ tokens: null, isLoading: false });
  });

describe.each([
  ['a deactivated account', INACTIVE, 'Action not allowed.'],
  ['a revoked session', REVOKED, 'Your session has expired. Please log in again.'],
])('%s', (_, answerOfServer, reason) => {
  beforeEach(() => {
    refusal = answerOfServer;
  });

  it.each(['/view/tour-1', '/embed/tour-1'])('stays on the public tour at %s', async path => {
    await openSignedIn(path);
    await signedOut();

    expect(await screen.findByTestId('panorama-viewer')).toBeInTheDocument();
    expect(router.state.location.pathname).toBe(path);
    expect(hardRedirect).not.toHaveBeenCalled();
  });

  it('still shows a public tour that answers after the sign-out', async () => {
    let refuse = () => {};
    let sendTour = () => {};
    accountGate = new Promise(resolve => (refuse = resolve));
    tourGate = new Promise(resolve => (sendTour = resolve));
    await openSignedIn('/view/tour-1');
    await waitFor(() => expect(tourAsked).toHaveBeenCalled());
    refuse();
    await signedOut();
    sendTour();

    expect(await screen.findByTestId('panorama-viewer')).toBeInTheDocument();
  });

  it('leaves a protected page for the login page, which knows the way back', async () => {
    await openSignedIn('/tours?status=draft');
    await signedOut();

    await waitFor(() => expect(router.state.location.pathname).toBe('/login'));
    expect(router.state.location.state).toMatchObject({
      from: { pathname: '/tours', search: '?status=draft' },
    });
    expect(hardRedirect).not.toHaveBeenCalled();
  });

  it('shows on the login page why the Google sign-in failed', async () => {
    localStorage.setItem(`${STORAGE_KEYS.AUTH_TOKENS}-code-verifier`, JSON.stringify('verifier'));
    await act(() => router.navigate('/auth/callback?code=abc'));
    render(<App />);

    expect(await screen.findByRole('alert')).toHaveTextContent(reason);
    expect(router.state.location.pathname).toBe('/login');
    expect(hardRedirect).not.toHaveBeenCalled();
  });
});

describe('a server failure at start', () => {
  const retry = () => screen.findByRole('button', { name: 'Retry' });
  beforeEach(() => {
    refusal = DOWN;
  });

  it.each(['/tours?status=draft', '/profile', '/tours/tour-1/edit'])(
    'offers a retry at %s and signs in when the server is back',
    async path => {
      await openSignedIn(path);
      await userEvent.click(await retry());
      expect(await retry()).toBeInTheDocument();
      const { pathname, search } = router.state.location;
      expect(pathname + search).toBe(path);
      expect(supabaseAuth.getTokens()).toMatchObject({ access_token: 'access' });

      refusal = null;
      await userEvent.click(await retry());
      await waitFor(() => expect(useAuthStore.getState().isAuthenticated).toBe(true));
      expect(router.state.location.pathname).toBe(pathname);
      expect(screen.queryByRole('button', { name: 'Retry' })).not.toBeInTheDocument();
    }
  );

  it('opens the login page when the server then refuses the session', async () => {
    await openSignedIn('/tours');
    const button = await retry();
    refusal = REVOKED;
    await userEvent.click(button);
    await signedOut();
    await waitFor(() => expect(router.state.location.pathname).toBe('/login'));
  });

  it.each(['/view/tour-1', '/embed/tour-1'])('leaves the public tour at %s alone', async path => {
    await openSignedIn(path);
    await waitFor(() => expect(useAuthStore.getState().isLoading).toBe(false));

    expect(await screen.findByTestId('panorama-viewer')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Retry' })).not.toBeInTheDocument();
  });

  it('leaves the public home page alone', async () => {
    await openSignedIn('/');
    await waitFor(() => expect(useAuthStore.getState().isLoading).toBe(false));

    expect(router.state.location.pathname).toBe('/');
    expect(screen.queryByRole('button', { name: 'Retry' })).not.toBeInTheDocument();
  });
});

describe('another tab signs in as another account', () => {
  it.each([
    ['the account is loaded', null],
    ['the server fails', DOWN],
  ])('says that it could not load the account only when it could not: %s', async (_, then) => {
    refusal = null;
    await openSignedIn('/tours');
    await waitFor(() => expect(useAuthStore.getState().isAuthenticated).toBe(true));

    let send = () => {};
    secondGate = new Promise(resolve => (send = resolve));
    refusal = then;
    // What the other tab stores and tells this one.
    localStorage.setItem(STORAGE_KEYS.AUTH_TOKENS, JSON.stringify(secondSession));
    const channel = new BroadcastChannel(STORAGE_KEYS.AUTH_TOKENS);
    channel.postMessage({ event: 'SIGNED_IN', session: secondSession });
    await waitFor(() => expect(secondAsked).toHaveBeenCalled());
    channel.close();

    expect(await screen.findByText('Checking authentication...')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Retry' })).not.toBeInTheDocument();
    send();
    if (then) expect(await screen.findByRole('button', { name: 'Retry' })).toBeInTheDocument();
    else await waitFor(() => expect(useAuthStore.getState().user?.id).toBe(2));
    expect(useAuthStore.getState().isLoading).toBe(false);
    expect(router.state.location.pathname).toBe('/tours');
  });
});

// The client drops an answer whose account no longer owns the session, so the
// store needs no check of its own.
describe.each(['checkAuth', 'fetchCurrentUser'] as const)('a profile that %s asked for', load => {
  it.each([
    ['a sign-out', () => supabaseAuth.signOut(), { user: null, tokens: null, isAuthenticated: false }],
    [
      'a sign-in of another account',
      () => supabaseAuth.signInWithEmailPassword({ email: 'two@example.com', password: 'secret' }),
      { user: { id: 2 }, tokens: { access_token: 'access-2' }, isAuthenticated: true },
    ],
  ])('is ignored when it arrives after %s', async (_, change, expected) => {
    refusal = null;
    await supabaseAuth.signOut();
    localStorage.setItem(STORAGE_KEYS.AUTH_TOKENS, JSON.stringify(session));
    await supabaseAuth.getAccessToken();
    let send = () => {};
    accountGate = new Promise(resolve => (send = resolve));

    const loading = useAuthStore.getState()[load]();
    await waitFor(() => expect(accountAsked).toHaveBeenCalled());
    await change();
    send();
    await loading;

    await waitFor(() =>
      expect(useAuthStore.getState()).toMatchObject({ ...expected, isLoading: false })
    );
  });
});
