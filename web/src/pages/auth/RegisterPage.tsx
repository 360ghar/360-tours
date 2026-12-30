import { useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { User } from 'lucide-react';
import { Button, Input, Checkbox } from '@/components/ui';
import { GoogleSignInButton } from '@/components/features';
import { checkIdentifierStatusSafe, type IdentifierChannel } from '@/api';
import { stashOAuthNext, supabaseAuth } from '@/lib/supabaseAuth';
import { useResendTimer } from '@/hooks';
import { maskIdentifier } from '@/lib/lastAuthMethod';
import { useAuthStore } from '@/stores';
import { IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE } from '@/lib/authErrors';
import {
  emailIdentifierSchema,
  phoneIdentifierSchema,
  passwordSchema,
  type OTPFormData,
} from '@/utils/validation';
import { ROUTES } from '@/constants';
import { authReturnPath } from '@/lib/authReturn';
import { ChannelToggle, IdentifierField, OtpStep, PasswordField } from './AuthFormParts';

type Step = 'identifier' | 'otp' | 'set-password';

interface IdentifierFormData {
  identifier: string;
}

interface SetPasswordFormData {
  password: string;
  confirm_password: string;
}

export function RegisterPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const from = authReturnPath(location);
  const fetchCurrentUser = useAuthStore(s => s.fetchCurrentUser);
  const [step, setStep] = useState<Step>('identifier');
  const [channel, setChannel] = useState<IdentifierChannel>('phone');
  const [identifier, setIdentifier] = useState('');
  const [fullName, setFullName] = useState('');
  const [googleLoading, setGoogleLoading] = useState(false);
  const [stepLoading, setStepLoading] = useState(false);
  const [localError, setLocalError] = useState<string | null>(null);
  const [existingAccount, setExistingAccount] = useState<string | null>(null);
  const [acceptTerms, setAcceptTerms] = useState(false);
  const [termsError, setTermsError] = useState<string | null>(null);

  const identifierForm = useForm<IdentifierFormData>({
    resolver: zodResolver(channel === 'email' ? emailIdentifierSchema : phoneIdentifierSchema),
    defaultValues: { identifier: '' },
  });

  const setPasswordForm = useForm<SetPasswordFormData>({
    defaultValues: { password: '', confirm_password: '' },
  });

  // 30s cooldown for the Resend control on the OTP step.
  const resendTimer = useResendTimer();

  const resetErrors = () => {
    setLocalError(null);
    setTermsError(null);
    setExistingAccount(null);
  };

  const switchChannel = (next: IdentifierChannel) => {
    if (next === channel) return;
    setChannel(next);
    identifierForm.reset({ identifier: '' });
    resetErrors();
  };

  // Step 1: Collect identifier + name, then send OTP.
  const onSubmitIdentifier = async (formData: IdentifierFormData) => {
    resetErrors();

    if (!fullName.trim()) {
      setLocalError('Full name is required.');
      return;
    }

    if (!acceptTerms) {
      setTermsError('You must accept the Terms of Service and Privacy Policy');
      return;
    }

    setStepLoading(true);
    try {
      // Security gate: never send an OTP with shouldCreateUser: true for an
      // identifier that already has an account — verifying it and running
      // updatePassword would overwrite that account's password. When the
      // identifier-status service is unreachable we must not fall through to
      // the OTP either (that would risk silent account creation/overwrite).
      const status = await checkIdentifierStatusSafe(formData.identifier);
      if ('unavailable' in status) {
        setLocalError(IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE);
        return;
      }
      if (status.exists) {
        setExistingAccount(formData.identifier);
        return;
      }

      const profileData = { full_name: fullName.trim() };
      if (channel === 'email') {
        await supabaseAuth.requestEmailOtp({
          email: formData.identifier,
          shouldCreateUser: true,
          data: profileData,
        });
      } else {
        await supabaseAuth.requestOtp({
          phone: formData.identifier,
          shouldCreateUser: true,
          data: profileData,
        });
      }
      setIdentifier(formData.identifier);
      resendTimer.start();
      setStep('otp');
    } catch (err) {
      setLocalError(err instanceof Error ? err.message : 'Could not send OTP. Please try again.');
    } finally {
      setStepLoading(false);
    }
  };

  // Step 2: Verify OTP → establishes a session for the new account.
  const onSubmitOtp = async (data: OTPFormData) => {
    resetErrors();
    setStepLoading(true);
    try {
      if (channel === 'email') {
        await supabaseAuth.verifyEmailOtp({ email: identifier, token: data.token, newPassword: true });
      } else {
        await supabaseAuth.verifyOtp({ phone: identifier, token: data.token, newPassword: true });
      }
      // OTP verified — session established. Move to set-password step.
      setStep('set-password');
    } catch (err) {
      setLocalError(
        err instanceof Error ? err.message : 'Invalid or expired OTP. Please try again.'
      );
    } finally {
      setStepLoading(false);
    }
  };

  // Step 3: Set password on the OTP-authenticated session.
  const onSubmitSetPassword = async (data: SetPasswordFormData) => {
    resetErrors();

    if (data.password !== data.confirm_password) {
      setLocalError('Passwords do not match.');
      return;
    }

    const pwResult = passwordSchema.safeParse(data.password);
    if (!pwResult.success) {
      setLocalError(pwResult.error.issues[0]?.message ?? 'Password does not meet requirements.');
      return;
    }

    setStepLoading(true);
    try {
      await supabaseAuth.updatePassword(data.password);
      await fetchCurrentUser();
      navigate(from, { replace: true });
    } catch (err) {
      setLocalError(
        err instanceof Error ? err.message : 'Failed to set password. Please try again.'
      );
    } finally {
      setStepLoading(false);
    }
  };

  const resendOtp = async () => {
    if (resendTimer.isCoolingDown) return;
    resetErrors();
    setStepLoading(true);
    try {
      // Security gate parity with the initial send: never re-send an OTP with
      // shouldCreateUser: true if the identifier gained an account since the
      // first check (TOCTOU race — verifying that OTP would sign into the
      // existing account and the set-password step would overwrite its
      // password). Same fail-closed behavior when the status service is down.
      const status = await checkIdentifierStatusSafe(identifier);
      if ('unavailable' in status) {
        setLocalError(IDENTIFIER_STATUS_UNAVAILABLE_MESSAGE);
        return;
      }
      if (status.exists) {
        // The OTP already sent must not stay usable: verifying it would sign
        // into the existing account. Leave the OTP step and show the warning.
        backToIdentifier();
        setExistingAccount(identifier);
        return;
      }
      if (channel === 'email') {
        await supabaseAuth.requestEmailOtp({ email: identifier, shouldCreateUser: true });
      } else {
        await supabaseAuth.requestOtp({ phone: identifier, shouldCreateUser: true });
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
      stashOAuthNext(from, ROUTES.DASHBOARD);
      await supabaseAuth.signInWithGoogle();
      // Browser redirects to Google; nothing else runs here on success.
    } catch (err) {
      setGoogleLoading(false);
      setLocalError(err instanceof Error ? err.message : 'Could not start Google sign-in.');
    }
  };

  const backToIdentifier = () => {
    setStep('identifier');
    setPasswordForm.reset();
    resendTimer.reset();
    resetErrors();
  };

  return (
    <div className="animate-fade-in">
      <h1 className="text-2xl font-bold text-[var(--color-text-primary)]">Create your account</h1>
      <p className="mt-2 text-sm text-[var(--color-text-muted)]">
        Start creating stunning virtual tours today
      </p>

      <div className="mt-6 space-y-6">
        {localError && (
          <div
            role="alert"
            className="rounded-lg bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-600)]"
          >
            {localError}
          </div>
        )}

        {existingAccount && (
          <div
            role="alert"
            className="rounded-lg bg-[var(--color-error-50)] p-3 text-sm text-[var(--color-error-600)]"
          >
            <p>An account already exists with this identifier — sign in instead.</p>
            <Link
              to={ROUTES.LOGIN}
              state={{ identifier: existingAccount, channel, from }}
              className="mt-2 inline-block font-semibold text-[var(--color-primary-600)] underline underline-offset-2 hover:text-[var(--color-primary-700)]"
            >
              Sign in instead
            </Link>
          </div>
        )}

        {/* Step 1: Identifier + Name + Terms */}
        {step === 'identifier' && (
          <>
            <GoogleSignInButton
              onClick={onGoogle}
              isLoading={googleLoading}
              disabled={stepLoading}
            />

            <div className="flex items-center gap-3">
              <div className="h-px flex-1 bg-[var(--color-border)]" />
              <span className="text-xs text-[var(--color-text-muted)]">or</span>
              <div className="h-px flex-1 bg-[var(--color-border)]" />
            </div>

            <ChannelToggle
              label="Registration channel"
              channel={channel}
              onChange={switchChannel}
            />

            <form onSubmit={identifierForm.handleSubmit(onSubmitIdentifier)} className="space-y-5">
              {/* Full Name */}
              <div className="relative">
                <User className="absolute left-3 top-5 h-5 w-5 -translate-y-1/2 text-[var(--color-text-muted)]" />
                <Input
                  type="text"
                  placeholder="Full name"
                  aria-label="Full name"
                  autoComplete="name"
                  required
                  value={fullName}
                  onChange={e => setFullName(e.target.value)}
                  className="pl-10"
                />
              </div>

              {/* Phone or Email */}
              <IdentifierField channel={channel} form={identifierForm} />

              {/* Terms */}
              <div>
                <div className="flex items-start gap-2">
                  <Checkbox
                    id="acceptTerms"
                    className="mt-0.5"
                    checked={acceptTerms}
                    aria-invalid={!!termsError}
                    aria-describedby={termsError ? 'acceptTerms-error' : undefined}
                    onCheckedChange={checked => {
                      setAcceptTerms(checked === true);
                      if (checked) setTermsError(null);
                    }}
                  />
                  <label htmlFor="acceptTerms" className="text-sm text-[var(--color-text-muted)]">
                    I agree to the{' '}
                    <a
                      href="https://360ghar.com/policies/terms-of-service"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-[var(--color-primary-600)] hover:underline"
                    >
                      Terms of Service
                    </a>{' '}
                    and{' '}
                    <a
                      href="https://360ghar.com/policies/privacy-policy"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-[var(--color-primary-600)] hover:underline"
                    >
                      Privacy Policy
                    </a>
                  </label>
                </div>
                {termsError && (
                  <p
                    id="acceptTerms-error"
                    role="alert"
                    className="mt-1 text-sm text-[var(--color-error-600)]"
                  >
                    {termsError}
                  </p>
                )}
              </div>

              <Button
                type="submit"
                className="w-full"
                size="lg"
                isLoading={stepLoading}
                disabled={googleLoading}
              >
                Send verification code
              </Button>
            </form>
          </>
        )}

        {/* Step 2: OTP verification */}
        {step === 'otp' && (
          <OtpStep
            channel={channel}
            identifier={identifier}
            timer={resendTimer}
            isVerifying={stepLoading}
            isResending={stepLoading}
            onVerify={onSubmitOtp}
            onBack={backToIdentifier}
            onResend={resendOtp}
          />
        )}

        {/* Step 3: Set password */}
        {step === 'set-password' && (
          <form onSubmit={setPasswordForm.handleSubmit(onSubmitSetPassword)} className="space-y-6">
            <div className="rounded-lg bg-[var(--color-surface)] p-3 text-sm text-[var(--color-text-muted)]">
              Set a password to finish securing{' '}
              <span className="font-medium text-[var(--color-text-primary)]">
                {maskIdentifier(identifier) ?? 'your account'}
              </span>
              .
            </div>

            <PasswordField
              label="Password"
              field={setPasswordForm.register('password')}
              autoComplete="new-password"
            />

            <PasswordField
              label="Confirm password"
              field={setPasswordForm.register('confirm_password')}
              autoComplete="new-password"
            />

            <Button type="submit" className="w-full" size="lg" isLoading={stepLoading}>
              Create account
            </Button>
          </form>
        )}
      </div>
    </div>
  );
}
