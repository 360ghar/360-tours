import { it, vi, expect } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { makePlanModel, makeTour } from '@/test/fixtures';
import { toursApi } from '@/api/tours';
import { apiClient } from '@/api/client';
import { CloneUnit } from '@/components/features/CloneUnit';
vi.mock('@/api/tours', () => ({ toursApi: { getPlanModel: vi.fn(), createTour: vi.fn() } }));
vi.mock('@/api/client', () => ({ apiClient: { put: vi.fn() } }));
it('copies confirmed geometry only, then reconciles an ambiguous PUT without repeating either write', async () => {
  const model = makePlanModel({ verified: true, floor_plan_id: 'private' });
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(model)
    .mockResolvedValueOnce(null)
    .mockResolvedValueOnce(makePlanModel({ tour_id: 'new' }));
  vi.mocked(toursApi.createTour).mockResolvedValueOnce(makeTour({ id: 'new' }));
  vi.mocked(apiClient.put).mockRejectedValueOnce(Error('timeout'));
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <CloneUnit tour="source" />
      </MemoryRouter>
    </QueryClientProvider>
  );
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  await userEvent.type(screen.getByLabelText('New unit title'), 'Unit 102');
  await userEvent.click(screen.getByRole('button', { name: 'Create private unit' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('timeout');
  expect(toursApi.createTour).toHaveBeenCalledWith(
    { title: 'Unit 102', visibility: 'private', source_mode: 'floor_plan' },
    expect.any(String)
  );
  expect(apiClient.put).toHaveBeenCalledWith(
    '/tours/new/plan-model',
    { plan: model.plan, source: model.source, floor_index: 0, expected_updated_at: null },
    expect.any(Object)
  );
  await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
  await waitFor(() => expect(toursApi.getPlanModel).toHaveBeenCalledTimes(3));
  expect(toursApi.createTour).toHaveBeenCalledTimes(1);
  expect(apiClient.put).toHaveBeenCalledTimes(1);
});
