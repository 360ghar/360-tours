import { beforeEach, describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom';
import { AuthCallbackPage } from '@/pages/auth/AuthCallbackPage';
import { authApi } from '@/api';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { useAuthStore } from '@/stores';
import type { User } from '@/types';

const user = { id: 1, email: 'a@example.com' } as User;

// Both calls load /users/me; the page may use either.
const { loadUser, signOut } = vi.hoisted(() => ({
  loadUser: vi.fn(),
  signOut: vi.fn().mockResolvedValue(undefined),
}));

vi.mock('@/api', () => ({
  authApi: {
    completeSession: async (tokens: unknown) => ({ user: await loadUser(), tokens }),
    getCurrentUser: loadUser,
    logout: signOut,
    recordLastMethod: vi.fn().mockResolvedValue(undefined),
  },
}));

vi.mock('@/lib/supabaseAuth', () => ({
  sessionReady: Promise.resolve(),
  consumeOAuthNext: (next: string | null, fallback: string) => next ?? fallback,
  supabaseAuth: {
    exchangeCodeForSession: vi.fn(),
    signOut,
  },
}));

function LoginStub() {
  const { search, state } = useLocation();
  return (
    <>
      <p>login page</p>
      <output>{JSON.stringify([search, state.error ?? null])}</output>
    </>
  );
}

function renderCallback(query = '?code=abc') {
  render(
    <MemoryRouter initialEntries={[`/auth/callback${query}`]}>
      <Routes>
        <Route path="/auth/callback" element={<AuthCallbackPage />} />
        <Route path="/login" element={<LoginStub />} />
        <Route path="/dashboard" element={<p>dashboard</p>} />
      </Routes>
    </MemoryRouter>
  );
}

describe('AuthCallbackPage', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    useAuthStore.setState(useAuthStore.getInitialState());
    vi.mocked(supabaseAuth.exchangeCodeForSession).mockResolvedValue({
      access_token: 'access',
      refresh_token: 'refresh',
      expires_in: 3600,
      token_type: 'bearer',
      expires_at: 0,
    });
  });

  it('stores the user before it opens a protected page', async () => {
    loadUser.mockResolvedValue(user);
    renderCallback();

    expect(await screen.findByText('dashboard')).toBeInTheDocument();
    expect(useAuthStore.getState()).toMatchObject({ user, isAuthenticated: true });
    expect(authApi.recordLastMethod).toHaveBeenCalledWith('google');
  });

  it.each([
    ['a 503', Object.assign(new Error('Service unavailable'), { response: { status: 503 } })],
    ['a dropped connection', new Error('Network Error')],
  ])('keeps the new session when loading the user fails with %s', async (_, error) => {
    loadUser.mockRejectedValue(error);
    renderCallback();

    expect(await screen.findByText('login page')).toBeInTheDocument();
    expect(signOut).not.toHaveBeenCalled();
  });

  it('hands the mapped message to the login page outside the URL', async () => {
    loadUser.mockRejectedValue(new Error('Network Error'));
    renderCallback();

    await screen.findByText('login page');
    expect(screen.getByRole('status')).toHaveTextContent(
      '["?error=auth","Network error. Check your connection and try again."]'
    );
  });

  it('drops the text of a provider error', async () => {
    renderCallback('?error=access_denied&error_description=Call+this+number');

    await screen.findByText('login page');
    expect(screen.getByRole('status')).toHaveTextContent('["?error=auth",null]');
    expect(supabaseAuth.exchangeCodeForSession).not.toHaveBeenCalled();
  });

  it('signs out when the server refuses the account', async () => {
    loadUser.mockRejectedValue(
      Object.assign(new Error('Inactive user'), { response: { status: 403 } })
    );
    renderCallback();

    expect(await screen.findByText('login page')).toBeInTheDocument();
    expect(signOut).toHaveBeenCalled();
    expect(useAuthStore.getState().isAuthenticated).toBe(false);
  });
});
