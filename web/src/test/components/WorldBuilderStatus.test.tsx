import { afterEach, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '../test-utils';
import { makeUser } from '../fixtures';
import { WorldBuilder } from '@/components/features/WorldBuilder';
import { apiClient } from '@/api/client';
import { purgeAccountStorage, readAccountItem, writeAccountItem } from '@/lib/accountStorage';
import { useAuthStore } from '@/stores';

const getJobStatus = vi.hoisted(() => vi.fn());
vi.mock('@/api', () => ({ aiApi: { getJobStatus } }));
vi.mock('@/hooks', () => ({
  useAIJobWebSocket: () => ({ state: 'disconnected', isConnected: false }),
}));

afterEach(() => {
  cleanup();
  purgeAccountStorage();
  useAuthStore.setState({ user: null });
  vi.restoreAllMocks();
  getJobStatus.mockReset();
});

it.each(['completed', 'failed', 'cancelled'])(
  'retries the saved build status without resubmitting until the job is %s',
  async status => {
    useAuthStore.setState({ user: makeUser({ id: 1 }) });
    const receipt = JSON.stringify({
      id: 'build-request',
      hash: 'fingerprint',
      job: { job_id: 'paid-job', world_id: 'world' },
    });
    writeAccountItem('aiPendingJob', 1, receipt, 'build:t');
    const submit = vi.spyOn(apiClient, 'post').mockRejectedValue(Error('Unexpected build'));
    getJobStatus
      .mockRejectedValueOnce(Error('Network down'))
      .mockRejectedValueOnce(Error('No connection'))
      .mockResolvedValueOnce({ job: { id: 'paid-job', status, job_type: 'generate_tour' } });
    const onDone = vi.fn();
    render(<WorldBuilder mode="video" tour="t" onDone={onDone} />);

    for (let attempt = 1; attempt <= 2; attempt++) {
      const retry = await screen.findByRole('button', { name: 'Retry status' });
      expect(getJobStatus).toHaveBeenCalledTimes(attempt);
      expect(readAccountItem('aiPendingJob', 1, 'build:t')).toBe(receipt);
      expect(screen.queryByRole('button', { name: 'Start build' })).toBeNull();
      expect(onDone).not.toHaveBeenCalled();
      fireEvent.click(retry);
    }
    await waitFor(() => expect(readAccountItem('aiPendingJob', 1, 'build:t')).toBeNull());
    expect(getJobStatus.mock.calls).toEqual([['paid-job'], ['paid-job'], ['paid-job']]);
    expect(submit).not.toHaveBeenCalled();
    expect(onDone).toHaveBeenCalledTimes(status === 'completed' ? 1 : 0);
    if (status !== 'completed') expect(screen.getByText(/build did not finish/)).toBeVisible();
  }
);
