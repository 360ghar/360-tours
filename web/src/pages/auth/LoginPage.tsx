import { useState } from 'react';
import { useNavigate, useLocation, useSearchParams } from 'react-router-dom';
import { authReturnPath } from '@/lib/authReturn';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { ArrowLeft } from 'lucide-react';
import { Button } from '@/components/ui';
import { GoogleSignInButton } from '@/components/features';
import { useAuthStore } from '@/stores';
import { checkIdentifierStatusSafe, type IdentifierChannel } from '@/api';
import { stashOAuthNext, supabaseAuth } from '@/lib/supabaseAuth';
import { useResendTimer } from '@/hooks';
import { getLastAuthMethod } from '@/lib/lastAuthMethod';
import {
  emailIdentifierSchema,
  phoneIdentifierSchema,
  passwordStepSchema,
  loginPasswordSchema,
  type PasswordStepFormData,
  type OTPFormData,
} from '@/utils/validation';
import { ROUTES } from '@/constants';
import {
  mapSupabaseAuthError,
  UNVERIFIED_ACCOUNT_MESSAGE,
  IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE,
} from '@/lib/authErrors';
import { ChannelToggle, IdentifierField, OtpStep, PasswordField } from './AuthFormParts';

type Step = 'identifier' | 'password' | 'otp' | 'set-password';
type IdentifierFormData = { identifier: string };

export function LoginPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const [searchParams] = useSearchParams();
  const { loginWithPassword, verifyLoginOtp, setPasswordAndComplete, isLoading, error, setError } =
    useAuthStore();

  const [step, setStep] = useState<Step>('identifier');
  // Router state (e.g. RegisterPage's "Sign in instead") wins over the
  // last-used sign-in method when choosing the first channel.
  const routeState = location.state as {
    identifier?: string;
    channel?: IdentifierChannel;
    error?: string;
  } | null;
  const [channel, setChannel] = useState<IdentifierChannel>(() => {
    if (routeState?.channel) return routeState.channel;
    const method = getLastAuthMethod()?.method;
    return method === 'email_password' || method === 'email_otp' ? 'email' : 'phone';
  });
  const [identifier, setIdentifier] = useState('');
  const [googleLoading, setGoogleLoading] = useState(false);
  const [stepLoading, setStepLoading] = useState(false);
  // Surface Google-callback errors. Never show the text of ?error=: anyone can
  // write a link that carries it.
  const [localError, setLocalError] = useState<string | null>(() =>
    searchParams.get('error')
      ? (routeState?.error ?? 'Sign-in could not be completed. Please try again.')
      : null
  );
  const [isSignupOtp, setIsSignupOtp] = useState(false);
  // Whether the OTP-authenticated account must set a password (no password yet).
  const [requiresPasswordSetup, setRequiresPasswordSetup] = useState(false);

  const lastMethod = getLastAuthMethod();
  const from = authReturnPath(location);

  const identifierForm = useForm<IdentifierFormData>({
    resolver: zodResolver(channel === 'email' ? emailIdentifierSchema : phoneIdentifierSchema),
    defaultValues: { identifier: routeState?.identifier ?? '' },
  });

  const passwordForm = useForm<PasswordStepFormData>({
    resolver: zodResolver(loginPasswordSchema),
    defaultValues: { password: '' },
  });

  // Mandatory set-password step after OTP for passwordless accounts.
  const setPasswordForm = useForm<PasswordStepFormData>({
    resolver: zodResolver(passwordStepSchema),
    defaultValues: { password: '' },
  });

  // 30s cooldown for the Resend control on the OTP step.
  const resendTimer = useResendTimer();

  const displayError = localError ?? error;

  const resetErrors = () => {
    setLocalError(null);
    setError(null);
  };

  const switchChannel = (next: IdentifierChannel) => {
    if (next === channel) return;
    setChannel(next);
    identifierForm.reset({ identifier: '' });
    resetErrors();
  };

  // Step 1: resolve the identifier's status, then branch to password or OTP.
  const onSubmitIdentifier = async (data: IdentifierFormData) => {
    resetErrors();
    setStepLoading(true);
    try {
      const status = await checkIdentifierStatusSafe(data.identifier);
      if ('unavailable' in status) {
        // Never fall through to OTP/signup when identifier-status is down —
        // that risks silent account creation for existing users.
        setLocalError(IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE);
        return;
      }
      setIdentifier(data.identifier);

      // Safety net: if the backend says OTP but the user is verified with a
      // password, always route to the password step instead.
      if (status.next_step === 'password' || (status.verified && status.has_password)) {
        setStep('password');
        return;
      }

      // OTP-first: unverified existing user, or unknown (treat as signup).
      if (status.exists && !status.verified) {
        setError(UNVERIFIED_ACCOUNT_MESSAGE);
      }
      setIsSignupOtp(!status.exists);
      // An unknown identifier has no password; an existing account is gated on
      // has_password. Either way, force a set-password step after OTP succeeds.
      setRequiresPasswordSetup(!status.exists || !status.has_password);
      if (channel === 'email') {
        await supabaseAuth.requestEmailOtp({
          email: data.identifier,
          shouldCreateUser: !status.exists,
        });
      } else {
        await supabaseAuth.requestOtp({ phone: data.identifier, shouldCreateUser: !status.exists });
      }
      resendTimer.start();
      setStep('otp');
    } catch (err) {
      setLocalError(
        err instanceof Error ? mapSupabaseAuthError(err) : 'Could not continue. Please try again.'
      );
    } finally {
      setStepLoading(false);
    }
  };

  // Step 2a: verified user — password login.
  const onSubmitPassword = async (data: PasswordStepFormData) => {
    resetErrors();
    try {
      await loginWithPassword(channel, identifier, data.password);
      navigate(from, { replace: true });
    } catch (e) {
      setLocalError(e instanceof Error ? e.message : 'Something went wrong');
    }
  };

  // Step 2b: OTP verification → establishes a session.
  const onSubmitOtp = async (data: OTPFormData) => {
    resetErrors();
    try {
      await verifyLoginOtp(channel, identifier, data.token, requiresPasswordSetup);
      // Passwordless account (has_password===false or unknown identifier):
      // force a mandatory set-password step before completing login.
      if (requiresPasswordSetup) {
        setStep('set-password');
        return;
      }
      navigate(from, { replace: true });
    } catch (e) {
      setLocalError(e instanceof Error ? e.message : 'Something went wrong');
    }
  };

  // Step 3: mandatory (non-skippable) set-password after OTP for accounts
  // without a password. Runs against the session just established by the OTP.
  const onSubmitSetPassword = async (data: PasswordStepFormData) => {
    resetErrors();
    try {
      await setPasswordAndComplete(channel, identifier, data.password);
      navigate(from, { replace: true });
    } catch (e) {
      setLocalError(e instanceof Error ? e.message : 'Something went wrong');
    }
  };

  const resendOtp = async () => {
    if (resendTimer.isCoolingDown) return;
    if (isSignupOtp) {
      // The identifier can gain an account after the first send. A sign-up code
      // would then sign in to it and set-password would replace its password,
      // so repeat step 1: it checks the status again and picks the right step.
      await onSubmitIdentifier({ identifier });
      return;
    }
    resetErrors();
    setStepLoading(true);
    try {
      if (channel === 'email') {
        await supabaseAuth.requestEmailOtp({ email: identifier, shouldCreateUser: false });
      } else {
        await supabaseAuth.requestOtp({ phone: identifier, shouldCreateUser: false });
      }
      resendTimer.start();
    } catch (err) {
      setLocalError(err instanceof Error ? err.message : 'Failed to resend the code.');
    } finally {
      setStepLoading(false);
    }
  };

  const onGoogle = async () => {
    resetErrors();
    setGoogleLoading(true);
    try {
      // Stash return path client-side; redirectTo stays clean (no ?next=)
      // so Supabase allowlist matching does not fall back to Site URL.
      stashOAuthNext(from !== ROUTES.DASHBOARD ? from : null, ROUTES.DASHBOARD);
      await supabaseAuth.signInWithGoogle();
      // Browser redirects to Google; nothing else runs here on success.
    } catch (err) {
      setGoogleLoading(false);
      setLocalError(err instanceof Error ? err.message : 'Could not start Google sign-in.');
    }
  };

  const backToIdentifier = () => {
    void supabaseAuth.endPasswordPending();
    setStep('identifier');
    setRequiresPasswordSetup(false);
    passwordForm.reset();
    setPasswordForm.reset();
    resendTimer.reset();
    resetErrors();
  };

  return (
    <div className="animate-fade-in">
      <h1 className="text-2xl font-bold text-[var(--color-text-primary)]">Welcome back</h1>
      <p className="mt-2 text-sm text-[var(--color-text-muted)]">
        Sign in to your account to continue
      </p>

      {lastMethod && step === 'identifier' && (
        <p className="mt-3 text-xs text-[var(--color-text-muted)]">
          Last used:{' '}
          <span className="font-medium text-[var(--color-text-secondary)]">
            {lastMethod.method.replace(/_/g, ' ')}
          </span>
          {lastMethod.identifierHint ? ` · ${lastMethod.identifierHint}` : ''}
        </p>
      )}

      <div className="mt-6 space-y-6">
        {displayError && (
          <div
            role="alert"
            className="rounded-lg bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-600)]"
          >
            {displayError}
          </div>
        )}

        {/* Step 1: Identifier */}
        {step === 'identifier' && (
          <>
            <GoogleSignInButton
              onClick={onGoogle}
              isLoading={googleLoading}
              disabled={isLoading || stepLoading}
            />

            <div className="flex items-center gap-3">
              <div className="h-px flex-1 bg-[var(--color-border)]" />
              <span className="text-xs text-[var(--color-text-muted)]">or</span>
              <div className="h-px flex-1 bg-[var(--color-border)]" />
            </div>

            <ChannelToggle
              label="Sign-in channel"
              channel={channel}
              onChange={switchChannel}
            />

            <form onSubmit={identifierForm.handleSubmit(onSubmitIdentifier)} className="space-y-6">
              <IdentifierField channel={channel} form={identifierForm} />

              <Button
                type="submit"
                className="w-full"
                size="lg"
                isLoading={stepLoading || isLoading}
                disabled={googleLoading}
              >
                Continue
              </Button>
            </form>
          </>
        )}

        {/* Step 2a: Password */}
        {step === 'password' && (
          <form onSubmit={passwordForm.handleSubmit(onSubmitPassword)} className="space-y-6">
            <div className="rounded-lg bg-[var(--color-surface)] p-3 text-sm text-[var(--color-text-muted)]">
              Signing in as{' '}
              <span className="font-medium text-[var(--color-text-primary)]">{identifier}</span>
            </div>

            <PasswordField
              label="Password"
              field={passwordForm.register('password')}
              autoComplete="current-password"
              error={passwordForm.formState.errors.password?.message}
            />

            <div className="flex justify-end">
              <button
                type="button"
                onClick={() => navigate(ROUTES.FORGOT_PASSWORD, { state: { identifier, channel, from } })}
                className="text-sm font-medium text-[var(--color-primary-600)] hover:text-[var(--color-primary-700)]"
              >
                Forgot password?
              </button>
            </div>

            <div className="flex gap-3">
              <Button type="button" variant="outline" className="w-full" onClick={backToIdentifier}>
                <ArrowLeft className="h-4 w-4" />
                Back
              </Button>
              <Button type="submit" className="w-full" isLoading={isLoading}>
                Sign in
              </Button>
            </div>
          </form>
        )}

        {/* Step 2b: OTP */}
        {step === 'otp' && (
          <OtpStep
            channel={channel}
            identifier={identifier}
            backIcon={<ArrowLeft className="h-4 w-4" />}
            timer={resendTimer}
            isVerifying={isLoading}
            isResending={stepLoading}
            onVerify={onSubmitOtp}
            onBack={backToIdentifier}
            onResend={resendOtp}
          />
        )}

        {/* Step 3: Mandatory set-password (non-skippable) for passwordless accounts */}
        {step === 'set-password' && (
          <form onSubmit={setPasswordForm.handleSubmit(onSubmitSetPassword)} className="space-y-6">
            <div className="rounded-lg bg-[var(--color-surface)] p-3 text-sm text-[var(--color-text-muted)]">
              Set a password to finish securing your account. You&apos;ll use it to sign in next
              time.
            </div>

            <PasswordField
              label="New password"
              field={setPasswordForm.register('password')}
              autoComplete="new-password"
              error={setPasswordForm.formState.errors.password?.message}
            />

            <div className="flex gap-3">
              <Button
                type="button"
                variant="outline"
                className="w-full"
                onClick={backToIdentifier}
                disabled={isLoading}
              >
                <ArrowLeft className="h-4 w-4" />
                Back
              </Button>
              <Button type="submit" className="w-full" isLoading={isLoading}>
                Set password and continue
              </Button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}
