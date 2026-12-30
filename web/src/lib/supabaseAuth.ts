import { clearSessionTouch } from './customerTouch';
import {
  AuthClient,
  type AuthChangeEvent,
  type Session,
  type VerifyOtpParams,
} from '@supabase/auth-js';
import { STORAGE_KEYS, SUPABASE_PUBLISHABLE_KEY, SUPABASE_URL } from '@/constants';
import { mapSupabaseAuthError, type AuthErrorContext } from '@/lib/authErrors';
import { isSameOriginPath } from '@/utils/url';
import type { AuthTokens } from '@/types';

/**
 * The user-facing message, with the original Supabase `status`, `code` and
 * `__isAuthError` marker kept on the Error so callers can still tell a
 * credential rejection (4xx) from a transient failure.
 */
function mappedError(error: unknown, context: AuthErrorContext = 'login'): Error {
  const mapped = new Error(mapSupabaseAuthError(error, context)) as Error & {
    status?: number;
    code?: string;
    __isAuthError?: boolean;
  };
  if (error && typeof error === 'object') {
    const source = error as { status?: unknown; code?: unknown; __isAuthError?: unknown };
    if (typeof source.status === 'number') mapped.status = source.status;
    if (typeof source.code === 'string') mapped.code = source.code;
    if (source.__isAuthError === true) mapped.__isAuthError = true;
  }
  return mapped;
}

export type SupabaseAuthEvent = 'INITIAL_SESSION' | 'SIGNED_IN' | 'SIGNED_OUT' | 'TOKEN_REFRESHED';

export interface SupabaseSession extends AuthTokens {
  expires_at: number;
  user?: Record<string, unknown> | null;
}

type AuthStateListener = (event: SupabaseAuthEvent, session: SupabaseSession | null) => void;
const IS_TEST_MODE = import.meta.env.MODE === 'test' || import.meta.env.VITEST === 'true';

if (!IS_TEST_MODE && (!SUPABASE_URL || !SUPABASE_PUBLISHABLE_KEY)) {
  throw new Error(
    'Missing Supabase configuration. Set VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY.'
  );
}

/** Must the code that this tab checks be followed by a new password? */
let codeNeedsPassword = false;

/**
 * Sets or clears the password mark when the server accepts a sign-in. A refused one changes
 * nothing: the stored session can be the unfinished one of another tab. The mark is right before
 * the client stores the new session and tells every tab about it.
 */
const fetchAndMark: typeof fetch = async (input, init) => {
  const response = await fetch(input, init);
  const url = String(input);
  const isCode = url.endsWith('/verify');
  if (response.ok && (isCode || /grant_type=(password|pkce)/.test(url))) {
    setPasswordPending(isCode && codeNeedsPassword);
  }
  return response;
};

// Only the sign-in part of Supabase is used, so only that part is downloaded. The address
// and the headers are the ones that createClient() of supabase-js gives this client.
const supabase =
  SUPABASE_URL && SUPABASE_PUBLISHABLE_KEY
    ? {
        auth: new AuthClient({
          url: new URL('auth/v1', SUPABASE_URL.replace(/\/?$/, '/')).href,
          headers: {
            Authorization: `Bearer ${SUPABASE_PUBLISHABLE_KEY}`,
            apikey: SUPABASE_PUBLISHABLE_KEY,
          },
          flowType: 'pkce',
          detectSessionInUrl: false,
          persistSession: true,
          autoRefreshToken: true,
          storageKey: STORAGE_KEYS.AUTH_TOKENS,
          fetch: fetchAndMark,
        }),
      }
    : null;

let cachedSession: SupabaseSession | null = null;

/**
 * Some codes only allow the person to choose a new password (sign-up, reset, an
 * account without one). Supabase still stores the session at once, so a mark in
 * localStorage says that it does not count until the password is saved. A page
 * load that finds the mark ends the session.
 */
function setPasswordPending(pending: boolean): void {
  try {
    if (pending) localStorage.setItem(STORAGE_KEYS.PASSWORD_PENDING, '1');
    else localStorage.removeItem(STORAGE_KEYS.PASSWORD_PENDING);
  } catch {
    // Storage is blocked: Supabase then keeps the session in memory only.
  }
}

function isPasswordPending(): boolean {
  try {
    return localStorage.getItem(STORAGE_KEYS.PASSWORD_PENDING) !== null;
  } catch {
    return false;
  }
}

/** The code check that this tab must follow with a new password. */
let pendingCode: Promise<unknown> | null = null;

/**
 * Resolves once the persisted session (if any) has been restored from
 * storage on boot. Auth bootstrap (`authStore.checkAuth`) must await this
 * before reading {@link getTokens} — otherwise the async restore can lose
 * the race and a user with a valid stored session is silently treated as
 * signed out on cold load.
 */
export const sessionReady: Promise<void> = supabase
  ? supabase.auth.getSession().then(async ({ data }) => {
      if (data.session && isPasswordPending()) await supabase.auth.signOut({ scope: 'local' });
      else cachedSession = normalizeSession(data.session);
    }).catch(() => {
      // Storage/boot failure (e.g. privacy mode): treat as signed out rather
      // than rejecting, which would strand checkAuth on an infinite spinner.
      cachedSession = null;
    })
  : Promise.resolve();

function nowEpochSeconds(): number {
  return Math.floor(Date.now() / 1000);
}

function normalizeSession(session: Session | null): SupabaseSession | null {
  if (!session) return null;
  return {
    access_token: session.access_token,
    refresh_token: session.refresh_token,
    expires_in: session.expires_in,
    token_type: session.token_type,
    expires_at: session.expires_at ?? nowEpochSeconds() + session.expires_in,
    user: session.user as unknown as Record<string, unknown>,
  };
}

function requireClient() {
  if (!supabase) {
    throw new Error(
      'Missing Supabase configuration (VITE_SUPABASE_URL / VITE_SUPABASE_PUBLISHABLE_KEY)'
    );
  }
  return supabase;
}

async function openWithCode(
  params: VerifyOtpParams,
  newPassword = false
): Promise<SupabaseSession> {
  const client = requireClient();
  codeNeedsPassword = newPassword;
  const check = client.auth.verifyOtp(params);
  pendingCode = newPassword ? check : null;
  const { data, error } = await check;
  if (error || !data.session) {
    throw mappedError(error, 'otp');
  }
  cachedSession = normalizeSession(data.session);
  return cachedSession!;
}

/** sessionStorage key for post-OAuth relative path (not put on redirectTo). */
export const OAUTH_NEXT_STORAGE_KEY = STORAGE_KEYS.OAUTH_NEXT;

/**
 * Same-site relative path predicate (rejects absolute URLs and protocol-relative
 * `//host` strings that would escape the origin). Shared by stash/consume.
 */
function isSafeSameSitePath(path: string | null | undefined): path is string {
  return isSameOriginPath(path);
}

/**
 * Clean allowlist-stable callback URL for Supabase redirectTo.
 * Never includes query params — those break exact allowlist matching.
 */
export function buildCleanOAuthCallbackUrl(): string {
  const isProd = import.meta.env.PROD;
  const base =
    !isProd && import.meta.env.VITE_AUTH_REDIRECT_URL
      ? String(import.meta.env.VITE_AUTH_REDIRECT_URL)
      : window.location.origin;
  const url = new URL('/auth/callback', base);
  if (url.hostname.startsWith('www.')) {
    url.hostname = url.hostname.slice(4);
  }
  url.search = '';
  url.hash = '';
  return url.toString();
}

/** Stash a safe same-site path for AuthCallbackPage after OAuth. */
export function stashOAuthNext(next?: string | null, fallback = '/'): void {
  if (typeof sessionStorage === 'undefined') return;
  try {
    sessionStorage.setItem(OAUTH_NEXT_STORAGE_KEY, isSafeSameSitePath(next) ? next : fallback);
  } catch {
    // Private mode / quota
  }
}

/** Read and clear stashed path; fall back to URL next param then fallback. */
export function consumeOAuthNext(urlNext?: string | null, fallback = '/'): string {
  let stored: string | null = null;
  if (typeof sessionStorage !== 'undefined') {
    try {
      stored = sessionStorage.getItem(OAUTH_NEXT_STORAGE_KEY);
      sessionStorage.removeItem(OAUTH_NEXT_STORAGE_KEY);
    } catch {
      stored = null;
    }
  }
  const candidate = stored ?? urlNext ?? null;
  return isSafeSameSitePath(candidate) ? candidate : fallback;
}

function mapEvent(event: AuthChangeEvent): SupabaseAuthEvent {
  if (event === 'INITIAL_SESSION') return 'INITIAL_SESSION';
  if (event === 'SIGNED_OUT') return 'SIGNED_OUT';
  if (event === 'TOKEN_REFRESHED') return 'TOKEN_REFRESHED';
  return 'SIGNED_IN';
}

export const supabaseAuth = {
  getSession(): SupabaseSession | null {
    return cachedSession;
  },

  getTokens(): AuthTokens | null {
    const session = this.getSession();
    if (!session) return null;
    const { access_token, refresh_token, expires_in, token_type } = session;
    return { access_token, refresh_token, expires_in, token_type };
  },

  onAuthStateChange(listener: AuthStateListener): { unsubscribe: () => void } {
    if (!supabase) {
      return { unsubscribe: () => undefined };
    }
    const {
      data: { subscription },
    } = supabase.auth.onAuthStateChange((event, session) => {
      if (cachedSession && (event === 'SIGNED_OUT' ||
          (session && cachedSession.user?.id !== session.user?.id))) clearSessionTouch();
      cachedSession = normalizeSession(session);
      listener(mapEvent(event), cachedSession);
    });
    return {
      unsubscribe: () => subscription.unsubscribe(),
    };
  },

  /**
   * The current access token. Pass the token a 401 rejected to get another one:
   * getSession() only checks the local expiry, so it keeps returning a token
   * that the server has revoked.
   */
  async getAccessToken(rejectedToken?: string | null): Promise<string | null> {
    const client = requireClient();
    let { session } = (await client.auth.getSession()).data;
    if (rejectedToken && session?.access_token === rejectedToken) {
      const { data, error } = await client.auth.refreshSession();
      if (error) throw error;
      session = data.session;
    }
    cachedSession = normalizeSession(session);
    return cachedSession?.access_token ?? null;
  },

  async signInWithPassword(payload: { phone: string; password: string }): Promise<SupabaseSession> {
    const client = requireClient();
    const { data, error } = await client.auth.signInWithPassword({
      phone: payload.phone,
      password: payload.password,
    });
    if (error || !data.session) {
      throw mappedError(error);
    }
    cachedSession = normalizeSession(data.session);
    return cachedSession!;
  },

  async signInWithEmailPassword(payload: {
    email: string;
    password: string;
  }): Promise<SupabaseSession> {
    const client = requireClient();
    const { data, error } = await client.auth.signInWithPassword({
      email: payload.email,
      password: payload.password,
    });
    if (error || !data.session) {
      throw mappedError(error);
    }
    cachedSession = normalizeSession(data.session);
    return cachedSession!;
  },

  async signOut(): Promise<void> {
    if (cachedSession) clearSessionTouch();
    if (!supabase) return;
    await supabase.auth.signOut();
    cachedSession = null;
  },

  /** Is the stored session one that still needs a new password? */
  isPasswordPending,

  /** End, in this browser only, a session that this tab opened with a code and no password yet. */
  async endPasswordPending(): Promise<void> {
    const check = pendingCode;
    pendingCode = null;
    await check;
    if (check && isPasswordPending()) await supabase?.auth.signOut({ scope: 'local' });
  },

  async requestOtp(payload: {
    phone: string;
    shouldCreateUser?: boolean;
    data?: Record<string, unknown>;
  }): Promise<void> {
    const client = requireClient();
    const { error } = await client.auth.signInWithOtp({
      phone: payload.phone,
      options: { shouldCreateUser: payload.shouldCreateUser ?? false, data: payload.data },
    });
    if (error) {
      throw mappedError(error);
    }
  },

  /**
   * Send a 6-digit email OTP (channel: 'email'). Used by the verified/unverified
   * login state-machine and email-first signup.
   */
  async requestEmailOtp(payload: {
    email: string;
    shouldCreateUser?: boolean;
    data?: Record<string, unknown>;
  }): Promise<void> {
    const client = requireClient();
    const { error } = await client.auth.signInWithOtp({
      email: payload.email,
      options: { shouldCreateUser: payload.shouldCreateUser ?? false, data: payload.data },
    });
    if (error) {
      throw mappedError(error);
    }
  },

  async verifyOtp(payload: {
    phone: string;
    token: string;
    type?: 'sms' | 'phone_change';
    newPassword?: boolean;
  }): Promise<SupabaseSession> {
    const { phone, token, type = 'sms', newPassword } = payload;
    return openWithCode({ phone, token, type }, newPassword);
  },

  /**
   * Verify a 6-digit email OTP (type: 'email' for signup/login, 'email_change'
   * when adding/changing an email on an authenticated account).
   */
  async verifyEmailOtp(payload: {
    email: string;
    token: string;
    type?: 'email' | 'email_change';
    newPassword?: boolean;
  }): Promise<SupabaseSession> {
    const { email, token, type = 'email', newPassword } = payload;
    return openWithCode({ email, token, type }, newPassword);
  },

  async updatePassword(newPassword: string): Promise<void> {
    const client = requireClient();
    const { error } = await client.auth.updateUser({ password: newPassword });
    if (error) {
      throw mappedError(error);
    }
    setPasswordPending(false);
  },

  /**
   * Start the Google OAuth redirect flow. Redirects the browser to Google, which
   * returns to `${origin}/auth/callback?code=...` for exchangeCodeForSession().
   * INTERNAL tool: any Google user can authenticate, but the role guard bounces
   * non-staff after the session is established.
   *
   * `redirectTo` must be a clean origin callback with no query string (Supabase
   * allowlist). Pass the post-login path via {@link stashOAuthNext} instead.
   * In production the callback is always `window.location.origin/auth/callback`;
   * `VITE_AUTH_REDIRECT_URL` is dev-only.
   */
  async signInWithGoogle(redirectTo?: string): Promise<void> {
    const client = requireClient();
    const cleanRedirect =
      redirectTo ??
      buildCleanOAuthCallbackUrl();
    const { error } = await client.auth.signInWithOAuth({
      provider: 'google',
      options: {
        redirectTo: cleanRedirect,
      },
    });
    if (error) {
      throw mappedError(error);
    }
  },

  /**
   * Exchange the OAuth `code` returned to /auth/callback for a session.
   * The Zustand store's onAuthStateChange listener picks up the new session.
   */
  async exchangeCodeForSession(code: string): Promise<SupabaseSession> {
    const client = requireClient();
    const { data, error } = await client.auth.exchangeCodeForSession(code);
    if (error || !data.session) {
      throw mappedError(error);
    }
    cachedSession = normalizeSession(data.session);
    return cachedSession!;
  },
};
