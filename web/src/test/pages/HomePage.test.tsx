import { afterEach, describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, within } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter } from 'react-router-dom';
import { HomePage } from '@/pages/HomePage';
import { listingResponse, showcaseListings } from '@/test/fixtures/showcase';

// The browser suite exercises the renderer. JSDOM does not supply a GL context.
vi.mock('@/components/landing/spatial/stage', () => ({
  mount: () => ({ turn: vi.fn(), top: vi.fn(), destroy: vi.fn() }),
}));

function home(route = '/') {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  const page = render(
    <QueryClientProvider client={client}>
      <MemoryRouter initialEntries={[route]}>
        <HomePage />
      </MemoryRouter>
    </QueryClientProvider>
  );
  return { ...page, client };
}

function mockListings(change: Record<string, unknown> = {}) {
  const request = vi.fn(async (url: string) => listingResponse(url, change));
  vi.stubGlobal('fetch', request);
  return request;
}

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.removeItem('tour-home-view');
});

describe('HomePage', () => {
  it('shows both illustrated tours with their sources, labels, local covers and public links', async () => {
    const request = mockListings();
    home();
    for (const item of showcaseListings) {
      const name = item.title.split(' — ')[0];
      const link = await within(screen.getByRole('region', { name: 'Explore a home' })).findByRole(
        'link',
        { name: new RegExp(name) }
      );
      expect(link).toHaveAttribute('href', `/showcase/${item.id}`);
      expect(link).toHaveTextContent('Artist’s impression');
      expect(link).toHaveTextContent(item.locality);
      expect(within(link).getByRole('img')).toHaveAttribute(
        'src',
        `/showcase/${item.id}/cover.webp`
      );
      expect(request).toHaveBeenCalledWith(
        expect.stringContaining(`/properties?ids=${item.id}`),
        expect.objectContaining({ credentials: 'omit', cache: 'no-store' })
      );
    }
    expect(screen.queryByText('Open living room demo')).not.toBeInTheDocument();
  });

  it.each([
    { is_available: false },
    { tour_id: 'managed' },
    { tour_cover_pano_url: 'https://example.com/cover.jpg' },
    { virtual_tour_url: 'https://example.com/tour' },
    { status: 'withdrawn' },
    { floor_plan_url: '/changed.jpg' },
    { main_image_url: '/other.jpg' },
  ])('offers the room demo alone if the source changed (%o)', async change => {
    mockListings(change);
    home();
    expect(await screen.findByRole('button', { name: 'Open living room demo' })).toBeVisible();
    expect(screen.queryAllByRole('link', { name: /open tour/i })).toHaveLength(0);
  });

  it('keeps one compatible tour when the other is offline and removes it if withdrawn', async () => {
    const [first, second] = showcaseListings;
    vi.stubGlobal('fetch', async (url: string) => {
      if (url.endsWith(`/properties?ids=${second.id}`)) throw new TypeError('Offline');
      return listingResponse(url);
    });
    const { client } = home();
    expect(await screen.findByRole('link', { name: /open tour/i })).toHaveAttribute(
      'href',
      `/showcase/${first.id}`
    );
    mockListings({ is_available: false });
    await client.invalidateQueries();
    expect(await screen.findByRole('button', { name: 'Open living room demo' })).toBeVisible();
    expect(screen.queryByRole('link', { name: /open tour/i })).toBeNull();
  });
});

describe('Homepage views', () => {
  it('retains direct view links, with model as the default', async () => {
    mockListings();
    localStorage.setItem('tour-home-view', 'invalid');
    const model = home();
    expect(await screen.findByRole('link', { name: 'Step inside' })).toHaveAttribute(
      'href',
      '/showcase/114?room=walk'
    );
    model.unmount();
    const inside = home('/?view=inside');
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Step inside.');
    expect(await screen.findByRole('link', { name: 'Tour this home' })).toHaveAttribute(
      'href',
      '/showcase/114?room=walk'
    );
    const expand = screen.getByRole('button', { name: 'Hide introduction' });
    fireEvent.click(expand);
    expect(screen.getByRole('button', { name: 'Show introduction' })).toBeVisible();
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(expand).toHaveAccessibleName('Hide introduction');
    inside.unmount();
    home();
    expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('Step inside.');
  });

  it('removes the direct Inside walkthrough when the listing becomes unavailable', async () => {
    mockListings();
    const { client } = home('/?view=inside');
    await screen.findByRole('link', { name: 'Tour this home' });
    mockListings({ is_available: false });
    await client.invalidateQueries();
    expect(await screen.findByRole('link', { name: 'Explore tours' })).toHaveAttribute(
      'href',
      '#tours'
    );
    expect(screen.queryByRole('link', { name: 'Tour this home' })).toBeNull();
  });

  it('lets reduced-motion visitors choose each chapter without scrolling', async () => {
    vi.stubGlobal('matchMedia', () => ({ matches: true }));
    mockListings();
    home('/?view=open-house');
    const rooms = await screen.findByRole('group', { name: 'Choose a room' });
    for (const [title, room] of [
      ['Bedroom', 'primary'],
      ['Floor plan', 'plan'],
      ['Living room', 'living'],
    ]) {
      const button = within(rooms).getByRole('button', { name: title });
      fireEvent.click(button);
      expect(button).toHaveAttribute('aria-pressed', 'true');
      expect(screen.getByRole('link', { name: 'Explore ' + title })).toHaveAttribute(
        'href',
        '/showcase/114?room=' + room
      );
    }
  });

  it('ties each step to a working example and hides the study on withdrawal', async () => {
    mockListings();
    const { client } = home();
    const steps = within(screen.getByRole('region', { name: 'How it works' }));
    for (const [title, room] of [
      ['Start with a space', 'plan'],
      ['Review each room', 'walk'],
      ['Share the tour', 'living'],
    ]) {
      fireEvent.click(await steps.findByRole('button', { name: title }));
      expect(steps.getByRole('link')).toHaveAttribute('href', '/showcase/114?room=' + room);
    }
    mockListings({ status: 'withdrawn' });
    await client.invalidateQueries();
    await screen.findByRole('button', { name: 'Open living room demo' });
    expect(steps.queryByRole('link')).toBeNull();
    expect(steps.getByText('Share the tour')).toBeVisible();
  });
});
