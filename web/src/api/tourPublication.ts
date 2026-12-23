import { apiClient } from './client';
import type { components } from '@/lib/api/schema.gen';
import type { CursorPaginatedResponse } from '@/types';
type Schemas = components['schemas'];
export type RecipientLink = Schemas['ShareLink'];
export const publication = {
  async link(tour: string, request_id: string) {
    return (await apiClient.post<RecipientLink>(`/tours/${tour}/share-links`, { request_id })).data;
  },
  async list(tour: string, cursor: string | null) {
    return (
      await apiClient.get<CursorPaginatedResponse<RecipientLink>>(`/tours/${tour}/share-links`, {
        params: { cursor, limit: 10 },
      })
    ).data;
  },
  async revoke(tour: string, id: string) {
    await apiClient.delete(`/tours/${tour}/share-links/${id}`);
  },
  async feature(property: number, tour_id: string | null) {
    await apiClient.put(`/properties/${property}/featured-tour`, { tour_id });
  },
  async lead(data: Schemas['LeadCreate'] & { tour_id: string }) {
    await apiClient.post('/leads', data);
  },
  async visit(data: Schemas['VisitCreate'] & { tour_id: string }) {
    await apiClient.post('/visits', data);
  },
  async booking(data: Schemas['BookingCreate'] & { tour_id: string }, key: string) {
    await apiClient.post('/bookings', data, { headers: { 'Idempotency-Key': key } });
  },
};
