import { apiClient, extractData } from './client';
import { fetchAllPages, MAX_PAGE_LIMIT } from './pagination';
import type { CursorPaginatedResponse, Property } from '@/types';

export const propertiesApi = {
  /** Every listing the caller owns (`GET /properties/me`, follows `next_cursor`). */
  async getMyProperties(): Promise<Property[]> {
    return fetchAllPages(async cursor => {
      const response = await apiClient.get<CursorPaginatedResponse<Property>>('/properties/me', {
        params: { cursor: cursor ?? undefined, limit: MAX_PAGE_LIMIT },
      });
      return extractData(response);
    });
  },
};
