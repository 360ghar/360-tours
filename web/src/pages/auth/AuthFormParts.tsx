import { useEffect, useRef, useState, type ReactNode } from 'react';
import {
  Controller,
  useForm,
  type UseFormRegisterReturn,
  type UseFormReturn,
} from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { Eye, EyeOff, KeyRound, Lock, Mail } from 'lucide-react';
import type { IdentifierChannel } from '@/api';
import { Button, Input, PhoneInput } from '@/components/ui';
import { useWebOtp } from '@/hooks';
import type { ResendTimer } from '@/hooks/useResendTimer';
import { otpSchema, type OTPFormData } from '@/utils/validation';

/*
 * The parts that the sign-in, sign-up and password-reset pages share. When a code
 * may be sent again is not shared: each page has its own rule (see `onResend`).
 */

const CHANNELS = [
  { value: 'phone', label: 'Phone' },
  { value: 'email', label: 'Email' },
] as const;

export function ChannelToggle({
  label,
  channel,
  onChange,
}: {
  label: string;
  channel: IdentifierChannel;
  onChange: (channel: IdentifierChannel) => void;
}) {
  return (
    <div
      role="tablist"
      aria-label={label}
      className="flex rounded-lg border border-[var(--color-border)] p-1 text-sm"
    >
      {CHANNELS.map(option => (
        <button
          key={option.value}
          type="button"
          role="tab"
          aria-selected={channel === option.value}
          onClick={() => onChange(option.value)}
          className={
            channel === option.value
              ? 'flex min-h-10 flex-1 items-center justify-center rounded-md bg-[var(--color-primary-600)] py-1.5 font-medium text-white'
              : 'flex min-h-10 flex-1 items-center justify-center rounded-md py-1.5 text-[var(--color-text-muted)]'
          }
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}

export function IdentifierField({
  channel,
  form,
}: {
  channel: IdentifierChannel;
  form: UseFormReturn<{ identifier: string }>;
}) {
  const error = form.formState.errors.identifier?.message;
  if (channel === 'phone') {
    return (
      <Controller
        name="identifier"
        control={form.control}
        render={({ field }) => (
          <PhoneInput
            name="identifier"
            value={field.value}
            onChange={field.onChange}
            error={error}
            placeholder="Phone number"
            ariaLabel="Phone number"
            autoComplete="tel"
            required
          />
        )}
      />
    );
  }
  return (
    <div className="relative">
      <Mail className="absolute left-3 top-5 h-5 w-5 -translate-y-1/2 text-[var(--color-text-muted)]" />
      <Input
        {...form.register('identifier')}
        type="email"
        placeholder="Email address"
        aria-label="Email address"
        autoComplete="email"
        inputMode="email"
        required
        error={error}
        className="pl-10"
      />
    </div>
  );
}

export function PasswordField({
  label,
  field,
  autoComplete,
  error,
}: {
  label: string;
  field: UseFormRegisterReturn;
  autoComplete: 'current-password' | 'new-password';
  error?: string;
}) {
  const [show, setShow] = useState(false);
  return (
    <div className="relative">
      <Lock className="absolute left-3 top-5 h-5 w-5 -translate-y-1/2 text-[var(--color-text-muted)]" />
      <Input
        {...field}
        type={show ? 'text' : 'password'}
        placeholder={label}
        aria-label={label}
        autoComplete={autoComplete}
        required
        error={error}
        className="pl-10 pr-10"
      />
      <button
        type="button"
        onClick={() => setShow(!show)}
        aria-label={`${show ? 'Hide' : 'Show'} ${label.toLowerCase()}`}
        className="absolute right-0 top-0 flex h-10 w-10 items-center justify-center text-[var(--color-text-muted)] hover:text-[var(--color-text-secondary)]"
      >
        {show ? <EyeOff className="h-5 w-5" /> : <Eye className="h-5 w-5" />}
      </button>
    </div>
  );
}

/** Code entry. Mount it only while its step is open: it takes the focus and listens for the SMS. */
export function OtpStep({
  channel,
  identifier,
  noun = 'code',
  backIcon,
  timer,
  isVerifying,
  isResending,
  onVerify,
  onBack,
  onResend,
}: {
  channel: IdentifierChannel;
  identifier: string;
  noun?: 'code' | 'OTP';
  backIcon?: ReactNode;
  timer: ResendTimer;
  isVerifying: boolean;
  isResending: boolean;
  onVerify: (data: OTPFormData) => Promise<void>;
  onBack: () => void;
  onResend: () => void;
}) {
  const form = useForm<OTPFormData>({
    resolver: zodResolver(otpSchema),
    defaultValues: { token: '' },
  });
  const { ref: registerRef, ...tokenField } = form.register('token');

  const inputRef = useRef<HTMLInputElement>(null);
  useEffect(() => inputRef.current?.focus(), []);

  // SMS OTP autofill (Android Chrome).
  useWebOtp(code => form.setValue('token', code, { shouldValidate: true }), channel === 'phone');

  return (
    <form onSubmit={form.handleSubmit(onVerify)} className="space-y-6">
      <div className="rounded-lg bg-[var(--color-surface)] p-3 text-sm text-[var(--color-text-muted)]">
        Enter the {noun} sent to{' '}
        <span className="font-medium text-[var(--color-text-primary)]">{identifier}</span>
      </div>

      <div className="relative">
        <KeyRound className="absolute left-3 top-5 h-5 w-5 -translate-y-1/2 text-[var(--color-text-muted)]" />
        <Input
          {...tokenField}
          ref={el => {
            inputRef.current = el;
            registerRef(el);
          }}
          type="text"
          inputMode="numeric"
          autoComplete="one-time-code"
          maxLength={6}
          placeholder={noun === 'OTP' ? 'OTP' : '6-digit code'}
          aria-label="One-time code"
          error={form.formState.errors.token?.message}
          className="pl-10"
        />
      </div>

      <div className="flex gap-3">
        <Button
          type="button"
          variant="outline"
          className="w-full"
          onClick={onBack}
          disabled={isVerifying}
        >
          {backIcon}
          Back
        </Button>
        <Button type="submit" className="w-full" isLoading={isVerifying}>
          {noun === 'OTP' ? 'Verify OTP' : 'Verify'}
        </Button>
      </div>

      <Button
        type="button"
        variant="ghost"
        className="w-full"
        onClick={onResend}
        isLoading={isResending}
        disabled={timer.isCoolingDown}
      >
        {timer.isCoolingDown ? `Resend ${noun} in ${timer.secondsLeft}s` : `Resend ${noun}`}
      </Button>
    </form>
  );
}
