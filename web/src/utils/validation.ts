import { z } from 'zod';
import { API_LIMITS } from '@/lib/api/limits.gen';

export const emailSchema = z.string().email('Please enter a valid email address');

// Password validation
export const passwordSchema = z
  .string()
  .min(8, 'Password must be at least 8 characters')
  .regex(/[A-Z]/, 'Password must contain at least one uppercase letter')
  .regex(/[a-z]/, 'Password must contain at least one lowercase letter')
  .regex(/[0-9]/, 'Password must contain at least one number');

// Phone validation (required, E.164 format)
export const phoneSchema = z
  .string()
  .min(1, 'Phone number is required')
  .regex(/^\+[1-9]\d{6,14}$/, 'Phone must be in E.164 format (e.g., +919876543210)');

// Identifier step of the login state-machine: email OR phone (channel-aware).
export const emailIdentifierSchema = z.object({
  identifier: emailSchema,
});
export const phoneIdentifierSchema = z.object({
  identifier: phoneSchema,
});

// Set-password step (channel-agnostic — identifier captured in a prior step).
// Enforces the same strength rules as registration (passwordSchema) so the
// mandatory set-password step cannot accept a weak password.
export const passwordStepSchema = z.object({
  password: passwordSchema,
});

// Login password step: only require non-empty. Existing accounts may have
// passwords that predate the strength rules — validating strength here would
// lock those users out before the request is ever sent.
export const loginPasswordSchema = z.object({
  password: z.string().min(1, 'Password is required'),
});

// OTP verification schema
export const otpSchema = z.object({
  token: z
    .string()
    .min(4, 'OTP is required')
    .max(12, 'OTP is too long')
    .regex(/^\d+$/, 'OTP must be numeric'),
});

// Reset password schema
export const resetPasswordSchema = z
  .object({
    password: passwordSchema,
    confirm_password: z.string(),
  })
  .refine(data => data.password === data.confirm_password, {
    message: 'Passwords do not match',
    path: ['confirm_password'],
  });

// Tour creation/update schema. `status` is not a field: a new tour is a draft and
// publish/unpublish change the status. Length limits come from the OpenAPI schema.
export const tourSchema = z.object({
  title: z
    .string()
    .min(1, 'Title is required')
    .max(API_LIMITS.tour.titleMax, `Title must be at most ${API_LIMITS.tour.titleMax} characters`),
  description: z
    .string()
    .max(
      API_LIMITS.tour.descriptionMax,
      `Description must be at most ${API_LIMITS.tour.descriptionMax} characters`
    )
    .optional(),
  visibility: z.enum(['private', 'unlisted', 'public']).optional(),
  settings: z
    .object({
      auto_rotate: z.boolean().nullish(),
      auto_rotate_speed: z.number().min(0.1).max(10).nullish(),
      show_navbar: z.boolean().nullish(),
      enable_fullscreen: z.boolean().nullish(),
      enable_vr: z.boolean().nullish(),
    })
    .optional(),
});

// Type exports
export type OTPFormData = z.infer<typeof otpSchema>;
export type PasswordStepFormData = z.infer<typeof passwordStepSchema>;
export type ResetPasswordFormData = z.infer<typeof resetPasswordSchema>;
export type TourFormData = z.infer<typeof tourSchema>;
