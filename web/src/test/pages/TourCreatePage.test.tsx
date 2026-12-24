import { useAuthStore } from '@/stores';
import { makeUser, makeProperty } from '@/test/fixtures';
import { propertiesApi } from '@/api/properties';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { fireEvent, within, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { TourCreatePage } from '@/pages/tours/TourCreatePage';
import { toursApi } from '@/api';
import { DEFAULT_TOUR_SETTINGS, ROUTES } from '@/constants';
import { makeScene, makeTour } from '@/test/fixtures';
import type { Tour } from '@/types';

const navigateMock = vi.hoisted(() => vi.fn());

vi.mock('react-router-dom', async () => {
  const actual = await vi.importActual<typeof import('react-router-dom')>('react-router-dom');
  return {
    ...actual,
    useNavigate: () => navigateMock,
  };
});

vi.mock('@/api', () => ({
  toursApi: {
    createTour: vi.fn(),
    getWorlds: vi.fn(),
    updateTour: vi.fn(),
    createScenesFromUploads: vi.fn(),
    setTourProperty: vi.fn(),
  },
}));
vi.mock('@/lib/r2Upload', async importOriginal => {
  const actual = await importOriginal<typeof import('@/lib/r2Upload')>();
  return {
    ...actual,
    uploadTourFile: vi.fn(async (tourId, file, options) => {
      const key = 'private/living.png';
      options.resume.save({
        fingerprint: actual.fileFingerprint(tourId, file),
        key,
        stage: 'uploaded',
        doneParts: [],
      });
      return { key };
    }),
  };
});
import { uploadTourFile } from '@/lib/r2Upload';

vi.mock('@/components/features', () => ({
  AITourWizard: ({ open }: { open: boolean }) => (open ? <div role="dialog">AI wizard</div> : null),
}));

const createdTour: Tour = makeTour({
  id: 'tour-new',
  title: 'Manual Draft',
  settings: { ...DEFAULT_TOUR_SETTINGS },
});

function renderPage(initialEntry = '/tours/create') {
  const queryClient = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 }, mutations: { retry: false } },
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter initialEntries={[initialEntry]}>
        <TourCreatePage />
      </MemoryRouter>
    </QueryClientProvider>
  );
}

async function reachUploadStep() {
  await userEvent.click(screen.getByRole('button', { name: 'Upload only' }));
  await userEvent.type(screen.getByLabelText('Tour Title'), 'Manual Draft');
  await userEvent.click(screen.getByRole('button', { name: 'Continue to Upload' }));
  expect(await screen.findByRole('heading', { name: 'Upload 360° Images' })).toBeInTheDocument();
}

function pngFile(name: string) {
  return new File(['png-bytes'], name, { type: 'image/png' });
}

describe('TourCreatePage manual upload', () => {
  beforeEach(() => {
    useAuthStore.setState({ user: makeUser() });
    navigateMock.mockReset();
    vi.mocked(toursApi.getWorlds).mockReset().mockResolvedValue([]);
    vi.mocked(toursApi.createTour).mockReset().mockResolvedValue(createdTour);
    vi.mocked(toursApi.updateTour).mockReset();
    vi.clearAllMocks();
    vi.mocked(toursApi.createScenesFromUploads).mockResolvedValue({
      items: [{ index: 0, original_key: 'private/living.png', scene: makeScene() }],
    });
  });

  it('offers five ways to create a tour and only enables available modes', async () => {
    renderPage();
    expect(screen.getAllByRole('heading', { level: 2 }).map(h => h.textContent)).toEqual([
      'Capture with the app',
      'Upload 360 photos',
      'Video',
      'Floor plan',
      'Map/building',
    ]);
    for (const name of ['Video', 'Floor plan', 'Map/building']) {
      const card = within(screen.getByRole('region', { name }));
      expect(card.getByRole('button', { name: 'Create from ' + name })).toBeEnabled();
      expect(card.queryByRole('link')).toBeNull();
    }
    await userEvent.click(screen.getByRole('button', { name: 'Build with AI' }));
    expect(screen.getByRole('dialog')).toBeVisible();
    expect(toursApi.getWorlds).not.toHaveBeenCalled();
  });

  it('creates a map draft and requires consent before processing', async () => {
    renderPage();
    await userEvent.click(screen.getByRole('button', { name: 'Create from Map/building' }));
    await userEvent.type(screen.getByLabelText('Tour Title'), 'Map draft');
    await userEvent.click(screen.getByRole('button', { name: 'Continue to Upload' }));
    expect(await screen.findByRole('button', { name: 'Start build' })).toBeDisabled();
    expect(toursApi.createTour).toHaveBeenCalledWith(
      expect.objectContaining({ source_mode: 'map' }),
      expect.any(String)
    );
    expect(toursApi.getWorlds).not.toHaveBeenCalled();
    expect(screen.getByRole('checkbox', { name: /permission/ })).toBeDisabled();
    for (const [name, value] of [
      ['Latitude', '0'],
      ['Longitude', '77'],
      ['Floors', '5'],
      ['Unit floor (ground = 1)', '1'],
    ]) {
      await userEvent.type(screen.getByLabelText(name), value);
    }
    await userEvent.click(screen.getByLabelText('Use OpenStreetMap'));
    await userEvent.click(screen.getByRole('button', { name: 'Review building' }));
    await userEvent.click(screen.getByRole('checkbox', { name: /permission/ }));
    expect(screen.getByRole('button', { name: 'Start build' })).toBeEnabled();
  });
  it.each(['linked', 'failed', 'wrong-tour'] as const)(
    'uses the saved link for a map draft (%s)',
    async result => {
      const listings = vi
        .spyOn(propertiesApi, 'getMyProperties')
        .mockResolvedValue([makeProperty({ id: 42 })]);
      const link = vi.mocked(toursApi.setTourProperty);
      if (result === 'failed') link.mockRejectedValueOnce(Error('Link failed'));
      else
        link.mockResolvedValueOnce({
          tour_id: result === 'linked' ? 'tour-new' : 'other',
          property_id: 42,
        });
      try {
        renderPage('/tours/create?property_id=42');
        await userEvent.click(screen.getByRole('button', { name: 'Create from Map/building' }));
        await userEvent.type(screen.getByLabelText('Tour Title'), 'Map draft');
        await userEvent.click(screen.getByRole('button', { name: 'Continue to Upload' }));
        await screen.findByRole('button', { name: 'Review building' });
        if (result === 'linked')
          expect(await screen.findByText('Linked property #42')).toBeVisible();
        else expect(listings).not.toHaveBeenCalled();
      } finally {
        listings.mockRestore();
      }
    }
  );
  it('allows a ready world alone and still waits for pending files', async () => {
    vi.mocked(toursApi.getWorlds).mockResolvedValue([
      {
        id: 'world',
        tour_id: 'tour-new',
        kind: 'mesh',
        format: 'glb',
        provenance: 'uploaded',
        created_at: createdTour.created_at,
        updated_at: createdTour.updated_at,
        status: 'ready',
      },
    ]);
    renderPage();
    await reachUploadStep();
    expect(await screen.findByRole('button', { name: 'Continue to Editor' })).toBeVisible();
    expect(toursApi.getWorlds).toHaveBeenCalledWith('tour-new');
    let interrupt!: (error: Error) => void;
    vi.mocked(uploadTourFile).mockImplementationOnce(
      () => new Promise((_, reject) => { interrupt = reject; })
    );
    await userEvent.upload(
      document.querySelector<HTMLInputElement>('input[type=file]')!,
      pngFile('one.png')
    );
    expect(screen.queryByRole('button', { name: 'Continue to Editor' })).toBeNull();
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Upload 1 file' }));
    await waitFor(() => expect(uploadTourFile).toHaveBeenCalled());
    expect(screen.queryByRole('button', { name: 'Continue to Editor' })).toBeNull();
    interrupt(new Error('Interrupted'));
    expect(await screen.findByRole('button', { name: 'Retry failed uploads' })).toBeVisible();
    expect(screen.getByRole('button', { name: 'Continue to Editor' })).toBeEnabled();
  });

  it('keeps Continue closed when the world check fails', async () => {
    vi.mocked(toursApi.getWorlds).mockRejectedValue(new Error('Unavailable'));
    renderPage();
    await reachUploadStep();
    await waitFor(() => expect(toursApi.getWorlds).toHaveBeenCalled());
    expect(screen.queryByRole('button', { name: 'Continue to Editor' })).toBeNull();
  });

  it('does not create scenes for invalid files and does not continue with zero scenes', async () => {
    renderPage();
    await reachUploadStep();

    const input = document.querySelector<HTMLInputElement>('input[type="file"]');
    expect(input).not.toBeNull();

    // accept= filters the picker; change() matches a drop of a rejected file.
    fireEvent.change(input!, {
      target: { files: [new File(['notes'], 'notes.txt', { type: 'text/plain' })] },
    });

    expect(await screen.findByText(/1 file skipped/)).toBeInTheDocument();
    expect(toursApi.createScenesFromUploads).not.toHaveBeenCalled();
    expect(uploadTourFile).not.toHaveBeenCalled();
    expect(screen.queryByRole('button', { name: 'Continue to Editor' })).not.toBeInTheDocument();
  });

  it('keeps the selected source through retries and unlocks it for the next batch', async () => {
    vi.mocked(toursApi.createScenesFromUploads).mockRejectedValueOnce(Error('Interrupted'));
    renderPage();
    await reachUploadStep();
    const source = screen.getByRole('combobox', { name: /Panorama source/ });
    await userEvent.selectOptions(source, 'phone_stitch');
    const input = document.querySelector<HTMLInputElement>('input[type="file"]')!;
    await userEvent.upload(input, pngFile('phone.png'));
    expect(source).toBeDisabled();
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Upload 1 file' }));
    const retry = await screen.findByRole('button', { name: 'Retry failed uploads' });
    expect(source).toBeDisabled();
    await userEvent.click(retry);
    await waitFor(() => expect(source).toBeEnabled());
    expect(vi.mocked(toursApi.createScenesFromUploads).mock.calls.map(([, rows]) => rows[0].provenance))
      .toEqual(['phone_stitch', 'phone_stitch']);
    await userEvent.selectOptions(source, 'camera_360');
    await userEvent.upload(input, pngFile('camera.png'));
    expect(source).toBeDisabled();
    expect(screen.getByRole('checkbox')).not.toBeChecked();
  });

  it('creates a scene for a valid panorama and then allows Continue to Editor', async () => {
    renderPage();
    await reachUploadStep();

    const input = document.querySelector<HTMLInputElement>('input[type="file"]');
    const tooLarge = pngFile('bedroom.png');
    Object.defineProperty(tooLarge, 'size', { value: 201 * 1024 * 1024 });
    await userEvent.upload(input!, [pngFile('living-room.png'), tooLarge]);

    expect(screen.getByRole('button', { name: 'Upload 2 files' })).toBeDisabled();
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Upload 2 files' }));
    expect(await screen.findByText(/File size exceeds/)).toBeVisible();

    await waitFor(() => {
      expect(uploadTourFile).toHaveBeenCalled();
      expect(toursApi.createScenesFromUploads).toHaveBeenCalledWith(
        'tour-new',
        [
          {
            original_key: 'private/living.png',
            provenance: 'camera_360',
            title: 'living-room',
          },
        ],
        expect.any(AbortSignal)
      );
    });

    await userEvent.click(await screen.findByRole('button', { name: 'Edit Info' }));
    vi.mocked(toursApi.updateTour).mockResolvedValueOnce(createdTour);
    await userEvent.click(screen.getByRole('button', { name: 'Save & Return to Upload' }));
    await userEvent.click(await screen.findByRole('button', { name: 'Continue to Editor' }));
    expect(navigateMock).toHaveBeenCalledWith('/tours/tour-new/edit');
  });

  it('rejects oversized images and does not create scenes', async () => {
    renderPage();
    await reachUploadStep();

    const huge = new File(['x'], 'huge.jpg', { type: 'image/jpeg' });
    Object.defineProperty(huge, 'size', { value: 201 * 1024 * 1024 });

    const input = document.querySelector<HTMLInputElement>('input[type="file"]');
    await userEvent.upload(input!, huge);
    await userEvent.click(screen.getByRole('checkbox'));
    await userEvent.click(screen.getByRole('button', { name: 'Upload 1 file' }));

    expect(await screen.findByText(/File size exceeds/)).toBeInTheDocument();
    expect(toursApi.createScenesFromUploads).not.toHaveBeenCalled();
    expect(screen.queryByRole('button', { name: 'Continue to Editor' })).not.toBeInTheDocument();
  });

  it('does not treat an empty upload list as a successful tour', async () => {
    renderPage();
    await reachUploadStep();

    expect(screen.queryByRole('button', { name: 'Continue to Editor' })).not.toBeInTheDocument();
    expect(screen.getByTestId('upload-continue-hint')).toBeInTheDocument();
  });

  it('creates the tour as a draft: the body carries no status', async () => {
    renderPage();
    await reachUploadStep();

    expect(toursApi.createTour).toHaveBeenCalledTimes(1);
    const [body] = vi.mocked(toursApi.createTour).mock.calls[0];
    expect(body).not.toHaveProperty('status');
    expect(body).toMatchObject({ title: 'Manual Draft', visibility: 'private' });
  });

  it('keeps the draft if linking the listing fails', async () => {
    vi.mocked(toursApi.setTourProperty).mockRejectedValueOnce(Error('link failed'));
    renderPage('/tours/create?property_id=42');
    await reachUploadStep();
    expect(toursApi.setTourProperty).toHaveBeenCalledWith('tour-new', 42);
    expect(toursApi.createTour).toHaveBeenCalledTimes(1);
  });
});

describe('TourCreatePage capture card', () => {
  beforeEach(() => {
    navigateMock.mockReset();
  });

  it('opens the handoff page with no property when the URL has no property_id', async () => {
    renderPage('/tours/create');

    await userEvent.click(screen.getByRole('button', { name: 'Capture with the app' }));

    expect(navigateMock).toHaveBeenCalledTimes(1);
    expect(navigateMock).toHaveBeenCalledWith(ROUTES.TOUR_CAPTURE);
  });

  it('forwards a valid property_id to the handoff page', async () => {
    renderPage('/tours/create?property_id=42');

    await userEvent.click(screen.getByRole('button', { name: 'Capture with the app' }));

    expect(navigateMock).toHaveBeenCalledTimes(1);
    expect(navigateMock).toHaveBeenCalledWith('/tours/capture?property_id=42');
  });

  it('drops property_id=new, because new means no property', async () => {
    renderPage('/tours/create?property_id=new');

    await userEvent.click(screen.getByRole('button', { name: 'Capture with the app' }));

    expect(navigateMock).toHaveBeenCalledTimes(1);
    expect(navigateMock).toHaveBeenCalledWith(ROUTES.TOUR_CAPTURE);
  });
});
