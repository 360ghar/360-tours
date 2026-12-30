import { expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import { MemoryRouter, Routes, Route } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { ErrorBoundary } from '@/components/features/ErrorBoundary';
import { EmbedTourPage } from '@/pages/EmbedTourPage';
import { makePublicScene, makePublicTour } from '@/test/fixtures';

/** Ends the download of the viewer without the viewer. */
const download = vi.hoisted(() => {
  let fail = () => {};
  const failed = new Promise<void>(resolve => (fail = resolve));
  return { failed, fail: () => fail() };
});
vi.mock('@/components/features/PanoramaViewer', async () => {
  await download.failed;
  throw new Error('Failed to fetch dynamically imported module');
});

vi.mock('@/api', () => ({
  toursApi: {
    getPublicTour: async () => makePublicTour({ scenes: [makePublicScene({ title: 'Hall' })] }),
    trackEvent: vi.fn().mockResolvedValue(undefined),
  },
}));

it('does not tell the host page that the tour is ready when the viewer cannot load', async () => {
  vi.spyOn(console, 'error').mockImplementation(() => {});
  const post = vi.spyOn(window, 'postMessage').mockImplementation(() => {});
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={['/embed/tour-1']}>
        <ErrorBoundary>
          <Routes>
            <Route path="/embed/:id" element={<EmbedTourPage />} />
          </Routes>
        </ErrorBoundary>
      </MemoryRouter>
    </QueryClientProvider>
  );
  await screen.findByText('Powered by 360 Viewer');
  expect(post).not.toHaveBeenCalled();

  download.fail();
  await screen.findByText('Something went wrong');
  expect(post).not.toHaveBeenCalled();
});
