import { describe, it, expect, vi, beforeEach } from 'vitest';
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { TourViewPage } from '@/pages/tours/TourViewPage';
import { toursApi } from '@/api';
import { DEFAULT_TOUR_SETTINGS, QUERY_KEYS } from '@/constants';
import { makeHotspot, makeScene, makeTourWithScenes } from '@/test/fixtures';
import type { Scene, TourWithScenes } from '@/types';

vi.mock('@/api', () => ({
  propertiesApi: { getMyProperties: vi.fn(async () => []) },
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
  ShareModal: ({ open, propertyId }: { open: boolean; propertyId: number | null }) =>
    open ? <div role="dialog">{propertyId ? 'Gallery enabled' : 'Direct link'}</div> : null,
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

  render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter initialEntries={[path]}>
        <Routes>
          <Route path="/tours/:id" element={<TourViewPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>
  );
  return queryClient;
}

describe('TourViewPage draft preview', () => {
  beforeEach(() => {
    vi.mocked(toursApi.getTour).mockReset().mockResolvedValue(draftTour);
    vi.mocked(toursApi.getScenes).mockReset().mockResolvedValue([scene]);
  });

  it.each([
    ['private', 'approved', false],
    ['public', 'flagged', false],
    ['unlisted', 'rejected', false],
    ['public', 'none', true],
    ['unlisted', 'approved', true],
  ] as const)(
    'checks %s and %s before offering owner sharing',
    async (visibility, moderation_status, allowed) => {
      vi.mocked(toursApi.getTour).mockResolvedValue({
        ...draftTour,
        status: 'published',
        visibility,
        moderation_status,
      });
      renderView();
      const button = await screen.findByRole('button', { name: 'Share' });
      if (allowed) expect(button).toBeEnabled();
      else expect(button).toBeDisabled();
    }
  );
  it('closes sharing on a moderation change and restricts gallery actions to public tours', async () => {
    const live: TourWithScenes = {
      ...draftTour,
      status: 'published',
      visibility: 'unlisted',
      moderation_status: 'approved',
      property_id: 7,
    };
    vi.mocked(toursApi.getTour).mockResolvedValue(live);
    const client = renderView();
    const share = await screen.findByRole('button', { name: 'Share' });
    fireEvent.click(share);
    expect(screen.getByRole('dialog')).toHaveTextContent('Direct link');
    act(() => {
      client.setQueryData([QUERY_KEYS.TOUR, live.id], { ...live, moderation_status: 'flagged' });
    });
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    act(() => {
      client.setQueryData([QUERY_KEYS.TOUR, live.id], { ...live, visibility: 'public' });
    });
    await waitFor(() => expect(screen.getByRole('button', { name: 'Share' })).toBeEnabled());
    expect(screen.queryByRole('dialog')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Share' }));
    expect(screen.getByRole('dialog')).toHaveTextContent('Gallery enabled');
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

  it('says how many rooms the list leaves out, so the count and the list agree', async () => {
    vi.mocked(toursApi.getScenes).mockResolvedValue([
      makeScene({ id: 'one', image_url: 'https://example.com/a.jpg', hotspots: [makeHotspot()] }),
      makeScene({ id: 'pending', image_url: '' }),
      makeScene({ id: 'failed', image_url: '' }),
    ]);
    renderView();
    expect(await screen.findByText('1 hotspot')).toBeInTheDocument();
    expect(screen.getByText(/^2 rooms have no picture yet/)).toBeInTheDocument();
  });

  it('plays a draft on the owner view and does not show Tour Not Found', async () => {
    renderView();

    expect(await screen.findByRole('heading', { name: 'Draft Preview Tour' })).toBeInTheDocument();
    expect(screen.getByText(/^draft$/)).toBeInTheDocument();
    expect(screen.getByTestId('panorama-viewer')).toBeInTheDocument();
    expect(screen.queryByRole('heading', { name: 'Tour Not Found' })).not.toBeInTheDocument();
  });
});
