import { apiClient } from './client';
import type {
  TourUploadAbort,
  TourUploadComplete,
  TourUploadCreate,
  TourUploadRefresh,
  TourUploadResult,
  TourUploadTicket,
} from '@/types';

/** The API accepts metadata only. The signed PUT must use an unauthenticated transport. */
export const tourUploadsApi = {
  async createTicket(
    tourId: string,
    body: TourUploadCreate,
    signal?: AbortSignal
  ): Promise<TourUploadTicket> {
    return (await apiClient.post<TourUploadTicket>(`/tours/${tourId}/uploads`, body, { signal }))
      .data;
  },
  async refresh(
    tourId: string,
    body: TourUploadRefresh,
    signal?: AbortSignal
  ): Promise<TourUploadTicket> {
    return (
      await apiClient.post<TourUploadTicket>(`/tours/${tourId}/uploads/refresh`, body, { signal })
    ).data;
  },
  async complete(
    tourId: string,
    body: TourUploadComplete,
    signal?: AbortSignal
  ): Promise<TourUploadResult> {
    return (
      await apiClient.post<TourUploadResult>(`/tours/${tourId}/uploads/complete`, body, { signal })
    ).data;
  },
  async abort(tourId: string, body: TourUploadAbort, signal?: AbortSignal): Promise<void> {
    await apiClient.post(`/tours/${tourId}/uploads/abort`, body, { signal });
  },
};
