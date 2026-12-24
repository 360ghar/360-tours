import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { toursApi } from '@/api';
import { AnalyticsPage } from '@/pages/analytics/AnalyticsPage';
import { TourAnalyticsPage } from '@/pages/tours/TourAnalyticsPage';
import type { TourAnalytics } from '@/types';
import { makeTour } from '../fixtures';

vi.mock('@/api', () => ({
  toursApi: {
    getAllTours: vi.fn(),
    getDashboardStats: vi.fn().mockResolvedValue({}),
    getTour: vi.fn(),
    getScenes: vi.fn().mockResolvedValue([]),
    getTourAnalytics: vi.fn(),
  },
}));

// jsdom has no layout, so recharts draws nothing. Show the names and the fills.
vi.mock('recharts', () => {
  const Box = ({ children }: { children?: ReactNode }) => <div>{children}</div>;
  const None = () => null;
  return {
    Pie: ({ data, children }: { data: { name: string }[]; children?: ReactNode }) => (
      <div>
        {data.map(d => (
          <span key={d.name} data-testid="device">
            {d.name}
          </span>
        ))}
        {children}
      </div>
    ),
    Cell: ({ fill }: { fill: string }) => <i data-testid="fill">{fill}</i>,
    ...Object.fromEntries(
      ['ResponsiveContainer', 'PieChart', 'BarChart', 'LineChart', 'ScatterChart'].map(n => [n, Box])
    ),
    ...Object.fromEntries(
      ['AreaChart', 'Bar', 'Line', 'Area', 'Scatter', 'XAxis', 'YAxis', 'ZAxis'].map(n => [n, None])
    ),
    CartesianGrid: None,
    Tooltip: None,
    Legend: None,
  };
});

const analytics = (devices: Partial<TourAnalytics['device_breakdown']>) =>
  ({
    total_views: 9,
    unique_views: 9,
    total_likes: 0,
    total_shares: 0,
    avg_session_duration: 10,
    device_breakdown: { desktop: 0, mobile: 0, tablet: 0, vr: 0, ...devices },
  }) as unknown as TourAnalytics;

async function deviceColours(page: ReactNode, devices: Partial<TourAnalytics['device_breakdown']>) {
  const tour = makeTour({ id: 'tour-1' });
  vi.mocked(toursApi.getAllTours).mockResolvedValue([tour]);
  vi.mocked(toursApi.getTour).mockResolvedValue(tour as never);
  vi.mocked(toursApi.getTourAnalytics).mockResolvedValue(analytics(devices));
  render(
    <QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}>
      <MemoryRouter initialEntries={['/tours/tour-1']}>
        <Routes>
          <Route path="/tours/:id" element={page} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>
  );
  const names = (await screen.findAllByTestId('device')).map(e => e.textContent);
  const fills = screen.getAllByTestId('fill').map(e => e.textContent);
  cleanup();
  return Object.fromEntries(names.map((name, i) => [name, fills[i]]));
}

afterEach(cleanup);

describe.each([
  ['AnalyticsPage', <AnalyticsPage key="a" />],
  ['TourAnalyticsPage', <TourAnalyticsPage key="t" />],
])('%s device colours', (_, page) => {
  it('gives a device the same colour whichever other devices have views', async () => {
    const all = await deviceColours(page, { desktop: 1, mobile: 2, tablet: 3, vr: 4 });
    expect(Object.keys(all)).toEqual(['Desktop', 'Mobile', 'Tablet', 'VR']);
    expect(new Set(Object.values(all)).size).toBe(4);

    expect(await deviceColours(page, { vr: 4 })).toEqual({ VR: all.VR });
    expect(await deviceColours(page, { mobile: 2, tablet: 3 })).toEqual({
      Mobile: all.Mobile,
      Tablet: all.Tablet,
    });
  });
});

it('uses the same device colours on both pages', async () => {
  const devices = { desktop: 1, mobile: 2, tablet: 3, vr: 4 };
  expect(await deviceColours(<AnalyticsPage />, devices)).toEqual(
    await deviceColours(<TourAnalyticsPage />, devices)
  );
});
