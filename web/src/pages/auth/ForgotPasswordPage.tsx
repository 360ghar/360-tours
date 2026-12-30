import { useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { authReturnPath } from '@/lib/authReturn';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { ArrowLeft, CheckCircle } from 'lucide-react';
import { Button, Input } from '@/components/ui';
import { authApi, checkIdentifierStatusSafe } from '@/api';
import { useResendTimer } from '@/hooks';
import { useAuthStore } from '@/stores';
import {
  emailIdentifierSchema,
  phoneIdentifierSchema,
  resetPasswordSchema,
  type OTPFormData,
  type ResetPasswordFormData,
} from '@/utils/validation';
import { ROUTES } from '@/constants';
import { mapSupabaseAuthError, IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE } from '@/lib/authErrors';
import { ChannelToggle, IdentifierField, OtpStep } from './AuthFormParts';

type ResetStep = 'request' | 'verify' | 'reset' | 'success';

export function ForgotPasswordPage() {
  const location = useLocation();
  const from = authReturnPath(location);
  const fetchCurrentUser = useAuthStore(s => s.fetchCurrentUser);
  const [step, setStep] = useState<ResetStep>('request');
  // Pre-fill identifier and channel from route state (e.g. passed from LoginPage).
  const routeState = location.state as { identifier?: string; channel?: 'phone' | 'email' } | null;
  const [channel, setChannel] = useState<'phone' | 'email'>(() => routeState?.channel ?? 'phone');
  const [identifier, setIdentifier] = useState(() => routeState?.identifier ?? '');
  const [isLoading, setIsLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  /** Neutral, non-error status line (enumeration-safe reset confirmation). */
  const [notice, setNotice] = useState<string | null>(null);

  const requestForm = useForm<{ identifier: string }>({
    resolver: zodResolver(channel === 'email' ? emailIdentifierSchema : phoneIdentifierSchema),
    defaultValues: { identifier: routeState?.identifier ?? '' },
  });

  const resetForm = useForm<ResetPasswordFormData>({
    resolver: zodResolver(resetPasswordSchema),
    defaultValues: { password: '', confirm_password: '' },
  });

  // 30s cooldown for the Resend control on the verify step.
  const resendTimer = useResendTimer();

  const resendOtp = async () => {
    if (resendTimer.isCoolingDown) return;
    setIsLoading(true);
    setError(null);
    try {
      // Same neutral rule as the first request: an unknown identifier gets no
      // dispatch, but the same cooldown and no error, so Resend cannot be used
      // to tell an unknown identifier from a known one.
      const status = await checkIdentifierStatusSafe(identifier);
      if ('unavailable' in status) {
        setError(IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE);
        return;
      }
      if (status.exists) {
        if (channel === 'email') {
          await authApi.requestPasswordResetEmailOTP(identifier);
        } else {
          await authApi.requestPasswordResetOTP(identifier);
        }
      }
      // Only start the cooldown after a confirmed success — never on error.
      resendTimer.start();
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to resend OTP');
    } finally {
      setIsLoading(false);
    }
  };

  const switchChannel = (next: 'phone' | 'email') => {
    if (next === channel) return;
    setChannel(next);
    requestForm.reset({ identifier: '' });
    setError(null);
    setNotice(null);
  };

  const onRequestOTP = async (data: { identifier: string }) => {
    setIsLoading(true);
    setError(null);
    try {
      const status = await checkIdentifierStatusSafe(data.identifier);
      if ('unavailable' in status) {
        // Identifier-status is required to decide reset vs no-account. A
        // network/5xx failure must not look like "no account" or trigger OTP.
        setError(IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE);
        return;
      }
      // Never reveal whether the identifier has an account: BOTH branches show
      // the same notice and land on the same verify step. Only an existing
      // identifier actually dispatches a code (no wasted SMS, no enumeration
      // via response timing on the dispatch endpoint); an unknown one simply
      // never receives one, exactly as Supabase's own reset endpoints behave.
      // Previously the unknown branch stopped dead on the request step with the
      // notice rendered as an ERROR — visibly different from the success path,
      // so it both leaked enumeration and stranded legitimate typos.
      if (status.exists) {
        if (channel === 'email') {
          await authApi.requestPasswordResetEmailOTP(data.identifier);
        } else {
          await authApi.requestPasswordResetOTP(data.identifier);
        }
      }
      // A throw from the dispatch above is a genuine transport/infrastructure
      // failure (Supabase returns success for unknown identifiers by design),
      // so it surfaces as an error on the request step instead of advancing.
      setIdentifier(data.identifier);
      resendTimer.start();
      setNotice('If an account exists for this identifier, a reset code has been sent.');
      setStep('verify');
    } catch (err) {
      setError(mapSupabaseAuthError(err, 'forgot_password'));
      // Stay on the request step so the error message renders here and the
      // user can retry / correct the identifier.
    } finally {
      setIsLoading(false);
    }
  };

  const onVerifyOTP = async (data: OTPFormData) => {
    setIsLoading(true);
    setError(null);
    try {
      if (channel === 'email') {
        await authApi.verifyPasswordResetEmailOTP(identifier, data.token);
      } else {
        await authApi.verifyPasswordResetOTP(identifier, data.token);
      }
      setStep('reset');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to verify OTP');
    } finally {
      setIsLoading(false);
    }
  };

  const onResetPassword = async (data: ResetPasswordFormData) => {
    setIsLoading(true);
    setError(null);
    try {
      await authApi.updatePassword(data.password);
      await fetchCurrentUser();
      setStep('success');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to update password');
    } finally {
      setIsLoading(false);
    }
  };

  if (step === 'success') {
    return (
      <div className="animate-fade-in text-center">
        <div className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-[var(--color-success-50)]">
          <CheckCircle className="h-8 w-8 text-[var(--color-success-600)]" />
        </div>
        <h1 className="mt-6 text-2xl font-bold text-[var(--color-text-primary)]">
          Password updated
        </h1>
        <p className="mt-2 text-sm text-[var(--color-text-muted)]">
          Your password has been updated for{' '}
          <span className="font-medium text-[var(--color-text-primary)]">{identifier}</span>
        </p>
        <Link to={ROUTES.LOGIN} state={{ from }}>
          <Button variant="outline" className="mt-8 w-full">
            <ArrowLeft className="h-4 w-4" />
            Back to sign in
          </Button>
        </Link>
      </div>
    );
  }

  return (
    <div className="animate-fade-in">
      <Link
        to={ROUTES.LOGIN}
        state={{ from }}
        className="inline-flex items-center gap-2 text-sm text-[var(--color-text-muted)] hover:text-[var(--color-text-primary)]"
      >
        <ArrowLeft className="h-4 w-4" />
        Back to sign in
      </Link>

      <h1 className="mt-6 text-2xl font-bold text-[var(--color-text-primary)]">Forgot password?</h1>
      <p className="mt-2 text-sm text-[var(--color-text-muted)]">
        Reset your password using an OTP sent to your {channel === 'phone' ? 'phone' : 'email'}.
      </p>

      {step === 'request' && (
        <form onSubmit={requestForm.handleSubmit(onRequestOTP)} className="mt-8 space-y-6">
          {error && (
            <div
              role="alert"
              className="rounded-lg bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-600)]"
            >
              {error}
            </div>
          )}

          <ChannelToggle
            label="Password reset channel"
            channel={channel}
            onChange={switchChannel}
          />

          <IdentifierField channel={channel} form={requestForm} />

          <Button type="submit" className="w-full" size="lg" isLoading={isLoading}>
            Send OTP
          </Button>
        </form>
      )}

      {step === 'verify' && (
        <div className="mt-8 space-y-6">
          {notice && (
            <div className="rounded-lg bg-[var(--color-surface-raised)] p-3 text-sm text-[var(--color-text-muted)]">
              {notice}
            </div>
          )}

          {error && (
            <div
              role="alert"
              className="rounded-lg bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-600)]"
            >
              {error}
            </div>
          )}

          <OtpStep
            channel={channel}
            identifier={identifier}
            noun="OTP"
            timer={resendTimer}
            isVerifying={isLoading}
            isResending={isLoading}
            onVerify={onVerifyOTP}
            onBack={() => {
              setStep('request');
              setError(null);
              setNotice(null);
              resendTimer.reset();
            }}
            onResend={resendOtp}
          />
        </div>
      )}

      {step === 'reset' && (
        <form onSubmit={resetForm.handleSubmit(onResetPassword)} className="mt-8 space-y-6">
          {error && (
            <div
              role="alert"
              className="rounded-lg bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-600)]"
            >
              {error}
            </div>
          )}

          <Input
            label="New Password"
            type="password"
            autoComplete="new-password"
            required
            {...resetForm.register('password')}
            error={resetForm.formState.errors.password?.message}
          />

          <Input
            label="Confirm New Password"
            type="password"
            autoComplete="new-password"
            required
            {...resetForm.register('confirm_password')}
            error={resetForm.formState.errors.confirm_password?.message}
          />

          <Button type="submit" className="w-full" size="lg" isLoading={isLoading}>
            Update password
          </Button>
        </form>
      )}
    </div>
  );
}
