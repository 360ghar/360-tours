import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter, Routes, Route } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { PublicTourPage } from '@/pages/PublicTourPage';
import { toursApi } from '@/api';
import { DEFAULT_TOUR_SETTINGS } from '@/constants';
import {
  makeFloorPlan as makeFloorPlanFixture,
  makeHotspot,
  makePublicScene,
  makePublicTour,
} from '@/test/fixtures';
import type { FloorPlan, Hotspot, PublicScene, PublicTour } from '@/types';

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
vi.mock('@/components/features/ShareModal', () => ({
  ShareModal: () => null,
}));
vi.mock('@/components/features/FloorPlanOverlay', () => ({
  FloorPlanOverlay: ({ floorPlans }: { floorPlans: Array<{ id: string; name: string }> }) => (
    <div data-testid="floor-plan-overlay">{floorPlans.map(fp => fp.name).join(',')}</div>
  ),
}));
// One spy for every render, so a test can read the events that the page sends.
const { trackEventSpy } = vi.hoisted(() => ({ trackEventSpy: vi.fn() }));
vi.mock('@/hooks/usePublicTourTracking', () => ({
  usePublicTourTracking: () => ({ trackEvent: trackEventSpy, sessionId: 'test-session' }),
}));

vi.mock('@/api', () => ({
  toursApi: {
    getPublicTour: vi.fn(),
    trackEvent: vi.fn().mockResolvedValue(undefined),
    likePublicTour: vi.fn().mockResolvedValue({ like_count: 8 }),
    unlikePublicTour: vi.fn().mockResolvedValue({ like_count: 6 }),
  },
}));

const makeScene = (
  id: string,
  title: string,
  order: number,
  hotspots: Hotspot[] = []
): PublicScene =>
  makePublicScene({
    id,
    title,
    order_index: order,
    image_url: `https://example.com/${id}.jpg`,
    thumbnail_url: `https://example.com/${id}-thumb.jpg`,
    hotspots,
  });

const makeFloorPlan = (id: string, name: string, floorNumber: number): FloorPlan =>
  makeFloorPlanFixture({
    id,
    name,
    image_url: `https://example.com/${id}.png`,
    floor_number: floorNumber,
  });

const makeTour = (overrides: Partial<PublicTour> = {}): PublicTour =>
  makePublicTour({
    title: 'Lakeside Villa',
    like_count: 3,
    settings: { ...DEFAULT_TOUR_SETTINGS },
    scenes: [
      makeScene('scene-a', 'Living Room', 0, [
        makeHotspot({
          id: 'hs-info',
          scene_id: 'scene-a',
          type: 'info',
          title: 'About this room',
          content: { text: 'Sunny corner room with a fireplace' },
        }),
        makeHotspot({
          id: 'hs-nav',
          scene_id: 'scene-a',
          type: 'navigation',
          title: 'Go to Bedroom',
          target_scene_id: 'scene-b',
        }),
      ]),
      makeScene('scene-b', 'Bedroom', 1, [
        makeHotspot({
          id: 'hs-bedroom',
          scene_id: 'scene-b',
          type: 'info',
          title: 'Bedroom note',
          content: { text: 'Quiet street side' },
        }),
      ]),
    ],
    ...overrides,
  });

function renderPage(url = '/view/tour-1') {
  const queryClient = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 } },
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter initialEntries={[url]}>
        <Routes>
          <Route path="/view/:id" element={<PublicTourPage />} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>
  );
}

const errorWithStatus = (status: number, message = 'Server error') =>
  Object.assign(new Error(message), { response: { status, data: {} } });

describe('PublicTourPage states', () => {
  beforeEach(() => {
    vi.mocked(toursApi.getPublicTour).mockReset();
    vi.mocked(toursApi.trackEvent).mockReset().mockResolvedValue(undefined);
    vi.mocked(toursApi.likePublicTour).mockClear();
    vi.mocked(toursApi.unlikePublicTour).mockClear();
    trackEventSpy.mockClear();
  });

  it('renders an error state with retry for a non-404 fetch failure, then recovers', async () => {
    vi.mocked(toursApi.getPublicTour)
      .mockRejectedValueOnce(errorWithStatus(500, 'Server error'))
      .mockResolvedValueOnce(makeTour());

    renderPage();

    expect(
      await screen.findByRole('heading', { name: "Couldn't load this tour" })
    ).toBeInTheDocument();
    expect(screen.queryByRole('heading', { name: 'Tour Not Found' })).not.toBeInTheDocument();

    await userEvent.click(screen.getByRole('button', { name: 'Retry' }));

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    expect(toursApi.getPublicTour).toHaveBeenCalledTimes(2);
  });

  it('renders the not-found state with a homepage link for a 404', async () => {
    vi.mocked(toursApi.getPublicTour).mockRejectedValue(errorWithStatus(404, 'Not Found'));

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Tour Not Found' })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Retry' })).not.toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Go to homepage' })).toHaveAttribute('href', '/');
  });

  it.each(['ctrlKey', 'metaKey', 'altKey'] as const)(
    'leaves browser shortcuts with %s alone',
    async modifier => {
      vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour());
      renderPage();
      await screen.findByTestId('panorama-viewer');

      fireEvent.keyDown(document.body, { key: 'n', [modifier]: true });
      expect(screen.queryByTestId('hotspot-hs-bedroom')).not.toBeInTheDocument();

      fireEvent.keyDown(document.body, { key: 'n' });
      expect(await screen.findByTestId('hotspot-hs-bedroom')).toBeInTheDocument();
    }
  );

  it('renders the like count from the fetched tour and takes the new count from the like answer', async () => {
    // The public tour carries no per-viewer flag: the server counts each viewer once.
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour({ like_count: 7 }));

    renderPage();

    const likeButton = await screen.findByRole('button', { name: 'Like this tour' });
    expect(likeButton).toHaveAttribute('aria-pressed', 'false');
    expect(withinLikeButtonCount('Like this tour')).toBe('7');

    await userEvent.click(likeButton);

    const unlikeButton = await screen.findByRole('button', { name: 'Unlike this tour' });
    expect(unlikeButton).toHaveAttribute('aria-pressed', 'true');
    // The count comes from the `{like_count}` answer of POST /like.
    await waitFor(() => expect(withinLikeButtonCount('Unlike this tour')).toBe('8'));
    expect(toursApi.likePublicTour).toHaveBeenCalledWith('tour-1');
  });

  it('opens the linked room and lets the visitor leave it', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour());
    renderPage('/view/tour-1?scene=scene-b');
    expect(await screen.findByTestId('hotspot-hs-bedroom')).toBeInTheDocument();
    await userEvent.click(screen.getByRole('button', { name: 'Open Living Room' }));
    expect(screen.getByTestId('hotspot-hs-nav')).toBeInTheDocument();
    expect(screen.queryByTestId('hotspot-hs-bedroom')).not.toBeInTheDocument();
  });

  it('opens the info card and navigates when hotspot markers are clicked', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour());

    renderPage();

    await userEvent.click(await screen.findByTestId('hotspot-hs-info'));
    expect(await screen.findByRole('heading', { name: 'About this room' })).toBeInTheDocument();
    expect(screen.getByText('Sunny corner room with a fireplace')).toBeInTheDocument();

    await userEvent.click(screen.getByRole('button', { name: /close/i }));
    await userEvent.click(screen.getByTestId('hotspot-hs-nav'));

    expect(await screen.findByTestId('hotspot-hs-bedroom')).toBeInTheDocument();
    expect(screen.queryByTestId('hotspot-hs-nav')).not.toBeInTheDocument();
  });

  it.each([
    ['https://example.com/brochure', true],
    ['javascript:alert(1)', false],
  ])('opens a link hotspot to %s directly: %s', async (url, opens) => {
    const link = makeHotspot({ id: 'hs-link', type: 'link', title: 'Brochure', content: { url } });
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(
      makeTour({ scenes: [makeScene('scene-a', 'Living Room', 0, [link])] })
    );
    const open = vi.spyOn(window, 'open').mockReturnValue(null);
    renderPage();
    await userEvent.click(await screen.findByTestId('hotspot-hs-link'));

    expect(trackEventSpy).toHaveBeenCalledWith('hotspot_click', 'scene-a', 'hs-link');
    expect(open).toHaveBeenCalledTimes(opens ? 1 : 0);
    expect(screen.queryByRole('dialog') !== null).toBe(!opens);
    open.mockRestore();
  });

  it('sends one event for each fullscreen change', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour());
    renderPage();
    await screen.findByTestId('panorama-viewer');
    trackEventSpy.mockClear();
    fireEvent(document, new Event('fullscreenchange'));
    expect(trackEventSpy.mock.calls).toEqual([
      ['fullscreen_exit', undefined, undefined, { is_fullscreen: false }],
    ]);
  });

  it('gives the branding font a fallback, so a missing font never falls to the browser serif', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour());
    const { container } = renderPage();
    await screen.findByRole('heading', { name: 'Lakeside Villa' });
    expect(container.querySelector<HTMLElement>('[style*="font-family"]')?.style.fontFamily).toBe(
      'Satoshi, var(--font-body)'
    );
  });

  it('renders the floor plan overlay from the top-level tour.floor_plans', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(
      makeTour({
        floor_plans: [
          makeFloorPlan('fp-1', 'Ground floor', 1),
          makeFloorPlan('fp-2', 'First floor', 2),
        ],
      })
    );

    renderPage();

    expect(await screen.findByTestId('floor-plan-overlay')).toHaveTextContent(
      'Ground floor,First floor'
    );
  });

  it('ignores a settings.floor_plans key and renders no overlay without top-level plans', async () => {
    // The backend never sends settings.floor_plans. A stale key must not feed the overlay.
    const staleSettings = { floor_plans: [makeFloorPlan('fp-old', 'Stale plan', 1)] };
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(
      makeTour({
        settings: { ...DEFAULT_TOUR_SETTINGS, ...staleSettings },
        floor_plans: [],
      })
    );

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    expect(screen.queryByTestId('floor-plan-overlay')).not.toBeInTheDocument();
  });

  it('does not play an unpublished or private tour as a public viewer', async () => {
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(
      makeTour({ status: 'draft', visibility: 'private' })
    );

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Tour Not Found' })).toBeInTheDocument();
    expect(screen.queryByTestId('panorama-viewer')).not.toBeInTheDocument();
  });
});

type NavigatorWithXr = Navigator & { xr?: unknown };

// The fetched tour id differs from the route param, so the link must use tour.id.
const VR_TOUR_ID = '3f2b8c1e-5d4a-4b6f-9a7e-1c2d3e4f5a6b';
const VR_BASE_URL = 'https://vr.example.com/';

function setXr(isSessionSupported: (mode: string) => Promise<boolean>) {
  Object.defineProperty(navigator, 'xr', {
    configurable: true,
    value: { isSessionSupported },
  });
}

// Lets a settled XR promise and its state update finish before a "hidden" check.
async function flushMacrotask() {
  await act(async () => {
    await new Promise(resolve => setTimeout(resolve, 0));
  });
}

function expectNoEnterVrLink() {
  // Exact names: the stereo toggle in the viewer is "Enter VR mode".
  expect(screen.queryByRole('link', { name: 'Enter VR' })).toBeNull();
  // An <a> without href has no link role, so also check the text.
  expect(screen.queryByText('Enter VR')).toBeNull();
}

describe('PublicTourPage Enter VR link', () => {
  beforeEach(() => {
    vi.mocked(toursApi.getPublicTour).mockReset();
    trackEventSpy.mockClear();
  });

  afterEach(() => {
    delete (navigator as NavigatorWithXr).xr;
    vi.unstubAllEnvs();
  });

  it('shows Enter VR with the 360-vr link of the fetched tour when immersive-vr is supported', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue(true);
    setXr(isSessionSupported);
    vi.stubEnv('VITE_VR_BASE_URL', VR_BASE_URL);
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour({ id: VR_TOUR_ID }));

    renderPage('/view/tour-1');

    const link = await screen.findByRole('link', { name: 'Enter VR' });
    expect(link).toHaveAttribute('href', `https://vr.example.com/t/${VR_TOUR_ID}`);
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute('rel', 'noopener noreferrer');
    expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr');
    expect(trackEventSpy).not.toHaveBeenCalled();

    // jsdom cannot navigate; stop the default action. React still gets the click.
    link.addEventListener('click', event => event.preventDefault());
    await userEvent.click(link);

    expect(trackEventSpy).toHaveBeenCalledTimes(1);
    expect(trackEventSpy).toHaveBeenCalledWith('vr_enter', undefined, undefined, {
      mode: 'headset',
    });
  });

  it('hides Enter VR when immersive-vr is not supported', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue(false);
    setXr(isSessionSupported);
    vi.stubEnv('VITE_VR_BASE_URL', VR_BASE_URL);
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour({ id: VR_TOUR_ID }));

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    await waitFor(() => expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr'));
    await flushMacrotask();
    expectNoEnterVrLink();
  });

  it('hides Enter VR when the browser has no navigator.xr', async () => {
    vi.stubEnv('VITE_VR_BASE_URL', VR_BASE_URL);
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour({ id: VR_TOUR_ID }));

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    await flushMacrotask();
    expectNoEnterVrLink();
  });

  it('hides Enter VR when the immersive-vr check rejects', async () => {
    const isSessionSupported = vi.fn().mockRejectedValue(new Error('SecurityError'));
    setXr(isSessionSupported);
    vi.stubEnv('VITE_VR_BASE_URL', VR_BASE_URL);
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour({ id: VR_TOUR_ID }));

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    await waitFor(() => expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr'));
    await flushMacrotask();
    expectNoEnterVrLink();
  });

  it('hides Enter VR when VITE_VR_BASE_URL is empty, even with immersive-vr support', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue(true);
    setXr(isSessionSupported);
    vi.stubEnv('VITE_VR_BASE_URL', '');
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(makeTour({ id: VR_TOUR_ID }));

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    await waitFor(() => expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr'));
    await flushMacrotask();
    expectNoEnterVrLink();
  });

  it('hides Enter VR when the tour settings turn VR off, even with immersive-vr support', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue(true);
    setXr(isSessionSupported);
    vi.stubEnv('VITE_VR_BASE_URL', VR_BASE_URL);
    vi.mocked(toursApi.getPublicTour).mockResolvedValue(
      makeTour({ id: VR_TOUR_ID, settings: { ...DEFAULT_TOUR_SETTINGS, enable_vr: false } })
    );

    renderPage();

    expect(await screen.findByRole('heading', { name: 'Lakeside Villa' })).toBeInTheDocument();
    await waitFor(() => expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr'));
    await flushMacrotask();
    expectNoEnterVrLink();
  });
});

function withinLikeButtonCount(label: string): string | null {
  // The count is rendered as a span inside the like button.
  const button = document.querySelector(`button[aria-label="${label}"]`);
  if (!button) return null;
  return button.querySelector('span')?.textContent ?? null;
}
