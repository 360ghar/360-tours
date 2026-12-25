import * as fc from 'fast-check';
import { describe, it, expect, beforeEach, vi } from 'vitest';
import { useAuthStore } from '@/stores/authStore';
import { authApi } from '@/api';
import { accountSignal } from '@/lib/accountStorage';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { ERROR_MESSAGES } from '@/constants';
import type { User, AuthTokens } from '@/types';

// Mock the API
vi.mock('@/api', () => ({
  authApi: {
    completeSession: vi.fn(),
    logout: vi.fn(),
    getCurrentUser: vi.fn(),
    checkIdentifierStatus: vi.fn(),
    recordLastMethod: vi.fn().mockResolvedValue(undefined),
  },
}));

type AuthListener = (event: string, session: object | null) => Promise<void>;
// The store subscribes once per page load, so keep its listener for the whole file.
const auth = vi.hoisted((): { listener?: AuthListener } => ({}));

vi.mock('@/lib/supabaseAuth', () => ({
  sessionReady: Promise.resolve(),
  supabaseAuth: {
    getTokens: vi.fn(),
    onAuthStateChange: vi.fn((listener: AuthListener) => {
      auth.listener = listener;
      return { unsubscribe: vi.fn() };
    }),
    signInWithPassword: vi.fn(),
    signInWithEmailPassword: vi.fn(),
    verifyOtp: vi.fn(),
    verifyEmailOtp: vi.fn(),
    updatePassword: vi.fn().mockResolvedValue(undefined),
  },
}));

// Helper to create a mock user
const createMockUser = (overrides?: Partial<User>): User => ({
  id: 1,
  supabase_user_id: 'supabase-user-id',
  email: 'test@example.com',
  phone: '+1234567890',
  full_name: 'Test User',
  date_of_birth: null,
  profile_image_url: null,
  role: 'user',
  is_active: true,
  is_verified: true,
  preferences: {},
  notification_settings: {},
  privacy_settings: {},
  created_at: '2024-01-01T00:00:00Z',
  updated_at: '2024-01-01T00:00:00Z',
  ...overrides,
});

// Helper to create mock tokens
const createMockTokens = (overrides?: Partial<AuthTokens>): AuthTokens => ({
  access_token: 'access-token',
  refresh_token: 'refresh-token',
  expires_in: 3600,
  token_type: 'bearer',
  ...overrides,
});

const createMockSession = (overrides?: Partial<AuthTokens & { expires_at: number }>) => ({
  ...createMockTokens(),
  expires_at: 1_700_000_000,
  user: null,
  ...overrides,
});

describe('authStore', () => {
  beforeEach(() => {
    // Reset store to initial state
    useAuthStore.setState({
      user: null,
      tokens: null,
      isAuthenticated: false,
      isLoading: false,
      error: null,
    });
    vi.clearAllMocks();
    window.localStorage.clear();
  });

  describe('initial state', () => {
    it('has correct initial state (boot starts in checking state)', () => {
      // The shared beforeEach resets to an idle test state; assert against the
      // true factory initial state here.
      useAuthStore.setState(useAuthStore.getInitialState());
      const state = useAuthStore.getState();
      expect(state.user).toBeNull();
      expect(state.tokens).toBeNull();
      expect(state.isAuthenticated).toBe(false);
      expect(state.isLoading).toBe(true);
      expect(state.error).toBeNull();
    });
  });

  describe('setUser', () => {
    it('sets user and updates isAuthenticated to true', () => {
      const mockUser = createMockUser();

      useAuthStore.getState().setUser(mockUser);

      const state = useAuthStore.getState();
      expect(state.user).toEqual(mockUser);
      expect(state.isAuthenticated).toBe(true);
    });

    it('sets isAuthenticated to false when user is null', () => {
      useAuthStore.getState().setUser(null);

      const state = useAuthStore.getState();
      expect(state.user).toBeNull();
      expect(state.isAuthenticated).toBe(false);
    });
  });

  describe('login failure compensation', () => {
    it('preserves the Supabase session when completeSession fails transiently', async () => {
      const session = createMockSession();
      vi.mocked(supabaseAuth.signInWithEmailPassword).mockResolvedValue(session);
      // The credential step succeeded; GET /users/me then 5xx'd.
      vi.mocked(authApi.completeSession).mockRejectedValue({
        response: { status: 502, data: {} },
        message: 'Request failed with status code 502',
      });

      await expect(
        useAuthStore.getState().loginWithPassword('email', 'test@example.com', 'password')
      ).rejects.toBeTruthy();

      // A transient backend failure must never revoke the refresh token.
      expect(authApi.logout).not.toHaveBeenCalled();
      expect(useAuthStore.getState().error).toBeTruthy();
      expect(useAuthStore.getState().isLoading).toBe(false);
    });

    it('discards the session when Supabase rejects the credentials', async () => {
      const authApiError = Object.assign(new Error('Invalid login credentials'), {
        __isAuthError: true,
        status: 400,
      });
      vi.mocked(supabaseAuth.signInWithEmailPassword).mockRejectedValue(authApiError);

      await expect(
        useAuthStore.getState().loginWithPassword('email', 'test@example.com', 'nope')
      ).rejects.toBeTruthy();

      expect(authApi.logout).toHaveBeenCalled();
      expect(useAuthStore.getState()).toMatchObject({
        user: null,
        isAuthenticated: false,
        isLoading: false,
        error: 'Invalid email/phone or password.',
      });
    });
  });

  describe('identifier auth completion', () => {
    it('completes email password login through the canonical session helper', async () => {
      const session = createMockSession();
      const auth = {
        user: createMockUser(),
        tokens: createMockTokens({ access_token: 'completed-access-token' }),
      };
      vi.mocked(supabaseAuth.signInWithEmailPassword).mockResolvedValue(session);
      vi.mocked(authApi.completeSession).mockResolvedValue(auth);

      await useAuthStore.getState().loginWithPassword('email', 'test@example.com', 'password');

      expect(supabaseAuth.signInWithEmailPassword).toHaveBeenCalledWith({
        email: 'test@example.com',
        password: 'password',
      });
      expect(authApi.completeSession).toHaveBeenCalledWith(session);
      expect(authApi.getCurrentUser).not.toHaveBeenCalled();
      expect(authApi.recordLastMethod).toHaveBeenCalledWith('email_password');

      const state = useAuthStore.getState();
      expect(state.user).toEqual(auth.user);
      expect(state.tokens).toEqual(auth.tokens);
      expect(state.isAuthenticated).toBe(true);
      expect(state.isLoading).toBe(false);
      expect(state.error).toBeNull();

      const stored = JSON.parse(window.localStorage.getItem('360ghar:lastAuthMethod') ?? '{}');
      expect(stored.method).toBe('email_password');
      expect(stored.identifierHint).toContain('@example.com');
    });

    it('completes phone OTP login through the same session helper', async () => {
      const session = createMockSession();
      const auth = {
        user: createMockUser(),
        tokens: createMockTokens({ access_token: 'otp-access-token' }),
      };
      vi.mocked(supabaseAuth.verifyOtp).mockResolvedValue(session);
      vi.mocked(authApi.completeSession).mockResolvedValue(auth);

      await useAuthStore.getState().verifyLoginOtp('phone', '+1234567890', '123456');

      expect(supabaseAuth.verifyOtp).toHaveBeenCalledWith({
        phone: '+1234567890',
        token: '123456',
      });
      expect(authApi.completeSession).toHaveBeenCalledWith(session);
      expect(authApi.getCurrentUser).not.toHaveBeenCalled();
      expect(authApi.recordLastMethod).toHaveBeenCalledWith('phone_otp');

      expect(useAuthStore.getState().user).toEqual(auth.user);
      expect(useAuthStore.getState().tokens).toEqual(auth.tokens);

      const stored = JSON.parse(window.localStorage.getItem('360ghar:lastAuthMethod') ?? '{}');
      expect(stored.method).toBe('phone_otp');
    });

    it('records password auth completion after setting a password without refetching user', async () => {
      await useAuthStore.getState().setPasswordAndComplete('phone', '+1234567890', 'new-password');

      expect(supabaseAuth.updatePassword).toHaveBeenCalledWith('new-password');
      expect(authApi.completeSession).not.toHaveBeenCalled();
      expect(authApi.getCurrentUser).not.toHaveBeenCalled();
      expect(authApi.recordLastMethod).toHaveBeenCalledWith('phone_password');
      expect(useAuthStore.getState().isLoading).toBe(false);
      expect(useAuthStore.getState().error).toBeNull();
    });
  });

  describe('logout', () => {
    it('clears auth state on logout', async () => {
      // Set up authenticated state
      useAuthStore.setState({
        user: createMockUser(),
        tokens: createMockTokens(),
        isAuthenticated: true,
      });

      vi.mocked(authApi.logout).mockResolvedValue(undefined);

      await useAuthStore.getState().logout();

      const state = useAuthStore.getState();
      expect(state.user).toBeNull();
      expect(state.tokens).toBeNull();
      expect(state.isAuthenticated).toBe(false);
    });

    it('clears auth state even if API call fails', async () => {
      useAuthStore.setState({
        user: createMockUser(),
        tokens: createMockTokens(),
        isAuthenticated: true,
      });

      vi.mocked(authApi.logout).mockRejectedValue(new Error('Network error'));

      await useAuthStore.getState().logout();

      const state = useAuthStore.getState();
      expect(state.user).toBeNull();
      expect(state.isAuthenticated).toBe(false);
    });
  });

  describe('fetchCurrentUser', () => {
    it('fetches and sets current user', async () => {
      const mockUser = createMockUser();

      vi.mocked(supabaseAuth.getTokens).mockReturnValue(createMockTokens());

      vi.mocked(authApi.getCurrentUser).mockResolvedValue(mockUser);

      await useAuthStore.getState().fetchCurrentUser();

      const state = useAuthStore.getState();
      expect(state.user).toEqual(mockUser);
      expect(state.isAuthenticated).toBe(true);
    });

    it('does nothing if no tokens', async () => {
      vi.mocked(supabaseAuth.getTokens).mockReturnValue(null);
      await useAuthStore.getState().fetchCurrentUser();

      expect(authApi.getCurrentUser).not.toHaveBeenCalled();
    });

    it('clears auth on session expiration', async () => {
      vi.mocked(supabaseAuth.getTokens).mockReturnValue(createMockTokens());

      vi.mocked(authApi.getCurrentUser).mockRejectedValue(
        new Error(ERROR_MESSAGES.SESSION_EXPIRED)
      );

      await useAuthStore.getState().fetchCurrentUser();

      const state = useAuthStore.getState();
      expect(state.user).toBeNull();
      expect(state.isAuthenticated).toBe(false);
    });

    it('preserves the current session on transient current-user errors', async () => {
      const user = createMockUser();
      const tokens = createMockTokens();
      useAuthStore.setState({ user, tokens, isAuthenticated: true });
      vi.mocked(supabaseAuth.getTokens).mockReturnValue(tokens);
      vi.mocked(authApi.getCurrentUser).mockRejectedValue(new Error('Network error'));

      await useAuthStore.getState().fetchCurrentUser();

      const state = useAuthStore.getState();
      expect(state.user).toEqual(user);
      expect(state.tokens).toEqual(tokens);
      expect(state.isAuthenticated).toBe(true);
      expect(state.isLoading).toBe(false);
      expect(authApi.logout).not.toHaveBeenCalled();
    });
  });

  describe('checkAuth', () => {
    it('verifies authentication status', async () => {
      const mockUser = createMockUser();

      vi.mocked(supabaseAuth.getTokens).mockReturnValue(createMockTokens());

      vi.mocked(authApi.getCurrentUser).mockResolvedValue(mockUser);

      await useAuthStore.getState().checkAuth();

      expect(useAuthStore.getState().isAuthenticated).toBe(true);
      expect(useAuthStore.getState().isLoading).toBe(false);
    });

    it('sets loading to false if no tokens', async () => {
      vi.mocked(supabaseAuth.getTokens).mockReturnValue(null);
      await useAuthStore.getState().checkAuth();

      expect(useAuthStore.getState().isLoading).toBe(false);
      expect(authApi.getCurrentUser).not.toHaveBeenCalled();
    });
  });

  describe('clearAuth', () => {
    it('clears all auth state', () => {
      useAuthStore.setState({
        user: createMockUser(),
        tokens: createMockTokens(),
        isAuthenticated: true,
        isLoading: true,
        error: 'Some error',
      });

      useAuthStore.getState().clearAuth();

      const state = useAuthStore.getState();
      expect(state.user).toBeNull();
      expect(state.tokens).toBeNull();
      expect(state.isAuthenticated).toBe(false);
      expect(state.isLoading).toBe(false);
      expect(state.error).toBeNull();
    });
  });

  // A sign-out in another tab arrives while GET /users/me is still open.
  it.each(['checkAuth', 'SIGNED_IN'])('ignores a profile that %s receives after a sign-out', async from => {
    vi.mocked(supabaseAuth.getTokens).mockReturnValue(null);
    await useAuthStore.getState().checkAuth();
    let answer!: (user: User) => void;
    vi.mocked(authApi.getCurrentUser).mockReturnValue(new Promise(resolve => (answer = resolve)));
    vi.mocked(supabaseAuth.getTokens).mockReturnValue(createMockTokens());
    const loading =
      from === 'checkAuth'
        ? useAuthStore.getState().checkAuth()
        : auth.listener!('SIGNED_IN', createMockSession());
    await vi.waitFor(() => expect(authApi.getCurrentUser).toHaveBeenCalled());
    await auth.listener!('SIGNED_OUT', null);
    answer(createMockUser());
    await loading;
    expect(useAuthStore.getState()).toMatchObject({
      user: null, tokens: null, isAuthenticated: false, isLoading: false,
    });
  });

  // Sign-up, password reset and a sign-in in another tab replace the Supabase session
  // without the store's login actions, while another account can still be signed in.
  describe('session changes from outside the store', () => {
    it('never shows one account with the session or the cached data of another', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => undefined);
      await useAuthStore.getState().checkAuth();
      const change = fc.record({
        event: fc.constantFrom('SIGNED_IN', 'TOKEN_REFRESHED', 'SIGNED_OUT'),
        id: fc.constantFrom(1, 2),
        reply: fc.constantFrom('ok', 'offline', 'refused'),
      });
      await fc.assert(
        fc.asyncProperty(fc.array(change, { maxLength: 8 }), async changes => {
          useAuthStore.setState({ user: null, tokens: null, isAuthenticated: false });
          for (const { event, id, reply } of changes) {
            const before = useAuthStore.getState().user?.id;
            const signal = accountSignal();
            if (reply === 'ok') vi.mocked(authApi.getCurrentUser).mockResolvedValue(
              createMockUser({ id, supabase_user_id: `auth-${id}` })
            );
            else vi.mocked(authApi.getCurrentUser).mockRejectedValue({
              response: { status: reply === 'offline' ? 503 : 401 },
            });
            await auth.listener!(event, event === 'SIGNED_OUT' ? null : {
              ...createMockSession(), user: { id: `auth-${id}` },
            });
            const { user, isAuthenticated } = useAuthStore.getState();
            const shown = user?.id;
            expect(isAuthenticated).toBe(shown !== undefined);
            if (shown !== undefined) expect(shown).toBe(id);
            if (before !== undefined && before !== shown) expect(signal.aborted).toBe(true);
          }
        })
      );
    });
  });
});
