import { aiApi, type AIJobStatusResponse } from '@/api';
import { readAccountItem, writeAccountItem, removeAccountItem } from './accountStorage';
import type { TourAssembleRequest } from '@/types';

export interface PendingAssembly {
  tourId: string;
  jobId?: string;
  key?: string;
  options?: TourAssembleRequest;
  cancel?: boolean;
}
export function readAssembly(owner: number): PendingAssembly | null {
  try {
    const item = JSON.parse(readAccountItem('aiPendingJob', owner) ?? 'null');
    if (
      typeof item?.tourId === 'string' &&
      item.tourId &&
      ((typeof item.jobId === 'string' && item.jobId) ||
        (typeof item.key === 'string' && item.options))
    )
      return item;
  } catch {
    /* Invalid data cannot start work. */
  }
  return null;
}
export function saveAssembly(owner: number, item: PendingAssembly) {
  const current = readAssembly(owner);
  if (
    current &&
    (current.tourId !== item.tourId ||
      current.key !== item.key ||
      (current.jobId && current.jobId !== item.jobId) ||
      (current.cancel && !item.cancel))
  ) {
    throw Error('A different assembly is pending. Reopen the wizard to check it.');
  }
  const value = JSON.stringify(item);
  writeAccountItem('aiPendingJob', owner, value);
  if (readAccountItem('aiPendingJob', owner) !== value)
    throw Error('Enable session storage before starting a paid job.');
}

export function clearAssembly(owner: number, item: PendingAssembly) {
  const current = readAssembly(owner);
  if (
    current &&
    current.tourId === item.tourId &&
    (item.key ? current.key === item.key : current.jobId === item.jobId)
  )
    removeAccountItem('aiPendingJob', owner);
}

function finished({ job }: AIJobStatusResponse) {
  return job.status === 'cancelled' || job.status === 'failed' || job.status === 'completed';
}

/** A cancel conflict may mean the worker finished before the request. Keep the
 * intent through transport failures and pending/processing responses. */
export async function cancelAssembly(owner: number, item: PendingAssembly, signal: AbortSignal) {
  if (!item.jobId || signal.aborted) return false;
  let final: boolean;
  try {
    final = finished(await aiApi.cancelJob(item.jobId));
  } catch {
    if (signal.aborted) return false;
    try {
      final = finished(await aiApi.getJobStatus(item.jobId));
    } catch {
      return false;
    }
  }
  if (final && !signal.aborted) clearAssembly(owner, item);
  return final;
}
