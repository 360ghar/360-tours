import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { createMemoryRouter, RouterProvider } from 'react-router-dom';
import { getShowcaseProperty } from '@/lib/showcase';
import { ROUTES } from '@/constants/routes';
import ShowcasePage from '@/pages/ShowcasePage';
import { listingResponse, showcaseListings, showcasePage } from '@/test/fixtures/showcase';
import { createEngine } from '@/components/features/walkthrough/engine';

// Keep the public listing gate, real layouts and navigation. Only replace the renderers.
vi.mock('@/components/features/RoomPanorama', () => ({
  RoomPanorama: ({ src }: { src: string }) => <img src={src} alt="Panorama" />,
}));
vi.mock('@/components/features/walkthrough/engine', () => ({ createEngine: vi.fn() }));

const disclosure = 'Artist’s impression · Estimated layout and furnishings';

function openTour(path: string, change: Record<string, unknown> = {}) {
  const request = vi.fn(async (url: string) => listingResponse(url, change));
  vi.stubGlobal('fetch', request);
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const router = createMemoryRouter(
    [
      { path: ROUTES.SHOWCASE, element: <ShowcasePage /> },
      { path: ROUTES.HOME, element: <h1>360 Tours home</h1> },
    ],
    { initialEntries: [path] }
  );
  render(
    <QueryClientProvider client={client}>
      <RouterProvider router={router} />
    </QueryClientProvider>
  );
  return { request, client, router };
}

afterEach(() => {
  vi.unstubAllGlobals();
  vi.resetAllMocks();
});

describe('Illustrated listing tours', () => {
  it('keeps the landing view after changing rooms, without accepting arbitrary destinations', async () => {
    const { router } = openTour('/showcase/114');
    await screen.findByRole('group', { name: 'Tour views' });
    await act(() => router.navigate('/showcase/114', { state: { homeView: 'open-house' } }));
    fireEvent.click(screen.getByRole('button', { name: 'Bedroom' }));
    await waitFor(() => expect(router.state.location.search).toBe('?room=primary'));
    expect(screen.getByRole('link', { name: 'Back to 360 Tours' })).toHaveAttribute(
      'href',
      '/?view=open-house'
    );
    await act(() =>
      router.navigate('/showcase/114', { state: { homeView: 'https://example.com/' } })
    );
    expect(screen.getByRole('link', { name: 'Back to 360 Tours' })).toHaveAttribute(
      'href',
      '/?view=model'
    );
  });

  it.each(['unknown', '0114', '1.14e2', '999'])(
    'rejects invalid or uncatalogued ID %s without fetching a listing',
    async id => {
      const { request } = openTour('/showcase/' + id + '?room=walk');
      expect(
        await screen.findByRole('heading', { name: 'This tour is unavailable' })
      ).toBeVisible();
      expect(request).not.toHaveBeenCalled();
      expect(createEngine).not.toHaveBeenCalled();
      expect(screen.queryByRole('group', { name: 'Tour views' })).toBeNull();
      expect(screen.getByRole('link', { name: 'Back to 360 Tours' })).toHaveAttribute(
        'href',
        '/?view=model'
      );
    }
  );

  it.each([
    { status: 'withdrawn' },
    { is_available: false },
    { floor_plan_url: '/changed.jpg' },
    { id: 96 },
    { tour_id: 'managed' },
    { tour_cover_pano_url: 'https://example.com/cover.jpg' },
    { virtual_tour_url: 'https://example.com/tour' },
  ])('hides a withdrawn or mismatched source on direct entry (%o)', async change => {
    openTour('/showcase/114?room=walk', change);
    expect(await screen.findByRole('button', { name: 'Try again' })).toBeVisible();
    expect(screen.queryByRole('region', { name: 'Explore the apartment' })).toBeNull();
    expect(screen.queryByRole('link', { name: /Listing/ })).toBeNull();
    expect(createEngine).not.toHaveBeenCalled();
  });

  it.each(showcaseListings)('accepts a complete final page for $id', async listing => {
    vi.stubGlobal('fetch', async () => Response.json(showcasePage([listing])));
    expect(await getShowcaseProperty(listing.id)).toMatchObject({ id: listing.id });
  });

  const finalPage = showcasePage([showcaseListings[0]]);
  it.each([
    { reason: 'missing has_more', body: { items: finalPage.items, next_cursor: null } },
    { reason: 'missing next_cursor', body: { items: finalPage.items, has_more: false } },
    { reason: 'null has_more', body: { ...finalPage, has_more: null } },
    { reason: 'numeric has_more', body: { ...finalPage, has_more: 0 } },
    { reason: 'string has_more', body: { ...finalPage, has_more: 'false' } },
    { reason: 'empty cursor', body: { ...finalPage, next_cursor: '' } },
    { reason: 'unexpected cursor', body: { ...finalPage, next_cursor: 'next' } },
    { reason: 'missing envelope', body: showcaseListings[0] },
    { reason: 'invalid items', body: { ...showcasePage([]), items: '114' } },
    { reason: 'empty result', body: showcasePage([]) },
    { reason: 'missing item', body: showcasePage([null]) },
    { reason: 'wrong ID', body: showcasePage([showcaseListings[1]]) },
    { reason: 'multiple listings', body: showcasePage(showcaseListings) },
    { reason: 'duplicate ID', body: showcasePage([showcaseListings[0], showcaseListings[0]]) },
    {
      reason: 'another page',
      body: { ...showcasePage([showcaseListings[0]]), has_more: true, next_cursor: 'next' },
    },
  ])('rejects a filtered list with $reason', async ({ body }) => {
    vi.stubGlobal('fetch', async () => Response.json(body));
    expect(await getShowcaseProperty(114)).toBeNull();
  });

  it('removes a withdrawn tour after revalidation and restores its chapter on a successful retry', async () => {
    const { client, request } = openTour('/showcase/96?room=primary');
    expect(await screen.findByRole('img', { name: 'Panorama' })).toHaveAttribute(
      'src',
      '/showcase/96/primary.jpg'
    );
    request.mockResolvedValueOnce(
      Response.json(showcasePage([{ ...showcaseListings[1], status: 'withdrawn' }]))
    );
    await act(async () => {
      await client.invalidateQueries();
    });
    const retry = await screen.findByRole('button', { name: 'Try again' });
    expect(screen.queryByRole('img')).toBeNull();
    fireEvent.click(retry);
    expect(await screen.findByRole('img', { name: 'Panorama' })).toHaveAttribute(
      'src',
      '/showcase/96/primary.jpg'
    );
  });

  it.each(showcaseListings)(
    'opens the bedroom chapter of $id and links its listing and source plan',
    async listing => {
      const { router, request } = openTour(
        '/showcase/' + listing.id + '?room=primary&from=gallery'
      );
      const name = listing.title.split(' — ')[0];
      expect(await screen.findByRole('heading', { name })).toBeVisible();
      expect(request).toHaveBeenCalledWith(
        expect.stringContaining('/properties?ids=' + listing.id),
        expect.objectContaining({
          credentials: 'omit',
          cache: 'no-store',
          redirect: 'error',
          signal: expect.any(AbortSignal),
        })
      );
      expect(screen.getByRole('link', { name: /Listing/ })).toHaveAttribute(
        'href',
        'https://360ghar.com/property/' + listing.id
      );
      expect(screen.getByText(disclosure)).toBeVisible();
      const views = within(screen.getByRole('group', { name: 'Tour views' }));
      expect(views.getByRole('button', { name: 'Bedroom', pressed: true })).toBeVisible();
      expect(screen.getByRole('img', { name: 'Panorama' })).toHaveAttribute(
        'src',
        '/showcase/' + listing.id + '/primary.jpg'
      );
      fireEvent.click(views.getByRole('button', { name: 'Living room' }));
      expect(
        await views.findByRole('button', { name: 'Living room', pressed: true })
      ).toBeVisible();
      expect(screen.getByRole('img', { name: 'Panorama' })).toHaveAttribute(
        'src',
        '/showcase/' + listing.id + '/living.jpg'
      );
      expect(new URLSearchParams(router.state.location.search).get('from')).toBe('gallery');
      expect(new URLSearchParams(router.state.location.search).get('room')).toBe('living');
      fireEvent.click(views.getByRole('button', { name: 'Listing plan' }));
      expect(await screen.findByText('360Ghar listing plan · Open for full size')).toBeVisible();
      expect(screen.queryByText(disclosure)).toBeNull();
      const original = screen.getByRole('img', {
        name: 'Original listing floor plan for ' + name + '. Open full size',
      });
      expect(original).toHaveAttribute('src', listing.floor_plan_url);
      expect(original.closest('a')).toHaveAttribute('href', listing.floor_plan_url);
      fireEvent.error(original);
      expect(screen.getByRole('link', { name: 'Open original plan on 360Ghar' })).toHaveAttribute(
        'href',
        listing.floor_plan_url
      );
      fireEvent.click(screen.getByRole('link', { name: 'Back to 360 Tours' }));
      expect(await screen.findByRole('heading', { name: '360 Tours home' })).toBeVisible();
    }
  );

  it.each(showcaseListings)(
    'loads the actual $id plan in visitor mode and switches back to panoramas',
    async listing => {
      const dispose = vi.fn();
      vi.mocked(createEngine).mockImplementation((_host, _plan, actions) => ({
        enter: room => actions.room(room.id),
        sync: vi.fn(),
        setEditing: vi.fn(),
        hold: vi.fn(),
        cancelDrag: () => false,
        toggle: vi.fn(),
        dispose,
      }));
      openTour('/showcase/' + listing.id + '?room=walk');
      const rooms = await screen.findByRole('combobox', { name: 'Go to room' }, { timeout: 4000 });
      await waitFor(() => expect(createEngine).toHaveBeenCalledOnce());
      expect(
        within(rooms).getAllByRole('option', { name: /^(primary bedroom|bedroom [0-9]+)$/i })
      ).toHaveLength(listing.bedrooms);
      expect(screen.getByText(disclosure)).toBeVisible();
      expect(screen.getByRole('group', { name: 'Walk controls' })).toBeVisible();
      expect(screen.queryByRole('button', { name: 'Furnish' })).toBeNull();
      fireEvent.change(rooms, { target: { value: 'primary' } });
      expect(rooms).toHaveDisplayValue('Primary bedroom');
      const views = within(screen.getByRole('group', { name: 'Tour views' }));
      fireEvent.click(screen.getByRole('button', { name: 'Floor plan' }));
      expect(screen.getByRole('group', { name: 'Floor plan rooms' })).toBeVisible();
      expect(views.getByRole('button', { name: 'Walk in 3D', pressed: true })).toBeVisible();
      fireEvent.click(screen.getByRole('button', { name: 'Listing plan' }));
      expect(
        await views.findByRole('button', { name: 'Listing plan', pressed: true })
      ).toBeVisible();
      expect(screen.getByRole('img', { name: /Original listing floor plan/ })).toHaveAttribute(
        'src',
        listing.floor_plan_url
      );
      fireEvent.click(views.getByRole('button', { name: 'Living room' }));
      expect(
        await views.findByRole('button', { name: 'Living room', pressed: true })
      ).toBeVisible();
      expect(dispose).toHaveBeenCalledOnce();
      expect(screen.getByRole('img', { name: 'Panorama' })).toHaveAttribute(
        'src',
        '/showcase/' + listing.id + '/living.jpg'
      );
    }
  );
});
