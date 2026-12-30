import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { act, cleanup, fireEvent, render, waitFor, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter, Routes, Route } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { EmbedTourPage } from '@/pages/EmbedTourPage';
import { toursApi } from '@/api';
import { DEFAULT_TOUR_SETTINGS } from '@/constants';
import { makeHotspot, makePublicScene, makePublicTour, makeFloorPlan } from '@/test/fixtures';
import type { PublicScene, PublicTour } from '@/types';

vi.mock('@/components/features/PanoramaViewer', () => ({
  PanoramaViewer: ({
    hotspots,
    onHotspotClick,
    onSceneChange,
  }: {
    hotspots: Array<{
      id: string;
      type: string;
      title: string | null;
      target_scene_id: string | null;
    }>;
    onHotspotClick?: (hotspot: unknown) => void;
    onSceneChange?: (sceneId: string) => void;
  }) => (
    <div data-testid="panorama-viewer">
      {hotspots.map(hotspot => (
        <button
          key={hotspot.id}
          type="button"
          data-testid={`hotspot-${hotspot.id}`}
          onClick={() => {
            if (hotspot.type === 'navigation' && hotspot.target_scene_id) {
              onSceneChange?.(hotspot.target_scene_id);
            }
            onHotspotClick?.(hotspot);
          }}
        >
          {hotspot.title || hotspot.type}
        </button>
      ))}
    </div>
  ),
}));

vi.mock('@/components/features/FloorPlanOverlay', () => ({
  FloorPlanOverlay: ({ floorPlans }: { floorPlans: Array<{ id: string; name: string }> }) => (
    <div data-testid="floor-plan-overlay">{floorPlans.map(fp => fp.name).join(',')}</div>
  ),
}));

vi.mock('@/api', () => ({
  toursApi: {
    getPublicTour: vi.fn(),
    trackEvent: vi.fn().mockResolvedValue(undefined),
  },
}));

const mockScene: PublicScene = makePublicScene({
  id: 'scene-1',
  title: 'Living Room',
  image_url: 'https://example.com/pano.jpg',
  hotspots: [
    makeHotspot({
      id: 'hs-info',
      type: 'info',
      title: 'About this room',
      content: { text: 'Sunny corner room with a fireplace' },
    }),
    makeHotspot({
      id: 'hs-nav',
      type: 'navigation',
      title: 'Go to Kitchen',
      target_scene_id: 'scene-2',
    }),
  ],
});

const kitchenScene: PublicScene = makePublicScene({
  id: 'scene-2',
  title: 'Kitchen',
  image_url: 'https://example.com/pano.jpg',
  order_index: 1,
  hotspots: [
    makeHotspot({
      id: 'hs-kitchen',
      scene_id: 'scene-2',
      type: 'info',
      title: 'Kitchen tip',
      content: { text: 'New quartz countertops' },
    }),
  ],
});

const mockTour: PublicTour = makePublicTour({
  title: 'Embed Test Tour',
  settings: { ...DEFAULT_TOUR_SETTINGS },
  scenes: [mockScene, kitchenScene],
});

function renderPage(url = '/embed/tour-1') {
  const queryClient = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 } },
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter initialEntries={[url]}>
        <Routes>
          <Route path="/embed/:id" element={<EmbedTourPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>
  );
}

describe('EmbedTourPage postMessage', () => {
  let messageListener: ReturnType<typeof vi.fn>;

  beforeEach(() => {
    vi.mocked(toursApi.getPublicTour).mockReset();
    vi.mocked(toursApi.trackEvent).mockReset().mockResolvedValue(undefined);

    vi.mocked(toursApi.getPublicTour).mockResolvedValue(mockTour);

    // jsdom default: window.parent === window (top-level, not in iframe)
    expect(window.parent).toBe(window);

    messageListener = vi.fn();
    window.addEventListener('message', messageListener);
  });

  afterEach(async () => {
    // jsdom delivers a message in a later task: it must not reach the next test.
    cleanup();
    await new Promise(resolve => setTimeout(resolve));
    window.removeEventListener('message', messageListener);
  });

  it('delivers ready to window when the embed page is the top window', async () => {
    renderPage();

    await waitFor(() => {
      const readyCall = messageListener.mock.calls.find(call => {
        const event = call[0] as MessageEvent;
        return event?.data?.type === 'ready';
      });
      expect(readyCall).toBeDefined();
    });

    const readyEvent = messageListener.mock.calls.find(call => {
      const event = call[0] as MessageEvent;
      return event?.data?.type === 'ready';
    })?.[0] as MessageEvent;

    expect(readyEvent.data).toMatchObject({
      type: 'ready',
      tourId: 'tour-1',
      tour_id: 'tour-1',
      data: {
        title: 'Embed Test Tour',
        sceneCount: 2,
        scene_count: 2,
        currentSceneId: 'scene-1',
        current_scene_id: 'scene-1',
      },
    });
  });

  it('reports a playable world-only embed as ready without inventing a room', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue({
      ...mockTour,
      scenes: [],
      worlds: [
        {
          id: 'tower',
          tour_id: 'tour-1',
          kind: 'massing',
          format: 'glb',
          url: 'https://example.com/tower.glb',
          status: 'ready',
          provenance: 'map_data',
          created_at: '2026-01-01T00:00:00Z',
          updated_at: '2026-01-01T00:00:00Z',
        },
      ],
    });
    renderPage();
    await waitFor(() =>
      expect(
        messageListener.mock.calls.some(
          ([e]) =>
            e.data?.type === 'ready' && e.data.data.sceneCount === 0 && !e.data.data.currentSceneId
        )
      ).toBe(true)
    );
    expect(messageListener.mock.calls.some(([e]) => e.data?.type === 'tour_error')).toBe(false);
  });

  it('posts tour_error when the tour exists but has zero scenes', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue({ ...mockTour, scenes: [] });

    renderPage();

    await screen.findByText('Tour not available');

    await waitFor(() => {
      const errorCall = messageListener.mock.calls.find(call => {
        const event = call[0] as MessageEvent;
        return event?.data?.type === 'tour_error';
      });
      expect(errorCall).toBeDefined();
    });

    // No `ready` is posted when there is nothing to render.
    const readyCall = messageListener.mock.calls.find(call => {
      const event = call[0] as MessageEvent;
      return event?.data?.type === 'ready';
    });
    expect(readyCall).toBeUndefined();
  });

  it('posts error on fetch failure and recovers via the Retry button', async () => {
    vi.mocked(toursApi.getPublicTour)
      .mockRejectedValueOnce(new Error('network fail'))
      .mockResolvedValueOnce(mockTour);

    renderPage();

    await screen.findByText('Failed to load tour');

    await waitFor(() => {
      const errorCall = messageListener.mock.calls.find(call => {
        const event = call[0] as MessageEvent;
        return event?.data?.type === 'error';
      });
      expect(errorCall).toBeDefined();
    });

    await userEvent.click(screen.getByRole('button', { name: 'Retry' }));

    await waitFor(() => {
      const readyCall = messageListener.mock.calls.find(call => {
        const event = call[0] as MessageEvent;
        return event?.data?.type === 'ready';
      });
      expect(readyCall).toBeDefined();
    });
    expect(screen.queryByText('Failed to load tour')).not.toBeInTheDocument();
  });

  it('opens the linked room and lets the visitor leave it', async () => {
    renderPage('/embed/tour-1?scene=scene-2');
    expect(await screen.findByTestId('hotspot-hs-kitchen')).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Open Living Room' }));
    expect(screen.getByTestId('hotspot-hs-nav')).toBeInTheDocument();
    expect(screen.queryByTestId('hotspot-hs-kitchen')).not.toBeInTheDocument();
  });

  it('opens info content and switches scenes from hotspot clicks', async () => {
    renderPage();

    await userEvent.click(await screen.findByTestId('hotspot-hs-info'));
    expect(await screen.findByRole('heading', { name: 'About this room' })).toBeInTheDocument();
    expect(screen.getByText('Sunny corner room with a fireplace')).toBeInTheDocument();

    await userEvent.click(screen.getByRole('button', { name: 'Close' }));
    await userEvent.click(screen.getByTestId('hotspot-hs-nav'));
    expect(await screen.findByTestId('hotspot-hs-kitchen')).toBeInTheDocument();
  });

  it('tells the parent about a link hotspot, then opens the link instead of the modal', async () => {
    const link = makeHotspot({
      id: 'hs-link',
      type: 'link',
      title: 'Brochure',
      content: { url: 'https://example.com/brochure', target: '_self' },
    });
    vi.mocked(toursApi.getPublicTour).mockResolvedValue({
      ...mockTour,
      scenes: [{ ...mockScene, hotspots: [link] }],
    });
    const order: string[] = [];
    const post = vi.spyOn(window, 'postMessage').mockImplementation((message: unknown) => {
      order.push((message as { type: string }).type);
    });
    const open = vi.spyOn(window, 'open').mockImplementation(() => {
      order.push('open');
      return null;
    });
    renderPage();
    await userEvent.click(await screen.findByTestId('hotspot-hs-link'));

    // `_self` replaces this page, so the message has to leave first.
    expect(order.slice(-2)).toEqual(['hotspotClick', 'open']);
    expect(post).toHaveBeenLastCalledWith(
      {
        type: 'hotspotClick',
        tourId: 'tour-1',
        data: { hotspotId: 'hs-link', hotspotType: 'link', hotspotTitle: 'Brochure' },
      },
      '*'
    );
    expect(open).toHaveBeenCalledWith('https://example.com/brochure', '_self', undefined);
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    post.mockRestore();
    open.mockRestore();
  });

  it('does not report a navigation hotspot as a hotspot click', async () => {
    renderPage();
    await userEvent.click(await screen.findByTestId('hotspot-hs-nav'));
    await screen.findByTestId('hotspot-hs-kitchen');
    await waitFor(() =>
      expect(messageListener.mock.calls.some(([e]) => e.data?.type === 'sceneChange')).toBe(true)
    );
    expect(messageListener.mock.calls.some(([e]) => e.data?.type === 'hotspotClick')).toBe(false);
  });

  it('tells the parent when fullscreen changes', async () => {
    renderPage();
    await screen.findByTestId('panorama-viewer');
    fireEvent(document, new Event('fullscreenchange'));
    await waitFor(() =>
      expect(messageListener.mock.calls.map(([e]) => e.data)).toContainEqual({
        type: 'fullscreenChange',
        tourId: 'tour-1',
        tour_id: 'tour-1',
        data: { isFullscreen: false, is_fullscreen: false },
      })
    );
  });

  it('hides the controls one second after the pointer leaves the embed', async () => {
    renderPage('/embed/tour-1?autohide=true');
    const button = await screen.findByRole('button', { name: 'Enter fullscreen' });
    vi.useFakeTimers();
    try {
      fireEvent.mouseMove(window);
      expect(button).toHaveClass('opacity-100');
      // The browser sends it to the document and <html>, never to the window.
      document.documentElement.dispatchEvent(new MouseEvent('mouseleave'));
      act(() => void vi.advanceTimersByTime(1000));
      expect(button).toHaveClass('opacity-0');
    } finally {
      vi.useRealTimers();
    }
  });

  it('renders the floor plan overlay from the top-level tour.floor_plans', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue({
      ...mockTour,
      floor_plans: [makeFloorPlan({ name: 'Ground floor' })],
    });

    renderPage();

    expect(await screen.findByTestId('floor-plan-overlay')).toHaveTextContent('Ground floor');
  });

  it('does not play an unpublished draft as an embed', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue({
      ...mockTour,
      status: 'draft',
      visibility: 'private',
    });

    renderPage();

    expect(await screen.findByText('Tour not available')).toBeInTheDocument();
    expect(screen.queryByTestId('panorama-viewer')).not.toBeInTheDocument();

    await waitFor(() => {
      const errorCall = messageListener.mock.calls.find(call => {
        const event = call[0] as MessageEvent;
        return event?.data?.type === 'tour_error';
      });
      expect(errorCall).toBeDefined();
    });

    const readyCall = messageListener.mock.calls.find(call => {
      const event = call[0] as MessageEvent;
      return event?.data?.type === 'ready';
    });
    expect(readyCall).toBeUndefined();
  });
});
