import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { createMemoryRouter, RouterProvider } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { router } from '@/lib/router';
import { ROUTES } from '@/constants/routes';
import { useAuthStore } from '@/stores/authStore';
import { showcaseListings } from '@/test/fixtures/showcase';

vi.mock('@/components/landing/spatial/stage', () => ({
  mount: () => ({ destroy: vi.fn(), turn: vi.fn(), top: vi.fn() }),
}));

// Exercise the actual homepage route, isolating unrelated protected pages.
const home = router.routes.find(
  route => route.path === '/' && route.children?.some(child => child.index)
)!;

function openHome(url: string, signedIn: boolean, loading = false) {
  useAuthStore.setState({ isAuthenticated: signedIn, isLoading: loading });
  vi.stubGlobal('fetch', async (url: string) => {
    const source = showcaseListings.find(item => url.endsWith('/' + item.id));
    return source ? Response.json(source) : new Response(null, { status: 404 });
  });
  const routes = createMemoryRouter(
    [
      home,
      { path: ROUTES.DASHBOARD, element: <h1>Your tours</h1> },
      { path: ROUTES.REGISTER, element: <h1>Register</h1> },
    ],
    { initialEntries: [url] }
  );
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  render(
    <QueryClientProvider client={client}>
      <RouterProvider router={routes} />
    </QueryClientProvider>
  );
  return routes;
}

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
  localStorage.removeItem('tour-home-view');
  useAuthStore.setState({ isAuthenticated: false, isLoading: false });
});

describe('Landing routes', () => {
  it.each(['/', '/?view=constructor'])(
    'keeps the signed-in dashboard shortcut on %s',
    async url => {
      localStorage.setItem('tour-home-view', 'inside');
      const routes = openHome(url, true);
      expect(await screen.findByRole('heading', { name: 'Your tours' })).toBeVisible();
      expect(routes.state.location.pathname).toBe(ROUTES.DASHBOARD);
    }
  );

  it('renders a shared view through session hydration and keeps navigation in the chosen view', async () => {
    const routes = openHome('/?view=inside&utm_source=test', false, true);
    const picker = screen.getByRole('combobox', { name: 'Homepage view' });
    expect(picker).toHaveValue('inside');
    act(() => useAuthStore.setState({ isAuthenticated: true, isLoading: false }));
    expect(screen.getByRole('link', { name: 'Dashboard' })).toHaveAttribute(
      'href',
      ROUTES.DASHBOARD
    );
    for (const link of screen.getAllByRole('link', { name: 'Create a tour' })) {
      expect(link).toHaveAttribute('href', ROUTES.TOUR_CREATE);
    }
    expect(screen.queryByRole('link', { name: 'Sign in' })).toBeNull();
    fireEvent.change(picker, { target: { value: 'open-house' } });
    expect(await screen.findByRole('link', { name: 'Look around' })).toHaveAttribute(
      'href',
      '/showcase/114?room=living'
    );
    expect(routes.state.location.search).toBe('?view=open-house&utm_source=test');
    for (const logo of screen.getAllByRole('link', { name: '360 Tours home' })) {
      expect(logo).toHaveAttribute('href', '/?view=open-house');
    }
    fireEvent.change(picker, { target: { value: 'model' } });
    expect(await screen.findByRole('link', { name: 'Step inside' })).toHaveAttribute(
      'href',
      '/showcase/114?room=walk'
    );
    expect(routes.state.location.search).toBe('?view=model&utm_source=test');
  });

  it('preserves registration and the creation destination for visitors', async () => {
    const routes = openHome('/?view=model', false);
    expect(screen.getByRole('link', { name: 'Sign in' })).toHaveAttribute('href', ROUTES.LOGIN);
    fireEvent.click(screen.getByRole('link', { name: 'Get started' }));
    expect(await screen.findByRole('heading', { name: 'Register' })).toBeVisible();
    expect(routes.state.location.state).toEqual({ from: ROUTES.TOUR_CREATE });
  });
});
