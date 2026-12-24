import { beforeEach, it, vi, expect } from 'vitest';
import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter, useLocation } from 'react-router-dom';
import { makePlanModel, makeTour, makeTourWithScenes } from '@/test/fixtures';
import { toursApi } from '@/api/tours';
import { apiClient } from '@/api/client';
import { unitCopy } from '@/lib/unitCopy';
import { at, length, type Pair } from '@/lib/walkthroughDoors';
import { purgeAccountStorage, writeAccountItem } from '@/lib/accountStorage';
import { CloneUnit } from '@/components/features/CloneUnit';
vi.mock('@/api/tours', () => ({
  toursApi: { getPlanModel: vi.fn(), createTour: vi.fn(), getTour: vi.fn() },
}));
vi.mock('@/api/client', () => ({ apiClient: { put: vi.fn() } }));
vi.mock('@/stores', () => ({ useAuthStore: () => 37 }));
beforeEach(() => {
  vi.resetAllMocks();
  purgeAccountStorage();
});
it('copies confirmed geometry only, then reconciles an ambiguous PUT without repeating either write', async () => {
  const model = makePlanModel({ verified: true, floor_plan_id: 'private' });
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(model)
    .mockResolvedValueOnce(null)
    .mockResolvedValueOnce(makePlanModel({ tour_id: 'new' }));
  vi.mocked(toursApi.createTour).mockResolvedValueOnce(makeTour({ id: 'new' }));
  vi.mocked(apiClient.put).mockRejectedValueOnce(Error('timeout'));
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <CloneUnit tour="source" />
      </MemoryRouter>
    </QueryClientProvider>
  );
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  await userEvent.type(screen.getByLabelText('New unit title'), 'Unit 102');
  await userEvent.click(screen.getByRole('button', { name: 'Create private unit' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('timeout');
  expect(toursApi.createTour).toHaveBeenCalledWith(
    { title: 'Unit 102', visibility: 'private', source_mode: 'floor_plan' },
    expect.any(String)
  );
  expect(apiClient.put).toHaveBeenCalledWith(
    '/tours/new/plan-model',
    { plan: model.plan, source: model.source, floor_index: 0, expected_updated_at: null },
    expect.any(Object)
  );
  await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
  await waitFor(() => expect(toursApi.getPlanModel).toHaveBeenCalledTimes(3));
  expect(toursApi.createTour).toHaveBeenCalledTimes(1);
  expect(apiClient.put).toHaveBeenCalledTimes(1);
  expect(toursApi.getTour).not.toHaveBeenCalled();
  expect(sessionStorage.length).toBe(0);
});

const original = makePlanModel({
  verified: true,
  source: 'roomplan',
  floor_plan_id: 'private',
  plan: {
    schema: 'tours360.plan-model/1',
    units: 'm',
    ceiling_height_m: 2.9,
    north_deg: 17,
    declared_carpet_area_m2: 64,
    rooms: [
      {
        id: 'living',
        name: 'Living room',
        room_type: 'living_room',
        polygon: [
          [-3, 1],
          [3, 1],
          [3, 8],
          [-3, 8],
          [-3, 1],
        ],
        area_m2: 42,
      },
      {
        id: 'study',
        name: 'Study',
        room_type: 'study',
        polygon: [
          [3, 1],
          [7, 1],
          [7, 5],
          [3, 8],
        ],
        area_m2: 22,
      },
    ],
    walls: [
      { id: 'front', a: [-3, 1], b: [7, 1], thickness_m: 0.1 },
      { id: 'right', a: [7, 1], b: [7, 5], thickness_m: 0.1 },
      { id: 'diagonal', a: [7, 5], b: [3, 8], thickness_m: 0.1 },
      { id: 'back', a: [3, 8], b: [-3, 8], thickness_m: 0.1 },
      { id: 'left', a: [-3, 8], b: [-3, 1], thickness_m: 0.1 },
      { id: 'partition', a: [3, 8], b: [3, 1], thickness_m: 0.1 },
    ],
    openings: [
      { id: 'door', wall_id: 'partition', kind: 'door', offset_m: 3.5, width_m: 1, height_m: 2.1 },
      {
        id: 'window',
        wall_id: 'diagonal',
        kind: 'window',
        offset_m: 0.35,
        width_m: 1.5,
        height_m: 1.2,
        sill_m: 0.9,
      },
      { id: 'passage', wall_id: 'front', kind: 'opening', offset_m: 1.1, width_m: 0.9 },
    ],
    furniture: [
      {
        id: 'a',
        room_id: 'living',
        kind: 'sofa',
        x: -1.5,
        z: 4,
        width_m: 2,
        depth_m: 0.9,
        height_m: 1,
        yaw_deg: 30,
      },
      {
        id: 'b',
        room_id: 'study',
        kind: 'chair',
        x: 5,
        z: 3,
        width_m: 0.6,
        depth_m: 0.6,
        height_m: 0.9,
        yaw_deg: 270,
      },
    ],
  },
});
function area(p: Pair[]) {
  return (
    p.reduce((a, [x, z], i) => {
      const [u, v] = p[(i + 1) % p.length];
      return a + x * v - u * z;
    }, 0) / 2
  );
}
it('mirrors around the whole floor, preserving ids, winding, offset endpoints and the original', () => {
  const before = JSON.stringify(original);
  const { plan } = unitCopy(original, true);
  expect(plan.north_deg).toBe(343);
  expect(plan.furniture).toMatchObject([
    { id: 'a', room_id: 'living', x: 5.5, z: 4, yaw_deg: 330 },
    { id: 'b', room_id: 'study', x: -1, z: 3, yaw_deg: 90 },
  ]);
  expect(plan.rooms!.map(r => [r.id, area(r.polygon)])).toEqual([
    ['living', 42],
    ['study', 22],
  ]);
  expect(plan.rooms![0].polygon[0]).toEqual(plan.rooms![0].polygon.at(-1));
  expect(plan.openings).toEqual(original.plan.openings);
  for (const op of plan.openings!) {
    const source = original.plan.walls!.find(w => w.id === op.wall_id)!;
    const dest = plan.walls!.find(w => w.id === op.wall_id)!;
    for (const d of [op.offset_m, op.offset_m + op.width_m]) {
      const [x, z] = at(source, d / length(source));
      const [u, v] = at(dest, d / length(dest));
      expect(u).toBeCloseTo(4 - x, 10);
      expect(v).toBeCloseTo(z, 10);
    }
  }
  expect(JSON.stringify(original)).toBe(before);
  expect(unitCopy({ ...original, plan }, true).plan).toEqual(original.plan);
  expect(unitCopy(original, false).plan).toEqual(original.plan);
});
it.each([
  [993.07, 1000],
  [-1000, -993.07],
])('keeps floor bounds %s … %s m exact in JSON', (left, right) => {
  const model = makePlanModel({
    verified: true,
    plan: {
      schema: 'tours360.plan-model/1',
      units: 'm',
      walls: [{ id: 'edge', a: [left, 0], b: [right, 0], thickness_m: 0.1 }],
      rooms: [
        {
          id: 'room',
          polygon: [
            [left, 0],
            [right, 0],
            [right, 3],
            [left, 3],
          ],
        },
      ],
    },
  });
  const copy = JSON.parse(JSON.stringify(unitCopy(model, true)));
  expect(copy.plan.walls[0]).toMatchObject({ a: [right, 0], b: [left, 0] });
  expect(copy.plan.rooms[0].polygon).toEqual([
    [right, 3],
    [left, 3],
    [left, 0],
    [right, 0],
  ]);
});

it('keeps absent north and empty or automatic furnishing distinct, and rejects unsupported sources', () => {
  for (const furniture of [null, [], undefined]) {
    const model = { ...original, plan: { ...original.plan, north_deg: null, furniture } };
    expect(unitCopy(model, true).plan.furniture).toEqual(furniture);
    expect(unitCopy(model, true).plan.north_deg).toBeNull();
  }
  expect(() => unitCopy({ ...original, verified: false }, true)).toThrow(/Confirm/);
  expect(() => unitCopy(makePlanModel({ verified: true }), true)).toThrow(/width/);
});

function Page() {
  return <span data-testid="location">{useLocation().pathname}</span>;
}
function show() {
  return render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter>
        <Page />
        <CloneUnit tour="source" />
      </MemoryRouter>
    </QueryClientProvider>
  );
}
async function start() {
  const app = show();
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  await userEvent.type(screen.getByLabelText('New unit title'), 'Unit 203');
  const mirror = screen.getByRole('checkbox', { name: /Mirror left and right/ });
  expect(mirror).not.toBeChecked();
  await userEvent.click(mirror);
  await userEvent.click(screen.getByRole('button', { name: 'Create private unit' }));
  return app;
}
async function interruptedCopy() {
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(original)
    .mockRejectedValueOnce(Error('interrupted'))
    .mockResolvedValueOnce(null);
  vi.mocked(toursApi.createTour).mockResolvedValueOnce(makeTour({ id: 'new' }));
  await start();
  expect(await screen.findByRole('alert')).toHaveTextContent('interrupted');
  expect(screen.getByRole('link')).toHaveAttribute('href', '/tours/new');
}
it.each([
  [{ ...original, verified: false }, /Confirm the first floor/],
  [{ ...original, updated_at: '2026-12-15T00:00:00Z' }, /original plan changed/],
] as const)(
  'rechecks the source before retrying a write on this page (%#)',
  async (source, message) => {
    await interruptedCopy();
    vi.mocked(toursApi.getPlanModel).mockResolvedValueOnce(source);
    await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
    expect(await screen.findByRole('alert')).toHaveTextContent(message);
    expect(toursApi.getPlanModel).toHaveBeenLastCalledWith('source', 0);
    expect(toursApi.createTour).toHaveBeenCalledTimes(1);
    expect(apiClient.put).not.toHaveBeenCalled();
  }
);

it.each([
  { id: 'new', visibility: 'unlisted' },
  { id: 'new', status: 'archived' },
  { id: 'different' },
] as const)(
  'rejects a changed destination before retrying a write on this page (%#)',
  async changes => {
    await interruptedCopy();
    vi.mocked(toursApi.getPlanModel).mockResolvedValueOnce(original);
    vi.mocked(toursApi.getTour).mockResolvedValueOnce(makeTourWithScenes(changes));
    await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
    expect(await screen.findByRole('alert')).toHaveTextContent(/no longer a private draft/);
    expect(toursApi.getTour).toHaveBeenCalledWith('new');
    expect(toursApi.createTour).toHaveBeenCalledTimes(1);
    expect(apiClient.put).not.toHaveBeenCalled();
  }
);

it('writes the same mirror choice to a rechecked empty private draft exactly once', async () => {
  await interruptedCopy();
  vi.mocked(toursApi.getPlanModel).mockResolvedValueOnce(original);
  vi.mocked(toursApi.getTour).mockResolvedValueOnce(makeTourWithScenes({ id: 'new' }));
  await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
  await waitFor(() => expect(screen.getByTestId('location')).toHaveTextContent('/tours/new'));
  expect(vi.mocked(toursApi.getPlanModel).mock.calls).toEqual([
    ['source', 0],
    ['new', 0],
    ['new', 0],
    ['source', 0],
  ]);
  expect(toursApi.getTour).toHaveBeenCalledWith('new');
  expect(toursApi.createTour).toHaveBeenCalledTimes(1);
  expect(apiClient.put).toHaveBeenCalledTimes(1);
  expect(apiClient.put).toHaveBeenCalledWith(
    '/tours/new/plan-model',
    unitCopy(original, true),
    expect.any(Object)
  );
  expect(sessionStorage.length).toBe(0);
});

it('resumes the same mirror choice and request key after losing a create response and reloading the tab', async () => {
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(original)
    .mockResolvedValueOnce(original)
    .mockResolvedValueOnce(null);
  vi.mocked(toursApi.createTour)
    .mockRejectedValueOnce(Error('lost response'))
    .mockResolvedValueOnce(makeTour({ id: 'new' }));
  const app = await start();
  expect(await screen.findByRole('alert')).toHaveTextContent('lost response');
  const first = vi.mocked(toursApi.createTour).mock.calls[0];
  expect(sessionStorage.getItem(sessionStorage.key(0)!)).not.toMatch(/private|living|study|chair/);
  app.unmount();
  // Simulate a fresh JS context in the same tab. Only the session receipt survives.
  const saved = sessionStorage.getItem(sessionStorage.key(0)!)!;
  purgeAccountStorage();
  writeAccountItem('aiPendingJob', 37, saved, 'unit-copy:source');
  show();
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  expect(screen.getByLabelText('New unit title')).toHaveValue('Unit 203');
  expect(screen.queryByRole('status')).toBeNull();
  expect(screen.getByRole('checkbox')).toBeChecked();
  expect(screen.getByRole('checkbox')).toBeDisabled();
  await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
  await waitFor(() => expect(apiClient.put).toHaveBeenCalledTimes(1));
  expect(vi.mocked(toursApi.createTour).mock.calls[1]).toEqual(first);
  expect(apiClient.put).toHaveBeenCalledWith(
    '/tours/new/plan-model',
    unitCopy(original, true),
    expect.any(Object)
  );
  expect(JSON.stringify(vi.mocked(apiClient.put).mock.calls[0][1])).not.toMatch(
    /private|tour_id|floor_plan_id|verified/
  );
  expect(sessionStorage.length).toBe(0);
});
it('never repeats creation against a different plan after a reload', async () => {
  vi.mocked(toursApi.getPlanModel)
    .mockResolvedValueOnce(original)
    .mockResolvedValueOnce({ ...original, updated_at: '2026-12-15T00:00:00Z' });
  vi.mocked(toursApi.createTour).mockRejectedValueOnce(Error('lost response'));
  const app = await start();
  await screen.findByRole('alert');
  app.unmount();
  show();
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
  expect(await screen.findByRole('alert')).toHaveTextContent('original plan changed');
  expect(toursApi.createTour).toHaveBeenCalledTimes(1);
  expect(apiClient.put).not.toHaveBeenCalled();
});
it('blocks a damaged saved retry and lets the owner clear it explicitly', async () => {
  writeAccountItem('aiPendingJob', 37, '{}', 'unit-copy:source');
  show();
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  expect(screen.getByRole('alert')).toHaveTextContent(/unreadable/);
  expect(screen.getByRole('button', { name: 'Create private unit' })).toBeDisabled();
  await userEvent.click(screen.getByRole('button', { name: /Forget retry/ }));
  expect(screen.getByRole('button', { name: 'Create private unit' })).toBeEnabled();
  expect(toursApi.createTour).not.toHaveBeenCalled();
});

it('rejects a changed destination, resets the mirror choice on forget and avoids concurrent creates', async () => {
  vi.mocked(toursApi.getPlanModel).mockResolvedValue(original);
  vi.mocked(toursApi.createTour).mockResolvedValue(makeTour({ id: 'new', visibility: 'public' }));
  show();
  await userEvent.click(screen.getByText('Create another unit from this layout'));
  await userEvent.type(screen.getByLabelText('New unit title'), 'Unit 203');
  await userEvent.click(screen.getByRole('checkbox'));
  const form = screen.getByRole('button', { name: 'Create private unit' }).closest('form')!;
  fireEvent.submit(form);
  fireEvent.submit(form);
  expect(await screen.findByRole('alert')).toHaveTextContent(/no longer a private draft/);
  expect(toursApi.createTour).toHaveBeenCalledTimes(1);
  expect(apiClient.put).not.toHaveBeenCalled();
  await userEvent.click(screen.getByRole('button', { name: /Forget retry/ }));
  expect(screen.getByRole('checkbox')).not.toBeChecked();
  expect(screen.getByLabelText('New unit title')).toHaveValue('');
  expect(sessionStorage.length).toBe(0);
});

it.each(['getItem', 'setItem'] as const)(
  'uses an in-memory retry when storage %s is denied',
  async method => {
    vi.mocked(toursApi.getPlanModel)
      .mockResolvedValueOnce(original)
      .mockResolvedValueOnce(original)
      .mockResolvedValueOnce(null);
    vi.mocked(toursApi.createTour)
      .mockRejectedValueOnce(Error('lost response'))
      .mockResolvedValueOnce(makeTour({ id: 'new' }));
    const blocked = vi.spyOn(sessionStorage, method).mockImplementation(() => {
      throw Error('Storage is unavailable');
    });
    try {
      const app = await start();
      expect(await screen.findByRole('alert')).toHaveTextContent('lost response');
      expect(screen.getByRole('status')).toHaveTextContent(/before reloading or closing/);
      const first = vi.mocked(toursApi.createTour).mock.calls[0];
      app.unmount();
      show();
      await userEvent.click(screen.getByText('Create another unit from this layout'));
      await userEvent.click(screen.getByRole('button', { name: 'Resume unit copy' }));
      await waitFor(() => expect(screen.getByTestId('location')).toHaveTextContent('/tours/new'));
      expect(vi.mocked(toursApi.createTour).mock.calls[1]).toEqual(first);
      expect(apiClient.put).toHaveBeenCalledTimes(1);
    } finally {
      blocked.mockRestore();
    }
  }
);
it('prevents a late PUT response from redirecting after an account change', async () => {
  vi.mocked(toursApi.getPlanModel).mockResolvedValueOnce(original).mockResolvedValueOnce(null);
  vi.mocked(toursApi.createTour).mockResolvedValueOnce(makeTour({ id: 'new' }));
  let finish!: () => void;
  vi.mocked(apiClient.put).mockImplementationOnce(
    () =>
      new Promise(resolve => {
        finish = () => resolve({});
      })
  );
  await start();
  await waitFor(() => expect(apiClient.put).toHaveBeenCalledTimes(1));
  await act(async () => {
    purgeAccountStorage();
    finish();
  });
  expect(vi.mocked(apiClient.put).mock.calls[0][2]!.signal!.aborted).toBe(true);
  expect(screen.getByTestId('location')).toHaveTextContent(/^\/$/);
  expect(sessionStorage.length).toBe(0);
});
