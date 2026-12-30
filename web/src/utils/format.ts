import { format, formatDistanceToNow, parse, parseISO } from 'date-fns';

const OFFSET_OR_Z_SUFFIX = /([zZ]|[+-]\d{2}:\d{2})$/;

function normalizeServerTimestamp(value: string): string {
  const trimmed = value.trim();
  if (trimmed.includes('T') && !OFFSET_OR_Z_SUFFIX.test(trimmed)) {
    return `${trimmed}Z`;
  }
  return trimmed;
}

export function parseServerTimestamp(value: string | Date): Date {
  if (value instanceof Date) {
    return value;
  }
  return parseISO(normalizeServerTimestamp(value));
}

/**
 * Show a date-only field (`YYYY-MM-DD`, for example `daily_views[].date`) as the
 * calendar day it names. `new Date('2026-10-01')` is UTC midnight, so formatting
 * it in a zone west of UTC shows the day before. A value that is not a date-only
 * string is returned unchanged.
 */
export function formatDateOnly(value: string, formatStr: string = 'MMM d, yyyy'): string {
  const parsed = parse(value, 'yyyy-MM-dd', new Date());
  return Number.isNaN(parsed.getTime()) ? value : format(parsed, formatStr);
}

/**
 * Format a date string to a human-readable format
 */
export function formatDate(date: string | Date, formatStr: string = 'MMM d, yyyy'): string {
  const dateObj = parseServerTimestamp(date);
  return format(dateObj, formatStr);
}

/**
 * Format a date to relative time (e.g., "2 hours ago")
 */
export function formatRelativeTime(date: string | Date): string {
  const dateObj = parseServerTimestamp(date);
  return formatDistanceToNow(dateObj, { addSuffix: true });
}

/**
 * Format bytes to human-readable size
 */
export function formatBytes(bytes: number, decimals: number = 2): string {
  const k = 1024;
  const sizes = ['Bytes', 'KB', 'MB', 'GB', 'TB'];
  const rounded = (value: number) => Number(value.toFixed(decimals));

  let value = bytes;
  let i = 0;
  // Compare the rounded number: just below 1 MB must read "1 MB", not "1024 KB".
  while (i < sizes.length - 1 && rounded(value) >= k) {
    value /= k;
    i++;
  }

  return `${rounded(value)} ${sizes[i]}`;
}

/**
 * Format a number as a compact string (e.g., 1.2K, 3.4M)
 */
export function formatCompactNumber(num: number): string {
  return new Intl.NumberFormat('en-US', {
    notation: 'compact',
    compactDisplay: 'short',
  }).format(num);
}

/**
 * Format duration in seconds to human-readable format
 */
export function formatDuration(seconds: number): string {
  // Round before the split, or 119.6 becomes "1m 60s".
  const total = Math.round(seconds);
  if (total < 60) {
    return `${total}s`;
  }

  const minutes = Math.floor(total / 60);
  const remainingSeconds = total % 60;

  if (minutes < 60) {
    return remainingSeconds > 0 ? `${minutes}m ${remainingSeconds}s` : `${minutes}m`;
  }

  const hours = Math.floor(minutes / 60);
  const remainingMinutes = minutes % 60;

  return remainingMinutes > 0 ? `${hours}h ${remainingMinutes}m` : `${hours}h`;
}

/**
 * Format a media position as M:SS. A media element has no finite duration
 * before its metadata loads (NaN) or for a live stream (Infinity).
 */
export function formatClock(seconds: number): string {
  if (!Number.isFinite(seconds)) return '0:00';
  const total = Math.floor(seconds);
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}

/**
 * Generate initials from a name
 */
export function getInitials(name: string): string {
  if (!name) return '';

  const parts = name.trim().split(/\s+/);
  if (parts.length === 1) {
    return parts[0].charAt(0).toUpperCase();
  }

  return (parts[0].charAt(0) + parts[parts.length - 1].charAt(0)).toUpperCase();
}
