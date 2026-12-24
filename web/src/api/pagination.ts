import type { CursorPaginatedResponse } from '@/types';

/** Largest `limit` any list route accepts (a larger value is a 422). */
export const MAX_PAGE_LIMIT = 100;

/** Keep a requested page size inside what the server accepts. Undefined keeps the server default. */
export function clampLimit(limit: number | undefined): number | undefined {
  return limit === undefined ? undefined : Math.min(Math.max(1, Math.trunc(limit)), MAX_PAGE_LIMIT);
}

/** Hard stop so a server that keeps returning `has_more` cannot loop forever. */
export const MAX_PAGES = 200;

/** Every-row reads must fail if the server cannot supply the rest of the list. */
export class ListTruncatedError<T> extends Error {
  constructor(
    readonly items: T[],
    readonly maxPages: number,
    message = `List has more rows than the ${maxPages} pages read`
  ) {
    super(message);
    this.name = 'ListTruncatedError';
  }
}

/**
 * Read every row of a list route: follow `next_cursor` while `has_more` is true.
 * The cursor is opaque and bound to the filters of the first request, so the
 * same filters must go with every page.
 */
export async function fetchAllPages<T>(
  fetchPage: (cursor: string | null) => Promise<CursorPaginatedResponse<T>>,
  maxPages = MAX_PAGES
): Promise<T[]> {
  const rows: T[] = [];
  let cursor: string | null = null;
  const seen = new Set<string>();
  const pageCap = Number.isFinite(maxPages)
    ? Math.min(Math.max(1, Math.trunc(maxPages)), MAX_PAGES)
    : MAX_PAGES;

  for (let page = 0; page < pageCap; page += 1) {
    const result = await fetchPage(cursor);
    rows.push(...result.items);
    if (result.has_more === false) return rows;
    const next = result.next_cursor;
    if (result.has_more !== true || typeof next !== 'string' || !next.trim() || seen.has(next)) {
      throw new ListTruncatedError(rows, pageCap, 'Incomplete list. Invalid or repeated cursor.');
    }
    seen.add(next);
    cursor = next;
  }
  throw new ListTruncatedError(rows, pageCap);
}
