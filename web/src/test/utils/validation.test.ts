import { describe, it, expect } from 'vitest';
import {
  emailSchema,
  passwordSchema,
  phoneSchema,
  otpSchema,
  resetPasswordSchema,
  tourSchema,
} from '@/utils/validation';

// ---------------------------------------------------------------------------
// emailSchema
// ---------------------------------------------------------------------------
describe('emailSchema', () => {
  it('accepts a valid email', () => {
    expect(emailSchema.safeParse('user@example.com').success).toBe(true);
  });

  it('accepts emails with subdomains', () => {
    expect(emailSchema.safeParse('user@mail.example.co.uk').success).toBe(true);
  });

  it('accepts emails with plus addressing', () => {
    expect(emailSchema.safeParse('user+tag@example.com').success).toBe(true);
  });

  it('rejects an empty string', () => {
    const result = emailSchema.safeParse('');
    expect(result.success).toBe(false);
  });

  it('rejects a string without @', () => {
    const result = emailSchema.safeParse('userexample.com');
    expect(result.success).toBe(false);
  });

  it('rejects a string without domain', () => {
    const result = emailSchema.safeParse('user@');
    expect(result.success).toBe(false);
  });

  it('rejects a string with spaces', () => {
    const result = emailSchema.safeParse('user @example.com');
    expect(result.success).toBe(false);
  });

  it('provides correct error message', () => {
    const result = emailSchema.safeParse('invalid');
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('Please enter a valid email address');
    }
  });
});

// ---------------------------------------------------------------------------
// passwordSchema
// ---------------------------------------------------------------------------
describe('passwordSchema', () => {
  it('accepts a valid password', () => {
    expect(passwordSchema.safeParse('Password1').success).toBe(true);
  });

  it('accepts a long complex password', () => {
    expect(passwordSchema.safeParse('MyStr0ngP@ssw0rd!').success).toBe(true);
  });

  it('rejects a password shorter than 8 characters', () => {
    const result = passwordSchema.safeParse('Pass1');
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('Password must be at least 8 characters');
    }
  });

  it('accepts exactly 8 characters', () => {
    expect(passwordSchema.safeParse('Abcdefg1').success).toBe(true);
  });

  it('rejects a password without uppercase', () => {
    const result = passwordSchema.safeParse('password1');
    expect(result.success).toBe(false);
    if (!result.success) {
      const messages = result.error.issues.map(i => i.message);
      expect(messages).toContain('Password must contain at least one uppercase letter');
    }
  });

  it('rejects a password without lowercase', () => {
    const result = passwordSchema.safeParse('PASSWORD1');
    expect(result.success).toBe(false);
    if (!result.success) {
      const messages = result.error.issues.map(i => i.message);
      expect(messages).toContain('Password must contain at least one lowercase letter');
    }
  });

  it('rejects a password without a number', () => {
    const result = passwordSchema.safeParse('Passwordd');
    expect(result.success).toBe(false);
    if (!result.success) {
      const messages = result.error.issues.map(i => i.message);
      expect(messages).toContain('Password must contain at least one number');
    }
  });

  it('rejects an empty string', () => {
    const result = passwordSchema.safeParse('');
    expect(result.success).toBe(false);
  });
});

// ---------------------------------------------------------------------------
// phoneSchema
// ---------------------------------------------------------------------------
describe('phoneSchema', () => {
  it('accepts a valid E.164 phone number', () => {
    expect(phoneSchema.safeParse('+919876543210').success).toBe(true);
  });

  it('accepts a short valid E.164 number (7 digits after country code)', () => {
    expect(phoneSchema.safeParse('+1234567').success).toBe(true);
  });

  it('accepts a long valid E.164 number (15 digits total)', () => {
    expect(phoneSchema.safeParse('+123456789012345').success).toBe(true);
  });

  it('rejects an empty string', () => {
    const result = phoneSchema.safeParse('');
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('Phone number is required');
    }
  });

  it('rejects a number without leading +', () => {
    expect(phoneSchema.safeParse('919876543210').success).toBe(false);
  });

  it('rejects a number starting with +0', () => {
    expect(phoneSchema.safeParse('+0123456789').success).toBe(false);
  });

  it('rejects a number that is too short (less than 7 digits after +)', () => {
    expect(phoneSchema.safeParse('+12345').success).toBe(false);
  });

  it('rejects a number that is too long (more than 15 digits total)', () => {
    expect(phoneSchema.safeParse('+1234567890123456').success).toBe(false);
  });

  it('rejects phone with letters', () => {
    expect(phoneSchema.safeParse('+1234abcdef').success).toBe(false);
  });

  it('rejects phone with spaces', () => {
    expect(phoneSchema.safeParse('+91 9876 543210').success).toBe(false);
  });
});

// ---------------------------------------------------------------------------
// otpSchema
// ---------------------------------------------------------------------------
describe('otpSchema', () => {
  it('accepts a 6-digit OTP', () => {
    expect(otpSchema.safeParse({ token: '123456' }).success).toBe(true);
  });

  it('accepts a 4-digit OTP (minimum)', () => {
    expect(otpSchema.safeParse({ token: '1234' }).success).toBe(true);
  });

  it('accepts a 12-digit OTP (maximum)', () => {
    expect(otpSchema.safeParse({ token: '123456789012' }).success).toBe(true);
  });

  it('rejects OTP shorter than 4 digits', () => {
    const result = otpSchema.safeParse({ token: '123' });
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('OTP is required');
    }
  });

  it('rejects OTP longer than 12 digits', () => {
    const result = otpSchema.safeParse({ token: '1234567890123' });
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('OTP is too long');
    }
  });

  it('rejects non-numeric OTP', () => {
    const result = otpSchema.safeParse({ token: '12ab56' });
    expect(result.success).toBe(false);
    if (!result.success) {
      const messages = result.error.issues.map(i => i.message);
      expect(messages).toContain('OTP must be numeric');
    }
  });

  it('rejects empty token', () => {
    expect(otpSchema.safeParse({ token: '' }).success).toBe(false);
  });
});

// ---------------------------------------------------------------------------
// resetPasswordSchema
// ---------------------------------------------------------------------------
describe('resetPasswordSchema', () => {
  it('accepts matching valid passwords', () => {
    const result = resetPasswordSchema.safeParse({
      password: 'Password1',
      confirm_password: 'Password1',
    });
    expect(result.success).toBe(true);
  });

  it('rejects mismatched passwords', () => {
    const result = resetPasswordSchema.safeParse({
      password: 'Password1',
      confirm_password: 'Password2',
    });
    expect(result.success).toBe(false);
    if (!result.success) {
      const messages = result.error.issues.map(i => i.message);
      expect(messages).toContain('Passwords do not match');
    }
  });

  it('rejects a weak password even when matching', () => {
    const result = resetPasswordSchema.safeParse({
      password: 'weak',
      confirm_password: 'weak',
    });
    expect(result.success).toBe(false);
  });
});

// ---------------------------------------------------------------------------
// tourSchema
// ---------------------------------------------------------------------------
describe('tourSchema', () => {
  it('accepts a valid tour with only title', () => {
    expect(tourSchema.safeParse({ title: 'My Tour' }).success).toBe(true);
  });

  it('accepts a full tour object', () => {
    const result = tourSchema.safeParse({
      title: 'My Tour',
      description: 'A nice tour',
      visibility: 'public',
      settings: {
        auto_rotate: true,
        auto_rotate_speed: 2.5,
        show_navbar: true,
        enable_fullscreen: true,
        enable_vr: false,
      },
    });
    expect(result.success).toBe(true);
  });

  it('rejects an empty title', () => {
    const result = tourSchema.safeParse({ title: '' });
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('Title is required');
    }
  });

  it('rejects a title longer than 255 characters', () => {
    const result = tourSchema.safeParse({ title: 'x'.repeat(256) });
    expect(result.success).toBe(false);
    if (!result.success) {
      expect(result.error.issues[0].message).toBe('Title must be at most 255 characters');
    }
  });

  it('accepts a title of exactly 255 characters', () => {
    expect(tourSchema.safeParse({ title: 'x'.repeat(255) }).success).toBe(true);
  });

  it('rejects a description longer than 5000 characters', () => {
    const result = tourSchema.safeParse({ title: 'Tour', description: 'x'.repeat(5001) });
    expect(result.success).toBe(false);
  });

  it('accepts a description of exactly 5000 characters', () => {
    expect(tourSchema.safeParse({ title: 'Tour', description: 'x'.repeat(5000) }).success).toBe(
      true
    );
  });

  it('drops a status key: a new tour is a draft and publish changes the status', () => {
    const result = tourSchema.safeParse({ title: 'Tour', status: 'published' });
    expect(result.success).toBe(true);
    if (result.success) {
      expect(result.data).not.toHaveProperty('status');
    }
  });

  it('rejects an invalid visibility', () => {
    const result = tourSchema.safeParse({ title: 'Tour', visibility: 'secret' });
    expect(result.success).toBe(false);
  });

  it('rejects auto_rotate_speed below 0.1', () => {
    const result = tourSchema.safeParse({
      title: 'Tour',
      settings: { auto_rotate_speed: 0.05 },
    });
    expect(result.success).toBe(false);
  });

  it('rejects auto_rotate_speed above 10', () => {
    const result = tourSchema.safeParse({
      title: 'Tour',
      settings: { auto_rotate_speed: 11 },
    });
    expect(result.success).toBe(false);
  });

  it('accepts auto_rotate_speed at boundaries (0.1 and 10)', () => {
    expect(tourSchema.safeParse({ title: 'T', settings: { auto_rotate_speed: 0.1 } }).success).toBe(
      true
    );
    expect(tourSchema.safeParse({ title: 'T', settings: { auto_rotate_speed: 10 } }).success).toBe(
      true
    );
  });
});
