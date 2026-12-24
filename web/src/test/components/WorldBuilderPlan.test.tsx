import { beforeEach, it, expect, vi } from 'vitest';
import { act, fireEvent, render, screen, waitFor } from '../test-utils';
import { makeUser, makePlanModel } from '../fixtures';
import { useAuthStore } from '@/stores';
import { toursApi } from '@/api/tours';
import { parsePlan } from '@/lib/tourBuild';
import { uploadTourFile } from '@/lib/r2Upload';
import { WorldBuilder } from '@/components/features/WorldBuilder';
import { purgeAccountStorage } from '@/lib/accountStorage';
vi.mock('@/api/tours', () => ({ toursApi: { getPlanModel: vi.fn(), confirmPlanModel: vi.fn() } }));
vi.mock('@/lib/tourBuild', () => ({
  parsePlan: vi.fn(),
  currentBuild: () => null,
  planArea: () => 0,
}));
vi.mock('@/lib/r2Upload', () => ({
  uploadTourFile: vi.fn(),
  fileFingerprint: () => '',
  accountResumeStore: () => ({ clear: vi.fn() }),
}));
vi.mock('@/components/features/ai/AIJobStatus', () => ({ AIJobStatus: () => null }));
const plan = makePlanModel({ tour_id: 't' });
const latest = makePlanModel({
  tour_id: 't',
  plan: {
    ...plan.plan,
    rooms: [
      {
        id: 'living',
        polygon: [
          [0, 0],
          [3, 0],
          [3, 3],
          [0, 3],
        ],
      },
    ],
    walls: [{ id: 'wall', a: [0, 0], b: [3, 0], thickness_m: 0.14 }],
  },
  updated_at: '2026-07-01T00:00:00Z',
  verified: true,
});
const conflict = (code: string) => ({ response: { status: 409, data: { error: { code } } } });
beforeEach(() => {
  vi.resetAllMocks();
  purgeAccountStorage();
  useAuthStore.setState({ user: makeUser() });
  vi.mocked(toursApi.getPlanModel).mockResolvedValue(null);
  vi.mocked(uploadTourFile).mockImplementation(async (_tour, file, opts) => ({
    key: 'input/' + file.name,
    kind: opts.kind,
    size_bytes: file.size,
    content_type: opts.contentType,
  }));
});
function show() {
  return render(<WorldBuilder mode="floor_plan" tour="t" onDone={vi.fn()} />);
}
async function pick(name: string) {
  const input = await screen.findByLabelText(/Floor drawing/);
  await waitFor(() => expect(input).toBeEnabled());
  fireEvent.change(input, { target: { files: [new File(['abc'], name, { type: 'image/png' })] } });
}
async function submit(label = 'Read plan') {
  const button = await screen.findByRole('button', { name: label });
  const check = screen.getByRole('checkbox');
  if (!(check as HTMLInputElement).checked) fireEvent.click(check);
  await waitFor(() => expect(button).toBeEnabled());
  await act(async () => {
    fireEvent.submit(button.closest('form')!);
  });
}
it('recovers a RoomPlan retry after a lost response and a running conflict and reads the latest revision', async () => {
  const parse = vi.mocked(parsePlan);
  parse
    .mockRejectedValueOnce(Error('lost'))
    .mockRejectedValueOnce(conflict('PLAN_PARSE_RUNNING'))
    .mockResolvedValueOnce(plan);
  show();
  await pick('floor.json');
  await submit();
  await screen.findByText('lost');
  await submit();
  await screen.findByText(/still running/i);
  vi.mocked(toursApi.getPlanModel).mockResolvedValue(latest);
  await submit('Check import');
  await screen.findByText(/Confirmed ·/);
  expect(parse.mock.calls[0][1]).toMatchObject({
    source: 'roomplan',
    input_key: 'input/floor.json',
  });
  const key = parse.mock.calls[0][2];
  expect(key).toEqual(expect.any(String));
  expect(parse.mock.calls.map(c => c[2])).toEqual([key, key, key]);
  expect(screen.getByRole('button', { name: 'Start build' })).toBeDisabled();
});
it('uses new drawing keys on changed area or file, preserves retries across reopening', async () => {
  const parse = vi.mocked(parsePlan).mockRejectedValue(Error('lost'));
  const ui = show();
  await pick('a.png');
  await submit();
  await screen.findByText('lost');
  ui.unmount();
  show();
  await pick('a.png');
  await submit();
  await screen.findByText('lost');
  fireEvent.change(screen.getByLabelText(/Declared carpet/), { target: { value: '45' } });
  await submit();
  await waitFor(() => expect(parse).toHaveBeenCalledTimes(3));
  await pick('b.png');
  await submit();
  await waitFor(() => expect(parse).toHaveBeenCalledTimes(4));
  const keys = parse.mock.calls.map(call => call[2]);
  expect(keys[0]).toBe(keys[1]);
  expect(new Set(keys).size).toBe(3);
});
it('retries confirmation without writing a stale response over newer geometry', async () => {
  const api = vi.mocked(toursApi.confirmPlanModel);
  vi.mocked(toursApi.getPlanModel).mockResolvedValue(plan);
  api.mockRejectedValueOnce(Error('offline')).mockResolvedValueOnce({ ...plan, verified: true });
  show();
  await submit('Confirm plan');
  await screen.findByText('offline');
  vi.mocked(toursApi.getPlanModel).mockResolvedValue({ ...latest, verified: false });
  await submit('Confirm plan');
  await waitFor(() => expect(toursApi.getPlanModel).toHaveBeenCalledTimes(2));
  expect(api.mock.calls[0][3]).toEqual(expect.any(String));
  expect(api.mock.calls[1]).toEqual(api.mock.calls[0]);
  expect(await screen.findByRole('button', { name: 'Confirm plan' })).toBeDisabled();
});
it('stops replacing and prompts for review on a stale revision', async () => {
  vi.mocked(toursApi.getPlanModel).mockResolvedValueOnce(plan).mockResolvedValue(latest);
  vi.mocked(parsePlan).mockRejectedValue(conflict('PLAN_MODEL_CHANGED'));
  show();
  fireEvent.click(await screen.findByRole('button', { name: 'Replace plan' }));
  await pick('a.png');
  await submit();
  await screen.findByText(/Confirmed ·/);
  expect(screen.queryByLabelText(/Floor drawing/)).toBeNull();
  expect(screen.getByRole('button', { name: 'Start build' })).toBeDisabled();
  expect(parsePlan).toHaveBeenCalledTimes(1);
});
it('does not refetch or publish a late parse reply after an account change', async () => {
  let finish!: (value: typeof plan) => void;
  vi.mocked(parsePlan).mockImplementationOnce(
    () =>
      new Promise(resolve => {
        finish = resolve;
      })
  );
  show();
  await pick('a.png');
  await submit();
  await waitFor(() => expect(parsePlan).toHaveBeenCalledOnce());
  purgeAccountStorage();
  await act(async () => {
    finish(plan);
  });
  await waitFor(() => expect(screen.getByRole('button', { name: 'Read plan' })).toBeEnabled());
  expect(toursApi.getPlanModel).toHaveBeenCalledTimes(1);
  expect(screen.queryByText(/Estimated ·/)).toBeNull();
});

it('allows minimap confirmation but requires a replacement before building a room-only estimate', async () => {
  const estimate = { ...latest, plan: { ...latest.plan, walls: [] } };
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce({ ...estimate, verified: false })
    .mockResolvedValue(estimate);
  vi.mocked(toursApi.confirmPlanModel).mockResolvedValue(estimate);
  show();
  await submit('Confirm plan');
  await screen.findByText(/Confirmed ·/);
  expect(screen.queryByRole('button', { name: 'Start build' })).toBeNull();
  expect(screen.queryByLabelText(/credit charges/)).toBeNull();
  expect(screen.getByText(/minimap.*walls/i)).toBeVisible();
  fireEvent.click(screen.getByRole('button', { name: 'Replace plan' }));
  expect(await screen.findByLabelText(/Floor drawing/)).toBeEnabled();
});
