import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter } from 'react-router-dom';
import { LoginPage } from '@/pages/auth/LoginPage';
import { checkIdentifierStatusSafe, type IdentifierStatus } from '@/api';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE } from '@/lib/authErrors';
import { useAuthStore } from '@/stores';

vi.mock('@/lib/supabaseAuth', () => ({
  stashOAuthNext: vi.fn(),
  supabaseAuth: {
    requestOtp: vi.fn().mockResolvedValue(undefined),
    requestEmailOtp: vi.fn().mockResolvedValue(undefined),
    signInWithGoogle: vi.fn(),
  },
}));

vi.mock('@/api', () => ({
  authApi: {},
  checkIdentifierStatusSafe: vi.fn(),
}));

// The cooldown is not under test here: let Resend be clickable at once.
vi.mock('@/hooks', async importOriginal => ({
  ...(await importOriginal<typeof import('@/hooks')>()),
  useResendTimer: () => ({
    secondsLeft: 0,
    isCoolingDown: false,
    start: vi.fn(),
    reset: vi.fn(),
  }),
}));

const status = (over: Partial<IdentifierStatus>): IdentifierStatus => ({
  exists: true,
  verified: true,
  has_password: true,
  channel: 'email',
  next_step: 'password',
  ...over,
});
const UNKNOWN = status({ exists: false, verified: false, has_password: false, next_step: 'otp' });
const NO_PASSWORD = status({ has_password: false, next_step: 'otp' });

async function submitEmail(email = 'a@example.com', entry = '/login') {
  render(
    <MemoryRouter initialEntries={[entry]}>
      <LoginPage />
    </MemoryRouter>
  );
  await userEvent.click(screen.getByRole('tab', { name: 'Email' }));
  await userEvent.type(screen.getByLabelText('Email address'), email);
  await userEvent.click(screen.getByRole('button', { name: 'Continue' }));
}

describe('LoginPage', () => {
  beforeEach(() => {
    vi.mocked(checkIdentifierStatusSafe).mockReset();
    vi.mocked(supabaseAuth.requestEmailOtp).mockClear();
    vi.mocked(supabaseAuth.requestOtp).mockClear();
    useAuthStore.setState({ ...useAuthStore.getInitialState(), isLoading: false });
    window.localStorage.clear();
  });

  it('sends an account with a password to the password step without an OTP', async () => {
    vi.mocked(checkIdentifierStatusSafe).mockResolvedValue(status({}));
    await submitEmail();

    expect(await screen.findByLabelText('Password')).toBeInTheDocument();
    expect(supabaseAuth.requestEmailOtp).not.toHaveBeenCalled();
  });

  it('starts a sign-up OTP for an unknown identifier', async () => {
    vi.mocked(checkIdentifierStatusSafe).mockResolvedValue(UNKNOWN);
    await submitEmail();

    expect(await screen.findByLabelText('One-time code')).toHaveFocus();
    expect(supabaseAuth.requestEmailOtp).toHaveBeenCalledWith({
      email: 'a@example.com',
      shouldCreateUser: true,
    });
  });

  it('stops with the unavailable message when identifier-status cannot be reached', async () => {
    vi.mocked(checkIdentifierStatusSafe).mockResolvedValue({ unavailable: true });
    await submitEmail();

    expect(await screen.findByRole('alert')).toHaveTextContent(
      IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE
    );
    expect(supabaseAuth.requestEmailOtp).not.toHaveBeenCalled();
  });

  it('never shows the text of the error parameter', () => {
    render(
      <MemoryRouter initialEntries={['/login?error=Call+this+number+to+unlock']}>
        <LoginPage />
      </MemoryRouter>
    );
    expect(screen.getByRole('alert')).toHaveTextContent(
      /^Sign-in could not be completed\. Please try again\.$/
    );
  });

  describe('resend', () => {
    it('sends again to an existing account, never as a sign-up', async () => {
      vi.mocked(checkIdentifierStatusSafe).mockResolvedValue(NO_PASSWORD);
      await submitEmail();
      await userEvent.click(await screen.findByRole('button', { name: 'Resend code' }));

      await waitFor(() => expect(supabaseAuth.requestEmailOtp).toHaveBeenCalledTimes(2));
      expect(supabaseAuth.requestEmailOtp).toHaveBeenLastCalledWith({
        email: 'a@example.com',
        shouldCreateUser: false,
      });
    });

    it('sends again while the identifier is still unknown', async () => {
      vi.mocked(checkIdentifierStatusSafe).mockResolvedValue(UNKNOWN);
      await submitEmail();
      await userEvent.click(await screen.findByRole('button', { name: 'Resend code' }));

      await waitFor(() => expect(supabaseAuth.requestEmailOtp).toHaveBeenCalledTimes(2));
      expect(screen.getByLabelText('One-time code')).toBeInTheDocument();
    });

    // The code would sign in to the account that now exists, and the mandatory
    // set-password step would then replace that account's password.
    it('does not continue a sign-up when an account now exists', async () => {
      vi.mocked(checkIdentifierStatusSafe).mockResolvedValueOnce(UNKNOWN);
      await submitEmail();
      const resend = await screen.findByRole('button', { name: 'Resend code' });
      vi.mocked(checkIdentifierStatusSafe).mockResolvedValue(status({}));
      await userEvent.click(resend);

      expect(await screen.findByLabelText('Password')).toBeInTheDocument();
      expect(screen.queryByLabelText('One-time code')).not.toBeInTheDocument();
      expect(supabaseAuth.requestEmailOtp).toHaveBeenCalledTimes(1);
    });

    it('sends no sign-up code when the status check fails', async () => {
      vi.mocked(checkIdentifierStatusSafe).mockResolvedValueOnce(UNKNOWN);
      await submitEmail();
      const resend = await screen.findByRole('button', { name: 'Resend code' });
      vi.mocked(checkIdentifierStatusSafe).mockResolvedValue({ unavailable: true });
      await userEvent.click(resend);

      expect(await screen.findByText(IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE)).toBeInTheDocument();
      expect(supabaseAuth.requestEmailOtp).toHaveBeenCalledTimes(1);
    });
  });
});
