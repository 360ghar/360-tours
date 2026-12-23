import { z } from 'zod';
import { accountSignal } from '@/lib/accountStorage';
import type { components } from '@/lib/api/schema.gen';
import { apiClient, extractData } from './client';
import { fetchAllPages, MAX_PAGE_LIMIT } from './pagination';
import type { CursorPaginatedResponse, Property } from '@/types';

export const propertiesApi = {
  /** Every listing the caller owns (`GET /properties/me`, follows `next_cursor`). */
  async getMyProperties(): Promise<Property[]> {
    const owner = accountSignal();
    return fetchAllPages(async cursor => {
      owner.throwIfAborted();
      const response = await apiClient.get<CursorPaginatedResponse<Property>>('/properties/me', {
        params: { cursor: cursor ?? undefined, limit: MAX_PAGE_LIMIT },
        signal: owner,
      });
      owner.throwIfAborted();
      return extractData(response);
    });
  },
};

// Keep only building fields from the public filing. The full response also
// contains people, financial details and document links which this UI never uses.
const text = z.string().trim().min(1);
const project = z.object({
  id: z.number().int().positive(),
  slug: text.regex(/^[\p{L}\p{N}][\p{L}\p{N}_-]*$/u),
  project_name: text,
  rera_number: text,
  district: z.string(),
});
export type ProjectChoice = z.infer<typeof project>;
const provenance = z
  .object({ verification_status: z.enum(['verified', 'unverified']).optional() })
  .nullish();
const filing = project.extend({
  towers: z.number().int().nullish(),
  profile: z
    .object({
      floors: z.number().int().nullish(),
      towers: z.number().int().nullish(),
      latitude: z.number().nullish(),
      longitude: z.number().nullish(),
    })
    .nullish(),
  provenance,
});
const zone = z.object({
  slug: text,
  sector: text,
  land_use: z.string().nullish(),
  max_height_m: z.number().nullish(),
  provenance,
});
type Schema = components['schemas'];

export const buildingApi = {
  async projects(q: string, signal: AbortSignal) {
    const { data } = await apiClient.get<Schema['CursorPage_ProjectSummaryResponse_']>(
      '/data-hub/projects',
      {
        params: { q, limit: 12 },
        signal,
      }
    );
    return z.object({ items: z.array(project), has_more: z.boolean() }).parse(data);
  },
  async filing(choice: ProjectChoice, signal: AbortSignal) {
    const { data } = await apiClient.get<Schema['ProjectDetailResponse']>(
      `/data-hub/projects/${encodeURIComponent(choice.slug)}`,
      { signal }
    );
    const row = filing.parse(data);
    if (row.slug !== choice.slug || row.rera_number !== choice.rera_number || row.id !== choice.id)
      throw Error('The RERA record has changed. Choose the project again.');
    return row;
  },
  async zoning(sector: string, signal: AbortSignal) {
    const { data } = await apiClient.get<Schema['CursorPage_ZoningDataResponse_']>(
      '/data-hub/zoning',
      {
        params: { sector, limit: 12 },
        signal,
      }
    );
    return z.object({ items: z.array(zone), has_more: z.boolean() }).parse(data);
  },
};
