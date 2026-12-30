import * as fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import {
  formatBytes,
  formatClock,
  formatDuration,
  formatDateOnly,
  parseServerTimestamp,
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

  it('never shows 60 of a unit and always shows the rounded time', async () => {
    await fc.assert(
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

describe('formatClock', () => {
  it.each([
    [0, '0:00'],
    [59.9, '0:59'],
    [61, '1:01'],
    [3600, '60:00'],
    [NaN, '0:00'],
    [Infinity, '0:00'],
  ])('formats %s seconds as %s', (seconds, text) => {
    expect(formatClock(seconds)).toBe(text);
  });

  it('shows the whole seconds played, never 60 of them', async () => {
    await fc.assert(
      fc.property(fc.double({ min: 0, max: 86_400, noNaN: true }), seconds => {
        const text = formatClock(seconds);
        expect(text).toMatch(/^\d+:[0-5]\d$/);
        const [minutes, rest] = text.split(':').map(Number);
        expect(minutes * 60 + rest).toBe(Math.floor(seconds));
      })
    );
  });
});

describe('formatBytes', () => {
  it('names the size in the largest unit that fits', () => {
    expect(formatBytes(0)).toBe('0 Bytes');
    expect(formatBytes(1536)).toBe('1.5 KB');
    expect(formatBytes(1024 * 1024 - 1)).toBe('1 MB');
    expect(formatBytes(2 * 1024 ** 5)).toBe('2048 TB');
  });

  it('never shows 1024 of a unit that has a larger one, and stays close to the size', async () => {
    const units = ['Bytes', 'KB', 'MB', 'GB', 'TB'];
    // At most one smaller unit below 1 KB, 1 MB, 1 GB or 1 TB: there the rounding can reach 1024.
    const justBelowUnit = fc
      .tuple(fc.integer({ min: 1, max: 4 }), fc.integer({ min: 0, max: 1024 }))
      .map(([power, part]) => 1024 ** power - Math.floor((part / 1024) * 1024 ** (power - 1)));
    await fc.assert(
      fc.property(
        fc.oneof(justBelowUnit, fc.integer({ min: 0, max: 2 ** 49 })),
        fc.integer({ min: 0, max: 2 }),
        (bytes, decimals) => {
          const [value, unit] = formatBytes(bytes, decimals).split(' ');
          const power = units.indexOf(unit);
          expect(power).toBeGreaterThanOrEqual(0);
          if (power < 4) expect(Number(value)).toBeLessThan(1024);
          expect(Math.abs(Number(value) - bytes / 1024 ** power)).toBeLessThanOrEqual(
            0.5 / 10 ** decimals + 1e-9
          );
        }
      )
    );
  });
});
