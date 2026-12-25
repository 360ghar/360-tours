import * as fc from 'fast-check';
import { describe, it, expect, vi, beforeEach } from 'vitest';

const toursApiMock = vi.hoisted(() => ({
  createFloorPlan: vi.fn(),
  updateFloorPlan: vi.fn(),
  deleteFloorPlan: vi.fn(),
}));
vi.mock('@/api', () => ({ toursApi: toursApiMock }));

import {
  floorPlanValidationError,
  isNewFloorPlan,
  newFloorPlanId,
  syncFloorPlans,
  toDraft,
  type FloorPlanDraft,
} from '@/lib/floorPlanSync';
import { makeFloorPlan } from '@/test/fixtures';

const signal = new AbortController().signal;
const stored = [
  makeFloorPlan({
    id: 'fp-1',
    name: 'Ground',
    floor_number: 1,
    markers: [{ scene_id: 's1', x: 10, y: 20 }],
  }),
  makeFloorPlan({ id: 'fp-2', name: 'First', floor_number: 2 }),
];

describe('syncFloorPlans: the floor_plans table is the only source', () => {
  beforeEach(() => {
    Object.values(toursApiMock).forEach(fn => fn.mockReset().mockResolvedValue(undefined));
  });

  it('deletes the removed plan, creates the new one and updates only the changed keys', async () => {
    const drafts: FloorPlanDraft[] = [
      { ...toDraft(stored[0]), name: 'Ground floor' }, // renamed
      {
        id: newFloorPlanId(),
        name: 'Roof',
        image_url: 'https://cdn/roof.png',
        floor_number: 3,
        markers: [],
      },
    ]; // fp-2 is gone

    await syncFloorPlans('tour-1', stored, drafts, signal);

    expect(toursApiMock.deleteFloorPlan).toHaveBeenCalledWith('tour-1', 'fp-2', signal);
    expect(toursApiMock.createFloorPlan).toHaveBeenCalledWith(
      'tour-1',
      {
        name: 'Roof',
        image_url: 'https://cdn/roof.png',
        floor_number: 3,
        markers: [],
      },
      signal
    );
    // Only `name` changed: the PUT carries that key and nothing else.
    expect(toursApiMock.updateFloorPlan).toHaveBeenCalledWith(
      'tour-1',
      'fp-1',
      {
        name: 'Ground floor',
      },
      signal
    );
  });

  it('sends no request for a plan that did not change', async () => {
    await syncFloorPlans('tour-1', stored, stored.map(toDraft), signal);

    expect(toursApiMock.deleteFloorPlan).not.toHaveBeenCalled();
    expect(toursApiMock.createFloorPlan).not.toHaveBeenCalled();
    expect(toursApiMock.updateFloorPlan).not.toHaveBeenCalled();
  });

  it('sends the markers when they change, with scene_id, x, y and label only', async () => {
    const draft = toDraft(stored[0]);
    await syncFloorPlans(
      'tour-1',
      [stored[0]],
      [
        {
          ...draft,
          markers: [...draft.markers, { scene_id: 's2', x: 50, y: 60, label: 'Kitchen' }],
        },
      ],
      signal
    );

    expect(toursApiMock.updateFloorPlan).toHaveBeenCalledWith(
      'tour-1',
      'fp-1',
      {
        markers: [
          { scene_id: 's1', x: 10, y: 20 },
          { scene_id: 's2', x: 50, y: 60, label: 'Kitchen' },
        ],
      },
      signal
    );
  });

  it.each([
    ['deleteFloorPlan', 0, 0],
    ['createFloorPlan', 1, 0],
    ['updateFloorPlan', 1, 1],
  ] as const)(
    'stops after %s even when the request resolves after an account change',
    async (operation, creates, updates) => {
      const owner = new AbortController();
      toursApiMock[operation].mockImplementationOnce(async () => owner.abort());
      const draft = toDraft(stored[0]);
      const edits = [
        { ...draft, id: newFloorPlanId() },
        { ...draft, name: 'Renamed' },
        { ...draft, id: newFloorPlanId() },
      ];

      await expect(syncFloorPlans('tour-1', stored, edits, owner.signal)).rejects.toMatchObject({
        name: 'AbortError',
      });
      expect(toursApiMock.deleteFloorPlan).toHaveBeenCalledTimes(1);
      expect(toursApiMock.createFloorPlan).toHaveBeenCalledTimes(creates);
      expect(toursApiMock.updateFloorPlan).toHaveBeenCalledTimes(updates);
    }
  );

  it('never starts a write for a signed-out account', async () => {
    const owner = new AbortController();
    owner.abort();
    await expect(syncFloorPlans('tour-1', stored, [], owner.signal)).rejects.toMatchObject({
      name: 'AbortError',
    });
    expect(toursApiMock.deleteFloorPlan).not.toHaveBeenCalled();
  });

  it('stops at the first failure', async () => {
    toursApiMock.deleteFloorPlan.mockRejectedValue(new Error('boom'));

    await expect(syncFloorPlans('tour-1', stored, [toDraft(stored[0])], signal)).rejects.toThrow(
      'boom'
    );
    expect(toursApiMock.createFloorPlan).not.toHaveBeenCalled();
  });
});

describe('floorPlanValidationError', () => {
  const ok: FloorPlanDraft = toDraft(stored[0]);

  it('accepts a valid plan', () => {
    expect(floorPlanValidationError([ok])).toBeNull();
  });

  it('rejects what the server rejects with a 422', () => {
    expect(floorPlanValidationError([{ ...ok, name: ' ' }])).toMatch(/name/i);
    expect(floorPlanValidationError([{ ...ok, name: 'x'.repeat(256) }])).toMatch(/255/);
    expect(floorPlanValidationError([{ ...ok, image_url: '' }])).toMatch(/Upload an image/);
    expect(floorPlanValidationError([{ ...ok, image_url: 'u'.repeat(513) }])).toMatch(/512/);
    expect(floorPlanValidationError([{ ...ok, floor_number: 0 }])).toMatch(/1 or more/);
  });

  it('marks a plan with a temporary id as new', () => {
    expect(isNewFloorPlan({ id: newFloorPlanId() })).toBe(true);
    expect(isNewFloorPlan({ id: 'fp-1' })).toBe(false);
  });
});

it('leaves the server with exactly the edited list, whatever was edited', async () => {
  const fields = {
    name: fc.constantFrom('Ground', 'First', 'Roof '),
    image_url: fc.constantFrom('a.png', 'b.png'),
    floor_number: fc.integer({ min: 0, max: 3 }),
    markers: fc.array(
      fc.record(
        { scene_id: fc.constantFrom('s1', 's2'), x: fc.nat(3), y: fc.nat(3), label: fc.constant('Hall') },
        { requiredKeys: ['scene_id', 'x', 'y'] }
      ),
      { maxLength: 2 }
    ),
  };
  const before = fc.uniqueArray(
    fc.record({ id: fc.constantFrom('fp-1', 'fp-2', 'fp-3'), ...fields }),
    { selector: plan => plan.id }
  );
  const after = fc.uniqueArray(
    fc.record({ id: fc.constantFrom('fp-1', 'fp-2', 'fp-3', 'new-floor-plan-1'), ...fields }),
    { selector: plan => plan.id }
  );
  await fc.assert(
    fc.asyncProperty(before, after, async (rows, edited) => {
      const known = edited.filter(d => isNewFloorPlan(d) || rows.some(row => row.id === d.id));
      const server = new Map<string, object>(rows.map(row => [row.id, { ...row }]));
      toursApiMock.deleteFloorPlan.mockImplementation(async (_tour, id) => server.delete(id));
      toursApiMock.createFloorPlan.mockImplementation(async (_tour, body) =>
        server.set('new-floor-plan-1', { id: 'new-floor-plan-1', ...body })
      );
      toursApiMock.updateFloorPlan.mockImplementation(async (_tour, id, body) =>
        server.set(id, { ...server.get(id), ...body })
      );
      await syncFloorPlans('tour-1', rows.map(row => makeFloorPlan(row)), known, signal);
      expect(server).toEqual(
        new Map(
          known.map(draft => {
            const same = rows.find(row => row.id === draft.id)?.name === draft.name;
            return [draft.id, { ...draft, name: same ? draft.name : draft.name.trim() }];
          })
        )
      );
    })
  );
});
