import * as fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import {
  formatDuration,
  formatDateOnly,
  formatDateOnlyForApi,
  getLocalDateKey,
  localInputToServerTimestamp,
  parseServerTimestamp,
  serverTimestampToLocalInput,
} from '@/utils/format';

describe('datetime helpers', () => {
  it('parses naive backend timestamps as UTC', () => {
    expect(parseServerTimestamp('2026-03-12T10:15:30').toISOString()).toBe(
      '2026-03-12T10:15:30.000Z'
    );
  });

  it('parses aware backend timestamps with offsets', () => {
    expect(parseServerTimestamp('2026-03-12T10:15:30+00:00').toISOString()).toBe(
      '2026-03-12T10:15:30.000Z'
    );
  });

  it('converts server timestamps to local datetime-local inputs', () => {
    const date = new Date('2026-03-12T10:15:30Z');
    const expected = [
      date.getFullYear(),
      String(date.getMonth() + 1).padStart(2, '0'),
      String(date.getDate()).padStart(2, '0'),
    ].join('-') + `T${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;

    expect(serverTimestampToLocalInput('2026-03-12T10:15:30+00:00')).toBe(expected);
  });

  it('converts local datetime-local values to UTC ISO strings', () => {
    expect(localInputToServerTimestamp('2026-03-12T15:45')).toBe(
      new Date('2026-03-12T15:45').toISOString()
    );
  });

  it('returns null for invalid local datetime-local values', () => {
    expect(localInputToServerTimestamp('not-a-date')).toBeNull();
  });

  it('formats date-only values without timezone shifting', () => {
    expect(formatDateOnlyForApi(new Date(2026, 2, 12, 23, 59))).toBe('2026-03-12');
  });

  it('builds stable local date keys for grouping', () => {
    expect(getLocalDateKey('2026-03-12T10:15:30Z')).toMatch(/2026-03-\d{2}/);
  });
});

describe('formatDateOnly', () => {
  it('shows the calendar day of a date-only value in every time zone', () => {
    expect(formatDateOnly('2026-10-01', 'MMM d')).toBe('Oct 1');
    expect(formatDateOnly('2026-10-01', 'EEEE, MMMM d, yyyy')).toBe('Thursday, October 1, 2026');
  });

  it('returns a value that is not a date-only string unchanged', () => {
    expect(formatDateOnly('not a date')).toBe('not a date');
  });
});

describe('formatDuration', () => {
  it.each([
    [59.7, '1m'],
    [119.6, '2m'],
    [3599.6, '1h'],
    [90, '1m 30s'],
    [5400, '1h 30m'],
  ])('formats %s seconds as %s', (seconds, text) => {
    expect(formatDuration(seconds)).toBe(text);
  });

  it('never shows 60 of a unit and always shows the rounded time', () => {
    fc.assert(
      fc.property(fc.double({ min: 0, max: 86_400, noNaN: true }), seconds => {
        const text = formatDuration(seconds);
        const part = (unit: string) => Number(new RegExp(`(\\d+)${unit}`).exec(text)?.[1] ?? 0);
        const [h, m, s] = [part('h'), part('m'), part('s')];
        expect(m).toBeLessThan(60);
        expect(s).toBeLessThan(60);
        const total = Math.round(seconds);
        // Hours hide the seconds.
        expect(h * 3600 + m * 60 + s).toBe(h > 0 ? total - (total % 60) : total);
      })
    );
  });
});
