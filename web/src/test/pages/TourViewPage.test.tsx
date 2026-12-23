import { describe, it, expect, vi, beforeEach } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { TourViewPage } from '@/pages/tours/TourViewPage';
import { toursApi } from '@/api';
import { DEFAULT_TOUR_SETTINGS } from '@/constants';
import { makeScene, makeTourWithScenes } from '@/test/fixtures';
import type { Scene, TourWithScenes } from '@/types';

vi.mock('@/api', () => ({
  aiApi: { getOpenTourJobs: vi.fn(async () => []) },
  toursApi: {
    getTour: vi.fn(),
    getScenes: vi.fn(),
  },
}));

vi.mock('@/components/features/PanoramaViewer', () => ({
  PanoramaViewer: ({ scene }: { scene: Scene }) => (
    <div data-testid="panorama-viewer">{scene.id}</div>
  ),
}));

vi.mock('@/components/features/ShareModal', () => ({
  ShareModal: () => null,
}));

vi.mock('@/components/features/HotspotContentModal', () => ({
  HotspotContentModal: () => null,
}));

const scene: Scene = makeScene({
  id: 'scene-1',
  title: 'Living Room',
  image_url: 'https://example.com/living.jpg',
});

const draftTour: TourWithScenes = makeTourWithScenes({
  title: 'Draft Preview Tour',
  settings: { ...DEFAULT_TOUR_SETTINGS },
  scenes: [scene],
});

function renderView(path = '/tours/tour-1') {
  const queryClient = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 } },
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter initialEntries={[path]}>
        <Routes>
          <Route path="/tours/:id" element={<TourViewPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>
  );
}

describe('TourViewPage draft preview', () => {
  beforeEach(() => {
    vi.mocked(toursApi.getTour).mockReset().mockResolvedValue(draftTour);
    vi.mocked(toursApi.getScenes).mockReset().mockResolvedValue([scene]);
  });

  it('opens the linked ready room and excludes missing images', async () => {
    vi.mocked(toursApi.getScenes).mockResolvedValue([
      makeScene({ id: 'missing', image_url: '', title: 'Pending kitchen' }),
      scene,
      makeScene({ id: 'chosen', image_url: 'https://example.com/b.jpg' }),
    ]);
    renderView('/tours/tour-1?scene=chosen');
    expect(await screen.findByTestId('panorama-viewer')).toHaveTextContent('chosen');
    expect(screen.queryByText('Pending kitchen')).toBeNull();
  });

  it('previews disconnected rooms and excludes unfinished rooms from the selector', async () => {
    vi.mocked(toursApi.getScenes).mockResolvedValue([
      scene,
      makeScene({
        id: 'k',
        title: 'Kitchen',
        image_url: 'https://example.com/k.jpg',
        hotspots: [],
      }),
      makeScene({ id: 'pending', title: 'Pending', image_url: '' }),
    ]);
    renderView();
    const select = await screen.findByRole('combobox', { name: 'Preview room' });
    expect(screen.queryByRole('option', { name: 'Pending' })).toBeNull();
    fireEvent.change(select, { target: { value: 'k' } });
    expect(screen.getByTestId('panorama-viewer')).toHaveTextContent('k');
  });

  it('plays a draft on the owner view and does not show Tour Not Found', async () => {
    renderView();

    expect(await screen.findByRole('heading', { name: 'Draft Preview Tour' })).toBeInTheDocument();
    expect(screen.getByText(/^draft$/)).toBeInTheDocument();
    expect(screen.getByTestId('panorama-viewer')).toBeInTheDocument();
    expect(screen.queryByRole('heading', { name: 'Tour Not Found' })).not.toBeInTheDocument();
  });
});
