import { describe, it, expect, vi } from 'vitest';
import { clampLimit, fetchAllPages, ListTruncatedError, MAX_PAGE_LIMIT } from '@/api/pagination';
import type { CursorPaginatedResponse } from '@/types';

function page<T>(items: T[], next: string | null): CursorPaginatedResponse<T> {
  return { items, next_cursor: next, has_more: next !== null, limit: 2, total: null };
}

describe('fetchAllPages', () => {
  it('follows next_cursor while has_more is true and returns every row in order', async () => {
    const fetchPage = vi
      .fn<(cursor: string | null) => Promise<CursorPaginatedResponse<number>>>()
      .mockResolvedValueOnce(page([1, 2], 'c1'))
      .mockResolvedValueOnce(page([3, 4], 'c2'))
      .mockResolvedValueOnce(page([5], null));

    await expect(fetchAllPages(fetchPage)).resolves.toEqual([1, 2, 3, 4, 5]);
    expect(fetchPage.mock.calls.map(([cursor]) => cursor)).toEqual([null, 'c1', 'c2']);
  });

  it('stops after one page when has_more is false', async () => {
    const fetchPage = vi.fn().mockResolvedValue(page(['a'], null));
    await expect(fetchAllPages(fetchPage)).resolves.toEqual(['a']);
    expect(fetchPage).toHaveBeenCalledTimes(1);
  });

  it('returns ordered prefixes and rejects every back edge without replaying a cursor', async () => {
    for (let n = 1; n <= 8; n++) {
      const prefix = Array.from({ length: n }, (_, i) => `opaque-${i}+/=`);
      const rows = Array.from({ length: n + 1 }, (_, i) => i);
      for (const tail of [null, ...prefix]) {
        const trace: (string | null)[] = [];
        const result = fetchAllPages(async cursor => {
          trace.push(cursor);
          const index = trace.length - 1;
          return page([index], prefix[index] ?? tail);
        });
        if (tail === null) await expect(result).resolves.toEqual(rows);
        else await expect(result).rejects.toMatchObject({ name: 'ListTruncatedError', items: rows });
        expect(trace).toEqual([null, ...prefix]);
      }
    }
  });

  it.each([null, '', '  ', 42])('rejects has_more with unusable cursor %j', async next_cursor => {
    const request = vi.fn().mockResolvedValue({ ...page([1], null), has_more: true, next_cursor });
    await expect(fetchAllPages(request)).rejects.toBeInstanceOf(ListTruncatedError);
    expect(request).toHaveBeenCalledTimes(1);
  });

  it('requires an explicit end and propagates a failed request without returning partial data', async () => {
    const malformed = vi.fn().mockResolvedValue({ ...page([1], null), has_more: undefined });
    await expect(fetchAllPages(malformed)).rejects.toBeInstanceOf(ListTruncatedError);
    const error = new Error('offline');
    const request = vi.fn().mockResolvedValueOnce(page([1], 'next')).mockRejectedValueOnce(error);
    await expect(fetchAllPages(request)).rejects.toBe(error);
    expect(request).toHaveBeenCalledTimes(2);
  });

  it('raises a truncation error when the page cap is reached', async () => {
    let count = 0;
    const fetchPage = vi.fn().mockImplementation(async () => {
      count += 1;
      return page([count], `cursor-${count}`);
    });

    await expect(fetchAllPages(fetchPage, 3)).rejects.toMatchObject({
      name: 'ListTruncatedError',
      items: [1, 2, 3],
      maxPages: 3,
    } satisfies Partial<ListTruncatedError<number>>);
  });
});

describe('clampLimit', () => {
  it('keeps a limit inside 1 to 100 and leaves an undefined limit to the server default', () => {
    expect(MAX_PAGE_LIMIT).toBe(100);
    expect(clampLimit(undefined)).toBeUndefined();
    expect(clampLimit(200)).toBe(100);
    expect(clampLimit(0)).toBe(1);
    expect(clampLimit(24.9)).toBe(24);
  });
});
