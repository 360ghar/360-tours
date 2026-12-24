import { useAuthStore } from '@/stores';
import { makeUser } from '../fixtures';
import { beforeEach, it, vi, expect } from 'vitest';
import { render, screen, fireEvent, waitFor } from '../test-utils';
import { makePlanModel, makeScene, makeTourLocation } from '../fixtures';
import { toursApi, aiApi } from '@/api';
import { ScenePositionEditor } from '@/components/features/ScenePositionEditor';
vi.mock('@/api', () => ({
  toursApi: {
    getTourLocation: vi.fn(),
    getScenes: vi.fn(),
    getPlanModel: vi.fn(),
    confirmPlanModel: vi.fn(),
    confirmScenePositions: vi.fn(),
    putScenePositions: vi.fn(),
    updateTourLocation: vi.fn(),
  },
  aiApi: { assembleTour: vi.fn() },
}));
vi.mock('@/components/features/ai/AIJobStatus', () => ({ AIJobStatus: () => null }));
beforeEach(() => {
  vi.clearAllMocks();
  useAuthStore.setState({ user: makeUser() });
  vi.mocked(toursApi.getTourLocation).mockResolvedValue(makeTourLocation());
  vi.mocked(toursApi.getPlanModel).mockResolvedValue(makePlanModel());
});
const room = makeScene({
  heading_deg: 45,
  floor_index: 0,
  position_m: { x: 1, y: 1.4, z: 2, estimated: true },
});
function show(scene = room) {
  vi.mocked(toursApi.getScenes).mockResolvedValue([scene]);
  render(
    <ScenePositionEditor
      open
      onOpenChange={vi.fn()}
      scenes={[scene, makeScene({ id: 'hidden', title: 'Hidden', image_url: '' })]}
      tourId="t"
    />
  );
}
it('saves one moved room in metres and excludes unfinished scenes', async () => {
  show();
  const marker = await screen.findByRole('button', { name: /Scene 1, x 1 m, z 2 m, estimated/ });
  expect(screen.queryByText('Hidden')).toBeNull();
  fireEvent.keyDown(marker, { key: 'ArrowRight' });
  fireEvent.keyDown(marker, { key: 'ArrowUp', shiftKey: true });
  expect(toursApi.putScenePositions).not.toHaveBeenCalled();
  expect(screen.getByRole('button', { name: 'Confirm all' })).toBeDisabled();
  fireEvent.click(screen.getByRole('button', { name: 'Save positions' }));
  await waitFor(() =>
    expect(toursApi.putScenePositions).toHaveBeenCalledWith('t', {
      items: [{ scene_id: 'scene-1', x: 1.1, y: 1.4, z: 2.5 }],
      recompute_hotspots: true,
    })
  );
});
it('confirms estimates separately and sends only the corrected heading', async () => {
  show();
  fireEvent.click(await screen.findByRole('button', { name: 'Confirm plan' }));
  await waitFor(() =>
    expect(toursApi.confirmPlanModel).toHaveBeenCalledWith(
      't',
      0,
      makePlanModel().updated_at,
      expect.any(String)
    )
  );
  await waitFor(() => expect(screen.getByRole('button', { name: 'Confirm all' })).toBeEnabled());
  fireEvent.click(screen.getByRole('button', { name: 'Confirm all' }));
  await waitFor(() => expect(toursApi.confirmScenePositions).toHaveBeenCalledWith('t', [room.id]));
  await waitFor(() =>
    expect(screen.getByRole('button', { name: 'Turn north right 5°' })).toBeEnabled()
  );
  fireEvent.click(screen.getByRole('button', { name: 'Turn north right 5°' }));
  fireEvent.click(screen.getByRole('button', { name: 'Save north' }));
  await waitFor(() =>
    expect(toursApi.updateTourLocation).toHaveBeenCalledWith('t', { heading_deg: 15 })
  );
});
it('requires both coordinates and keeps the heading out of pin edits', async () => {
  show();
  const lat = await screen.findByLabelText('Latitude');
  await waitFor(() => expect(lat).toHaveValue(28.46));
  fireEvent.change(lat, { target: { value: '90.5' } });
  expect(screen.getByRole('button', { name: 'Save map pin' })).toBeDisabled();
  fireEvent.change(lat, { target: { value: '28.5' } });
  fireEvent.click(screen.getByRole('button', { name: 'Save map pin' }));
  await waitFor(() =>
    expect(toursApi.updateTourLocation).toHaveBeenCalledWith('t', {
      latitude: 28.5,
      longitude: 77.03,
    })
  );
});
it('only skips pending photos after an explicit choice', async () => {
  vi.mocked(aiApi.assembleTour)
    .mockRejectedValueOnce({
      response: { data: { error: { code: 'SCENES_PROCESSING', message: 'Still processing' } } },
    })
    .mockRejectedValueOnce({
      response: { data: { error: { code: 'QUOTA_EXCEEDED', message: 'Insufficient credits' } } },
    });
  show(makeScene());
  fireEvent.click(await screen.findByRole('button', { name: /Estimate with AI/ }));
  fireEvent.click(await screen.findByRole('button', { name: 'Skip them and continue' }));
  expect(await screen.findByText('Insufficient credits')).toBeVisible();
  expect(aiApi.assembleTour).toHaveBeenLastCalledWith(
    't',
    expect.objectContaining({ skip_processing_scenes: true }),
    expect.any(String)
  );
});
it('never confirms hidden room estimates', async () => {
  vi.mocked(toursApi.getScenes).mockResolvedValue([room, { ...room, id: 'hidden', image_url: '' }]);
  render(
    <ScenePositionEditor
      open
      onOpenChange={vi.fn()}
      scenes={[room, { ...room, id: 'hidden', image_url: '' }]}
      tourId="t"
    />
  );
  await waitFor(() => expect(screen.getByRole('button', { name: 'Confirm all' })).toBeEnabled());
  fireEvent.click(screen.getByRole('button', { name: 'Confirm all' }));
  await waitFor(() => expect(toursApi.confirmScenePositions).toHaveBeenCalledWith('t', [room.id]));
});
it('blocks out-of-range coordinates and does not confirm a reverted edit', async () => {
  show();
  const field = await screen.findByLabelText('x (m)');
  fireEvent.change(field, { target: { value: 1001 } });
  expect(screen.getByRole('button', { name: 'Save positions' })).toBeDisabled();
  fireEvent.change(field, { target: { value: 1 } });
  expect(screen.getByRole('button', { name: 'Save positions' })).toBeDisabled();
});

it('requires fresh review of changed plan geometry and never retries confirmation automatically', async () => {
  const replacement = makePlanModel({
    updated_at: '2026-05-01T17:26:00.123456Z',
    plan: {
      ...makePlanModel().plan,
      rooms: [
        {
          id: 'r',
          name: 'New kitchen',
          polygon: [
            [0, 0],
            [2, 0],
            [0, 3],
          ],
        },
      ],
    },
  });
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(makePlanModel())
    .mockResolvedValue(replacement);
  vi.mocked(toursApi.confirmPlanModel).mockRejectedValueOnce({
    response: {
      status: 409,
      data: { error: { code: 'PLAN_MODEL_CHANGED', message: 'Review the updated plan.' } },
    },
  });
  show();
  fireEvent.click(await screen.findByRole('button', { name: 'Confirm plan' }));
  expect(await screen.findByText('New kitchen')).toBeVisible();
  expect(await screen.findByText('Review the updated plan.')).toBeVisible();
  expect(toursApi.confirmPlanModel).toHaveBeenCalledTimes(1);
  fireEvent.click(screen.getByRole('button', { name: 'Confirm plan' }));
  await waitFor(() =>
    expect(toursApi.confirmPlanModel).toHaveBeenLastCalledWith(
      't',
      0,
      replacement.updated_at,
      expect.any(String)
    )
  );
  const calls = vi.mocked(toursApi.confirmPlanModel).mock.calls;
  expect(calls[0][3]).not.toBe(calls[1][3]);
});
it('disables cached geometry after a failed refresh and while a retry is pending', async () => {
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(makePlanModel())
    .mockRejectedValueOnce(new Error('offline'));
  show();
  const confirm = await screen.findByRole('button', { name: 'Confirm plan' });
  fireEvent.click(confirm);
  const retry = await screen.findByRole('button', { name: 'Retry' });
  expect(confirm).toBeDisabled();
  expect(screen.getByRole('button', { name: 'Confirm all' })).toBeDisabled();
  let complete!: (plan: ReturnType<typeof makePlanModel>) => void;
  vi.mocked(toursApi.getPlanModel).mockReturnValueOnce(
    new Promise(resolve => {
      complete = resolve;
    })
  );
  fireEvent.click(retry);
  await waitFor(() => expect(toursApi.getPlanModel).toHaveBeenCalledTimes(3));
  expect(confirm).toBeDisabled();
  complete(makePlanModel());
  await waitFor(() => expect(confirm).toBeEnabled());
});
