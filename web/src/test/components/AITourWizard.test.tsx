import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { render, screen, userEvent, waitFor } from '../test-utils';
import { AITourWizard } from '@/components/features/ai/AITourWizard';
import { useAuthStore, useUIStore } from '@/stores';
import { accountSignal, purgeAccountStorage, readAccountItem, writeAccountItem } from '@/lib/accountStorage';
import { act, cleanup, fireEvent } from '@testing-library/react';
import { makeUser } from '@/test/fixtures';

const aiApiMock = vi.hoisted(() => ({
  assembleTour: vi.fn(),
  getOpenTourJobs: vi.fn(),
  getJobs: vi.fn(),
  getJobStatus: vi.fn(),
  cancelJob: vi.fn(),
}));

const generateFloorPlanMock = vi.hoisted(() => vi.fn());

// Keep the real result readers; replace only the network clients.
vi.mock('@/api', async importActual => {
  const actual = await importActual<typeof import('@/api')>();
  return {
    ...actual,
    aiApi: aiApiMock,
    toursApi: { ...actual.toursApi, generateFloorPlan: generateFloorPlanMock },
  };
});

vi.mock('@/hooks', async importActual => {
  const actual = await importActual<typeof import('@/hooks')>();
  return {
    ...actual,
    useAIJobWebSocket: () => ({ state: 'disconnected', isConnected: false }),
  };
});

const USER_ID = 5;
const TIME = '2024-01-01T00:00:00Z';

function job(status: 'processing' | 'completed' | 'failed' | 'cancelled', extra = {}) {
  return {
    id: 'job-1',
    job_type: 'generate_tour' as const,
    status,
    progress: status === 'completed' ? 100 : 40,
    tour_id: 'tour-1',
    scene_id: null,
    error_message: null,
    started_at: TIME,
    completed_at: null,
    created_at: TIME,
    updated_at: TIME,
    actual_duration: null,
    ...extra,
  };
}

/** `generate_tour` result: the keys the backend writes (see TourGenerationResult). */
const generatedResult = {
  tour_id: 'tour-1',
  tour: { id: 'tour-1', title: 'Lakeside Villa' },
  scenes: [
    {
      id: 's1',
      title: 'Living Room',
      description: 'Bright room',
      image_url: 'https://cdn/s1.jpg',
      thumbnail_url: null,
      hotspot_count: 2,
    },
    {
      id: 's2',
      title: 'Kitchen',
      description: null,
      image_url: 'https://cdn/s2.jpg',
      thumbnail_url: null,
      hotspot_count: 1,
    },
  ],
  generated: [],
  created_hotspots: ['h1', 'h2', 'h3'],
};

describe('AITourWizard job result', () => {
  beforeEach(() => {
    sessionStorage.clear();
    Object.values(aiApiMock).forEach(fn => fn.mockReset());
    generateFloorPlanMock.mockReset();
    useAuthStore.setState({ user: makeUser({ id: USER_ID }), isAuthenticated: true });
    useUIStore.setState({ toasts: [] });
    writeAccountItem('aiPendingJob', USER_ID, JSON.stringify({ jobId: 'job-1', tourId: 'tour-1' }));
  });

  afterEach(() => {
    cleanup();
    sessionStorage.clear();
    useAuthStore.setState({ user: null, isAuthenticated: false });
  });

  it('shows the generated tour and its scenes from the tour_id, tour and scenes keys, then hands over the tour id', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('completed'), result: generatedResult });
    const onComplete = vi.fn();

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={onComplete} />);

    expect(await screen.findByText('Tour Generated Successfully!')).toBeInTheDocument();
    expect(screen.getByText(/Created 2 scenes/)).toBeInTheDocument();
    expect(screen.getByText('Lakeside Villa')).toBeInTheDocument();
    expect(screen.getByText('Kitchen')).toBeInTheDocument();
    // The pending job is no longer pending.
    expect(readAccountItem('aiPendingJob', USER_ID)).toBeNull();

    await userEvent.click(screen.getByRole('button', { name: /open the editor/i }));
    expect(onComplete).toHaveBeenCalledWith('tour-1');
  });

  it('keeps a job for the next visit when its result arrives after the wizard closed', async () => {
    let finish!: (value: unknown) => void;
    aiApiMock.getJobStatus.mockReturnValueOnce(new Promise(resolve => (finish = resolve)));
    const props = { onOpenChange: vi.fn(), onComplete: vi.fn() };
    const { rerender } = render(<AITourWizard open {...props} />);
    await waitFor(() => expect(aiApiMock.getJobStatus).toHaveBeenCalled());
    rerender(<AITourWizard open={false} {...props} />);
    await act(async () => finish({ job: job('completed'), result: generatedResult }));
    expect(readAccountItem('aiPendingJob', USER_ID)).not.toBeNull();

    aiApiMock.getJobStatus.mockResolvedValue({ job: job('completed'), result: generatedResult });
    rerender(<AITourWizard open {...props} />);
    expect(await screen.findByText('Tour Generated Successfully!')).toBeInTheDocument();
  });

  it('shows the assembly report, including skipped rooms', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({
      job: job('completed'),
      result: {
        ...generatedResult,
        assembly: {
          scenes: 2,
          positions: { status: 'estimated' },
          hotspots: { source: 'geometry', created: 3 },
          plan_model: { status: 'written' },
          skipped_scenes: [{ scene_id: 's3', reason: 'failed' }],
        },
      },
    });
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    expect(await screen.findByText(/Check the positions in the editor/)).toBeInTheDocument();
    expect(screen.getByText(/3 hotspots.*geometry/)).toBeInTheDocument();
    expect(screen.getByText(/s3.*failed/)).toBeInTheDocument();
    expect(screen.getByText(/Estimated floor plan/)).toBeInTheDocument();
  });
  it('locks the chosen source until the last selected photo is removed', async () => {
    sessionStorage.clear();
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    const source = screen.getByRole('combobox', { name: /Panorama source/ });
    await userEvent.selectOptions(source, 'phone_stitch');
    const input = document.querySelector('input[type=file]')!;
    const photos = ['a.jpg', 'b.jpg'].map(name => new File(['abc'], name, { type: 'image/jpeg' }));
    fireEvent.change(input, { target: { files: photos } });
    expect(source).toBeDisabled();
    expect(source).toHaveValue('phone_stitch');
    await userEvent.click(screen.getAllByRole('button', { name: 'Remove' })[0]);
    expect(source).toBeDisabled();
    await userEvent.click(screen.getByRole('button', { name: 'Remove' }));
    expect(source).toBeEnabled();
    await userEvent.selectOptions(source, 'camera_360');
    expect(source).toHaveValue('camera_360');
  });

  it('requires new consent after adding a file or dropping a folder', async () => {
    sessionStorage.clear();
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    const input = document.querySelector('input[type=file]')!;
    const photo = (name: string) => new File(['abc'], name + '.jpg', { type: 'image/jpeg' });
    fireEvent.change(input, { target: { files: [photo('a')] } });
    await userEvent.click(screen.getByRole('checkbox'));
    fireEvent.change(input, { target: { files: [photo('b')] } });
    expect(screen.getByRole('checkbox')).not.toBeChecked();
    await userEvent.click(screen.getByRole('checkbox'));
    fireEvent.drop(screen.getByText(/Drag & drop/), { dataTransfer: { files: [photo('c')] } });
    await screen.findByText(/c.jpg/);
    expect(screen.getByRole('checkbox')).not.toBeChecked();
    expect(screen.getByRole('button', { name: 'Next' })).toBeDisabled();
  });

  it('offers the owner only jobs from this draft when an assembly response was lost', async () => {
    writeAccountItem(
      'aiPendingJob',
      USER_ID,
      JSON.stringify({ tourId: 'tour-1', key: 'lost', options: { plan: true }, cancel: true })
    );
    aiApiMock.getJobs.mockResolvedValue({
      items: [
        job('processing'),
        job('processing', { id: 'job-2', tour_id: 'other' }),
        job('processing', { id: 'job-3', job_type: 'pano_derive' }),
      ],
    });
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    expect(await screen.findByRole('button', { name: /Check job job-1/ })).toBeInTheDocument();
    expect(screen.queryByText(/job-2|job-3/)).not.toBeInTheDocument();
    expect(aiApiMock.assembleTour).not.toHaveBeenCalled();
    expect(aiApiMock.cancelJob).not.toHaveBeenCalled();
  });

  it('retries an interrupted assembly only on request, using the stored options and key', async () => {
    writeAccountItem(
      'aiPendingJob',
      USER_ID,
      JSON.stringify({ tourId: 'tour-1', key: 'lost', options: { plan: true } })
    );
    aiApiMock.assembleTour.mockResolvedValue({ job: job('processing') });
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('completed'), result: generatedResult });
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    const retry = await screen.findByRole('button', { name: 'Retry assembly' });
    expect(aiApiMock.assembleTour).not.toHaveBeenCalled();
    await userEvent.click(retry);
    expect(await screen.findByRole('button', { name: /open the editor/i })).toBeInTheDocument();
    expect(aiApiMock.assembleTour).toHaveBeenCalledWith('tour-1', { plan: true }, 'lost');
  });

  it('retries a cancellation after a reload and reconciles conflicts', async () => {
    writeAccountItem(
      'aiPendingJob',
      USER_ID,
      JSON.stringify({ jobId: 'job-1', tourId: 'tour-1', cancel: true })
    );
    aiApiMock.cancelJob.mockRejectedValue({ response: { status: 409 } });
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('cancelled') });
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    await waitFor(() => expect(aiApiMock.cancelJob).toHaveBeenCalledWith('job-1'));
    await waitFor(() => expect(readAccountItem('aiPendingJob', USER_ID)).toBeNull());
  });

  it('reports a completed job whose result has no tour_id or tour', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({
      job: job('completed'),
      result: { scenes: [] },
    });

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);

    expect(await screen.findByText(/finished without usable results/i)).toBeInTheDocument();
    expect(screen.queryByText('Tour Generated Successfully!')).not.toBeInTheDocument();
  });

  it('ends a cancelled job: the generated union has cancelled, and the user sees it', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('cancelled'), result: null });

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);

    expect(await screen.findByText('Processing was cancelled')).toBeInTheDocument();
    await waitFor(() => expect(readAccountItem('aiPendingJob', USER_ID)).toBeNull());
  });

  it('shows the error message of a failed job', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({
      job: job('failed', { error_message: 'Vision service is down' }),
      result: null,
    });

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);

    expect(await screen.findByText('Vision service is down')).toBeInTheDocument();
  });

  it('reports the linking quality of a spatial run before the user completes', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({
      job: job('completed'),
      result: {
        ...generatedResult,
        spatial_summary: {
          scene_count: 2,
          link_count: 1,
          warnings: ['Kitchen has no doorway link'],
        },
      },
    });

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);

    expect(await screen.findByText('Room Connections')).toBeInTheDocument();
    expect(screen.getByText(/1 link across 2 rooms/)).toBeInTheDocument();
    expect(screen.getByText('Kitchen has no doorway link')).toBeInTheDocument();
  });

  it('sketches a floor plan for the generated tour from the review step', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('completed'), result: generatedResult });
    generateFloorPlanMock.mockResolvedValue({ id: 'plan-1' });

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);

    await userEvent.click(await screen.findByRole('button', { name: /sketch plan/i }));

    await waitFor(() =>
      expect(generateFloorPlanMock).toHaveBeenCalledWith('tour-1', accountSignal())
    );
    expect(await screen.findByText('Added')).toBeInTheDocument();
    // The wizard stays open so the user can read the result before completing.
    expect(screen.getByRole('button', { name: /open the editor/i })).toBeInTheDocument();
  });

  it('drops the review and its pending sketch before the auth store reports the next user', async () => {
    const owner = accountSignal();
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('completed'), result: generatedResult });
    let finish!: () => void;
    generateFloorPlanMock.mockImplementation(
      () =>
        new Promise<void>(resolve => {
          finish = resolve;
        })
    );
    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);
    await userEvent.click(await screen.findByRole('button', { name: /sketch plan/i }));
    expect(generateFloorPlanMock).toHaveBeenCalledWith('tour-1', owner);

    act(() => purgeAccountStorage());
    expect(owner.aborted).toBe(true);
    expect(screen.queryByText('Lakeside Villa')).toBeNull();
    expect(screen.queryByRole('button', { name: /open the editor/i })).toBeNull();
    expect(screen.queryByRole('button', { name: /sketch plan/i })).toBeNull();
    act(() => useAuthStore.setState({ user: makeUser({ id: USER_ID + 1 }) }));
    await act(async () => finish());
    expect(screen.queryByText('Added')).toBeNull();
    expect(useUIStore.getState().toasts).toHaveLength(0);
  });

  it('keeps the review step usable when the plan cannot be sketched', async () => {
    aiApiMock.getJobStatus.mockResolvedValue({ job: job('completed'), result: generatedResult });
    generateFloorPlanMock.mockRejectedValue(new Error('No analyzed rooms yet'));

    render(<AITourWizard open onOpenChange={vi.fn()} onComplete={vi.fn()} />);

    await userEvent.click(await screen.findByRole('button', { name: /sketch plan/i }));

    await waitFor(() =>
      expect(useUIStore.getState().toasts.at(-1)).toMatchObject({
        type: 'error',
        message: 'No analyzed rooms yet',
      })
    );
    // The action is offered again rather than being left in a loading state.
    expect(screen.queryByText('Added')).not.toBeInTheDocument();
    expect(screen.getByRole('button', { name: /sketch plan/i })).toBeEnabled();
  });
});
