import { useUIStore } from '@/stores';
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { createMemoryRouter, RouterProvider } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { TourEditPage } from '@/pages/tours/TourEditPage';
import { aiApi, toursApi } from '@/api';
import { useTourEditorStore } from '@/stores/tourEditorStore';
import { DEFAULT_TOUR_SETTINGS } from '@/constants';
import { accountSignal, purgeAccountStorage } from '@/lib/accountStorage';
import { makeFloorPlan, makeHotspot, makeScene, makeTourWithScenes } from '@/test/fixtures';
import type { Scene, TourWithScenes } from '@/types';

vi.mock('@/api', () => ({
  toursApi: {
    getTour: vi.fn(),
    getScenes: vi.fn(),
    getFloorPlans: vi.fn(),
    generateFloorPlan: vi.fn(),
    createFloorPlan: vi.fn(),
    updateFloorPlan: vi.fn(),
    deleteFloorPlan: vi.fn(),
    updateTour: vi.fn(),
    setTourProperty: vi.fn(),
    publishTour: vi.fn(),
    unpublishTour: vi.fn(),
    duplicateTour: vi.fn(),
    deleteTour: vi.fn(),
    createHotspot: vi.fn(),
    updateHotspot: vi.fn(),
    deleteHotspot: vi.fn(),
    updateHotspotPosition: vi.fn(),
    updateScene: vi.fn(),
    deleteScene: vi.fn(),
    reorderScenes: vi.fn(),
  },
  uploadApi: { uploadFile: vi.fn() },
  propertiesApi: { getMyProperties: vi.fn(async () => [{ id: 7, title: 'My property' }]) },
  aiApi: { getOpenTourJobs: vi.fn(async () => []), requestSpatialGeneration: vi.fn() },
}));

vi.mock('@/components/features/PanoramaViewer', () => ({
  PanoramaViewer: ({
    onHotspotDrag,
  }: {
    onHotspotDrag: (id: string, p: { yaw: number; pitch: number }) => void;
  }) => (
    <div data-testid="panorama-viewer" onClick={() => onHotspotDrag('h', { yaw: 12, pitch: 3 })} />
  ),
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

function renderEditor() {
  const queryClient = new QueryClient({
    defaultOptions: { queries: { retry: false, gcTime: 0 }, mutations: { retry: false } },
  });

  const router = createMemoryRouter([{ path: '/tours/:id/edit', element: <TourEditPage /> }], {
    initialEntries: ['/tours/tour-1/edit'],
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <RouterProvider router={router} />
    </QueryClientProvider>
  );
}

describe('TourEditPage Preview', () => {
  const openSpy = vi.fn();

  beforeEach(() => {
    openSpy.mockReset();
    vi.stubGlobal('open', openSpy);
    useTourEditorStore.getState().reset();
    vi.mocked(toursApi.getTour).mockReset().mockResolvedValue(draftTour);
    vi.mocked(toursApi.getScenes).mockReset().mockResolvedValue([scene]);
    vi.mocked(toursApi.getFloorPlans).mockReset().mockResolvedValue([]);
    vi.mocked(toursApi.updateTour).mockReset();
    vi.mocked(toursApi.publishTour).mockReset();
  });

  afterEach(() => {
    vi.unstubAllGlobals();
    useTourEditorStore.getState().reset();
  });

  it('replaces an estimate after a drag without requiring a fresh read', async () => {
    const estimate = makeHotspot({ id: 'h', auto_source: 'geometry' });
    const moved = makeHotspot({ id: 'h', auto_source: 'manual', position: { yaw: 12, pitch: 3 } });
    vi.mocked(toursApi.getScenes).mockResolvedValue([{ ...scene, hotspots: [estimate] }]);
    vi.mocked(toursApi.updateHotspotPosition).mockResolvedValue(moved);
    renderEditor();
    const first = () => useTourEditorStore.getState().currentTour?.scenes?.[0]?.hotspots?.[0];
    await waitFor(() => expect(first()).toEqual(estimate));
    await userEvent.click(screen.getByTestId('panorama-viewer'));
    await waitFor(() => expect(first()).toEqual(moved));
  });

  it('opens the authenticated owner view for a draft, not the public /view route', async () => {
    renderEditor();

    await screen.findByTestId('toolbar');
    await userEvent.click(screen.getByRole('button', { name: 'Preview' }));

    await waitFor(() => {
      expect(openSpy).toHaveBeenCalled();
    });
    expect(openSpy).toHaveBeenCalledWith('/tours/tour-1', '_blank');
    expect(openSpy.mock.calls[0][0]).not.toContain('/view/');
  });
});

describe('TourEditPage save and publish contract', () => {
  beforeEach(() => {
    vi.stubGlobal('open', vi.fn());
    useTourEditorStore.getState().reset();
    vi.mocked(toursApi.getTour).mockReset().mockResolvedValue(draftTour);
    vi.mocked(toursApi.getScenes).mockReset().mockResolvedValue([scene]);
    vi.mocked(toursApi.getFloorPlans).mockReset().mockResolvedValue([]);
    vi.mocked(toursApi.updateTour).mockReset().mockResolvedValue(draftTour);
    vi.mocked(toursApi.publishTour)
      .mockReset()
      .mockResolvedValue({ ...draftTour, status: 'published' });
  });

  afterEach(() => {
    vi.unstubAllGlobals();
    useTourEditorStore.getState().reset();
  });

  it('saves with PATCH fields only: no status, no is_featured', async () => {
    renderEditor();
    await screen.findByTestId('toolbar');
    await waitFor(() => expect(useTourEditorStore.getState().currentTour?.id).toBe('tour-1'));

    act(() => {
      useTourEditorStore.getState().updateTourDraft({ title: 'Renamed Tour' });
    });
    await userEvent.click(screen.getByTestId('save-button'));

    await waitFor(() => expect(toursApi.updateTour).toHaveBeenCalledTimes(1));
    const [tourId, body] = vi.mocked(toursApi.updateTour).mock.calls[0];
    expect(tourId).toBe('tour-1');
    expect(body).toMatchObject({ title: 'Renamed Tour', visibility: 'private' });
    expect(body).not.toHaveProperty('status');
    expect(body).not.toHaveProperty('is_featured');
    // Floor plans are not part of the settings payload: they live in their own table.
    expect(body.settings).not.toHaveProperty('floor_plans');
  });

  it('withholds sharing and embed controls from a flagged published tour', async () => {
    vi.mocked(toursApi.getTour).mockResolvedValue({
      ...draftTour,
      status: 'published',
      visibility: 'public',
      moderation_status: 'flagged',
    });
    renderEditor();
    await screen.findByTestId('toolbar');
    await waitFor(() =>
      expect(useTourEditorStore.getState().currentTour?.status).toBe('published')
    );
    expect(screen.queryByTestId('share-button')).toBeNull();
    await userEvent.click(screen.getByRole('button', { name: 'More tour actions' }));
    expect(await screen.findByRole('menuitem', { name: 'Branding' })).toBeInTheDocument();
    expect(screen.queryByRole('menuitem', { name: /share/i })).toBeNull();
  });
  it('publishes two ready rooms without a second spatial job', async () => {
    vi.mocked(toursApi.getScenes).mockResolvedValue([scene, makeScene({ id: 'second' })]);
    renderEditor();
    await screen.findByTestId('toolbar');
    await waitFor(() => expect(useTourEditorStore.getState().currentTour?.id).toBe('tour-1'));

    await userEvent.click(await screen.findByTestId('publish-button'));

    await waitFor(() => expect(toursApi.publishTour).toHaveBeenCalledWith('tour-1'));
    expect(toursApi.updateTour).not.toHaveBeenCalled();
    expect(aiApi.requestSpatialGeneration).not.toHaveBeenCalled();
  });

  it('allows a ready world without an image', async () => {
    vi.mocked(toursApi.getScenes).mockResolvedValue([{ ...scene, image_url: '' }]);
    vi.mocked(toursApi.getTour).mockResolvedValue({
      ...draftTour,
      worlds: [{ status: 'ready' } as NonNullable<TourWithScenes['worlds']>[number]],
    });
    renderEditor();
    await waitFor(() => expect(screen.getByTestId('publish-button')).toBeEnabled());
    expect(screen.queryByTestId('panorama-viewer')).toBeNull();
    await userEvent.click(screen.getByTestId('publish-button'));
    expect(aiApi.requestSpatialGeneration).not.toHaveBeenCalled();
  });

  it('blocks publishing when every photo is pending', async () => {
    vi.mocked(toursApi.getScenes).mockResolvedValue([{ ...scene, image_url: '' }]);
    renderEditor();
    expect(await screen.findByText('No scenes are ready yet.')).toBeInTheDocument();
    expect(screen.getByTestId('publish-button')).toBeDisabled();
    expect(screen.queryByTestId('panorama-viewer')).toBeNull();
  });
  it('retries only the property PUT after settings were already saved', async () => {
    vi.mocked(toursApi.setTourProperty)
      .mockRejectedValueOnce({
        response: { data: { error: { code: 'PROPERTY_OWNERSHIP_REQUIRED' } } },
      })
      .mockRejectedValueOnce({ response: { data: { error: { code: 'PROPERTY_NOT_FOUND' } } } })
      .mockResolvedValue({ tour_id: 'tour-1', property_id: 7 });
    renderEditor();
    await userEvent.click(await screen.findByRole('button', { name: 'Settings' }));
    await userEvent.type(await screen.findByLabelText('Title'), ' changed');
    await userEvent.click(screen.getByRole('combobox', { name: 'Link to property' }));
    await userEvent.click(await screen.findByRole('option', { name: 'My property' }));
    await userEvent.click(screen.getByRole('button', { name: 'Save Changes' }));
    await waitFor(() => expect(toursApi.setTourProperty).toHaveBeenCalledWith('tour-1', 7));
    expect(vi.mocked(toursApi.updateTour).mock.calls[0][1]).not.toHaveProperty('property_id');
    expect(useUIStore.getState().toasts.at(-1)?.message).toBe(
      'You can link a tour only to a property that you own.'
    );
    await userEvent.click(screen.getByRole('button', { name: 'Save Changes' }));
    await waitFor(() =>
      expect(useUIStore.getState().toasts.at(-1)?.message).toBe('That property was not found.')
    );
    await userEvent.click(screen.getByRole('button', { name: 'Save Changes' }));
    await waitFor(() => expect(useTourEditorStore.getState().currentTour?.property_id).toEqual(7));
    expect(toursApi.updateTour).toHaveBeenCalledTimes(1);
  }, 20000);

  it('unlinks a property without sending an unrelated PATCH', async () => {
    vi.mocked(toursApi.getTour).mockResolvedValue({ ...draftTour, property_id: 7 });
    vi.mocked(toursApi.setTourProperty)
      .mockReset()
      .mockResolvedValue({ tour_id: 'tour-1', property_id: null });
    renderEditor();
    await waitFor(() => expect(useTourEditorStore.getState().currentTour?.property_id).toBe(7));
    await userEvent.click(screen.getByRole('button', { name: 'Settings' }));
    await userEvent.click(await screen.findByRole('combobox', { name: 'Link to property' }));
    await userEvent.click(await screen.findByRole('option', { name: 'Unlinked' }));
    await userEvent.click(screen.getByRole('button', { name: 'Save Changes' }));
    await waitFor(() => expect(toursApi.setTourProperty).toHaveBeenCalledWith('tour-1', null));
    expect(toursApi.updateTour).not.toHaveBeenCalled();
  }, 20000);
  it('reads floor plans from the floor-plan routes', async () => {
    renderEditor();
    await screen.findByTestId('toolbar');

    await waitFor(() =>
      expect(toursApi.getFloorPlans).toHaveBeenCalledWith('tour-1', expect.any(AbortSignal))
    );
    const signal = vi.mocked(toursApi.getFloorPlans).mock.calls[0][1];
    act(() => purgeAccountStorage());
    expect(signal.aborted).toBe(true);
  });

  it.each(['resolve', 'reject'])(
    'drops an in-flight generation on account change (%s)',
    async outcome => {
      const owner = accountSignal();
      let finish!: () => void;
      vi.mocked(toursApi.generateFloorPlan)
        .mockReset()
        .mockImplementation(
          () =>
            new Promise((resolve, reject) => {
              finish = () =>
                outcome === 'resolve' ? resolve(makeFloorPlan()) : reject(new Error('Old account'));
            })
        );
      useUIStore.getState().clearToasts();
      renderEditor();
      await userEvent.click(await screen.findByRole('button', { name: 'More tour actions' }));
      await userEvent.click(await screen.findByRole('menuitem', { name: 'Floor Plans' }));
      await userEvent.click(await screen.findByTestId('generate-floor-plan'));
      expect(toursApi.generateFloorPlan).toHaveBeenCalledWith('tour-1', owner);
      expect(screen.getByRole('button', { name: 'Save Floor Plans' })).toBeDisabled();
      act(() => purgeAccountStorage());
      expect(owner.aborted).toBe(true);
      await act(async () => finish());
      expect(toursApi.getFloorPlans).toHaveBeenCalledTimes(1);
      expect(useUIStore.getState().toasts).toHaveLength(0);
      expect(screen.getByTestId('generate-floor-plan')).toBeEnabled();
      await userEvent.click(screen.getByRole('button', { name: 'Cancel' }));
      await waitFor(() => expect(screen.queryByTestId('floor-plan-editor')).toBeNull());
      await userEvent.click(screen.getByRole('button', { name: 'More tour actions' }));
      expect(await screen.findByRole('menuitem', { name: 'Floor Plans' })).toBeVisible();
      await userEvent.keyboard('{Escape}');
    }
  );

  it('discards a late save without refreshing the next account or closing its editor', async () => {
    const owner = accountSignal();
    const plan = makeFloorPlan();
    vi.mocked(toursApi.getFloorPlans).mockResolvedValue([plan]);
    let finish!: () => void;
    vi.mocked(toursApi.updateFloorPlan)
      .mockReset()
      .mockImplementation(
        () =>
          new Promise(resolve => {
            finish = () => resolve(plan);
          })
      );
    useUIStore.getState().clearToasts();
    renderEditor();
    await userEvent.click(await screen.findByRole('button', { name: 'More tour actions' }));
    await userEvent.click(await screen.findByRole('menuitem', { name: 'Floor Plans' }));
    await userEvent.type(await screen.findByDisplayValue(plan.name), ' East');
    await userEvent.click(screen.getByRole('button', { name: 'Save Floor Plans' }));
    expect(toursApi.updateFloorPlan).toHaveBeenCalledWith(
      'tour-1',
      plan.id,
      { name: plan.name + ' East' },
      owner
    );
    act(() => purgeAccountStorage());
    expect(owner.aborted).toBe(true);
    await act(async () => finish());
    expect(toursApi.getFloorPlans).toHaveBeenCalledTimes(1);
    expect(toursApi.getTour).toHaveBeenCalledTimes(1);
    expect(useUIStore.getState().toasts).toHaveLength(0);
    expect(screen.getByRole('button', { name: 'Save Floor Plans' })).toBeEnabled();
    expect(screen.queryByDisplayValue(plan.name + ' East')).toBeNull();
    await userEvent.click(screen.getByRole('button', { name: 'Cancel' }));
  });
});
