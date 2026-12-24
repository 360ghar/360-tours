import { it, vi, expect, afterEach } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { makeTour, makePublicTour, makePublicScene } from '@/test/fixtures';
import { toursApi } from '@/api/tours';
import { StreetViewExport } from '@/components/features/StreetViewExport';
vi.mock('@/api/tours', () => ({ toursApi: { getPublicTour: vi.fn() } }));
vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: { getTokens: () => ({ access_token: 'owner' }) },
}));
function setup(verified: boolean) {
  vi.stubEnv('VITE_GOOGLE_STREET_VIEW_CLIENT_ID', 'test');
  vi.mocked(toursApi.getPublicTour).mockResolvedValue(
    makePublicTour({
      visibility: 'public',
      is_public: true,
      release_generation: 'gen',
      scenes: [makePublicScene({ id: 's', verified_capture: verified })],
    })
  );
  render(
    <QueryClientProvider client={new QueryClient()}>
      <StreetViewExport
        tour={makeTour({
          id: 't',
          status: 'published',
          visibility: 'public',
          is_public: true,
          moderation_status: 'approved',
        })}
        scene="s"
      />
    </QueryClientProvider>
  );
}
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
  vi.clearAllMocks();
});
it('keeps publication unavailable without trusted verification', async () => {
  setup(false);
  await waitFor(() => expect(toursApi.getPublicTour).toHaveBeenCalled());
  expect(screen.queryByText(/Google Street View/)).toBeNull();
});
it('requires explicit consent and fresh Google authorisation before sending to the approved release', async () => {
  const post = vi.fn(async () => new Response(JSON.stringify({ photo_id: 'result' })));
  vi.stubGlobal('fetch', post);
  vi.stubGlobal('google', {
    accounts: {
      oauth2: {
        initTokenClient: ({ callback }: { callback: (data: unknown) => void }) => ({
          requestAccessToken: () => callback({ access_token: 'temporary' }),
        }),
      },
    },
  });
  setup(true);
  await userEvent.click(await screen.findByText(/Google Street View/));
  expect(screen.getByRole('button')).toBeDisabled();
  await userEvent.click(screen.getByRole('checkbox'));
  await userEvent.click(screen.getByRole('button'));
  expect(post).not.toHaveBeenCalled();
  await userEvent.click(await screen.findByRole('button', { name: /Authorise/ }));
  expect(await screen.findByText(/photo ID result/)).toBeVisible();
  expect(post).toHaveBeenCalledWith(
    expect.stringContaining('/tours/t/street-view'),
    expect.objectContaining({
      headers: expect.objectContaining({ 'X-Google-Access-Token': 'temporary' }),
      body: JSON.stringify({
        scene_id: 's',
        release_generation: 'gen',
        consent: true,
        external_publication_acknowledged: true,
      }),
    })
  );
});
