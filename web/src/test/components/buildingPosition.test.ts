import { describe, it, expect } from 'vitest';
import { buildingDistance } from '@/components/features/viewer/buildingView';
import { Group, Box3, Vector3 } from 'three';
import {
  storey,
  placedRooms,
  buildingPosition,
  localPoint,
} from '@/components/features/viewer/buildingPosition';
import type { PublicTour } from '@/types';
const shell = {
  version: 1,
  source: 'owner',
  floor: 2,
  base_m: 7,
  level_m: 3.5,
  height_m: 14,
  footprint: [
    [-4, -4],
    [4, -4],
    [4, 4],
    [-4, 4],
  ],
};
const anchor = { lat: 0, lng: 0 };
const site = storey(shell)!;
const location = { latitude: 0, longitude: 0, heading_deg: 0 };
const plan: NonNullable<PublicTour['plan_models']>[number] = {
  verified: true,
  floor_index: 0,
  north_deg: null,
  rooms: [
    {
      id: 'a',
      polygon: [
        [0, 0],
        [2, 0],
        [2, 4],
        [0, 4],
      ],
    },
  ],
  walls: [{ a: [0, 0], b: [2, 0] }],
};
const world: NonNullable<PublicTour['worlds']>[number] = {
  kind: 'massing',
  format: 'glb',
  id: 'tower',
  tour_id: 'tour',
  status: 'ready',
  provenance: 'map_data',
  geo_anchor: anchor,
  url: 'https://example.invalid/world.glb',
  created_at: '',
  updated_at: '',
};
describe('building context', () => {
  it('centres the metric floor on the pin, using the plan north before the heading fallback', () => {
    const result = placedRooms(site, anchor, [plan], location)!;
    expect(result.rooms[0]).toEqual([
      [-1, 2],
      [1, 2],
      [1, -2],
      [-1, -2],
    ]);
    const rotated = placedRooms(site, anchor, [{ ...plan, north_deg: 270 }], {
      ...location,
      longitude: 1 / 111320,
    })!;
    expect(rotated.rooms[0][0][0]).toBeCloseTo(-1);
    expect(rotated.rooms[0][0][1]).toBeCloseTo(-1);
    expect(localPoint(anchor, 1 / 111320, 0)).toEqual([0, -1]);
  });
  it('withholds ambiguous, unconfirmed, out-of-bounds and unlocated placements', () => {
    for (const plans of [
      [{ ...plan, verified: false }],
      [plan, { ...plan, floor_index: 3 }],
      [{ ...plan, floor_index: 3 }],
    ]) {
      expect(placedRooms(site, anchor, plans, location)).toBeUndefined();
    }
    expect(placedRooms(site, anchor, [plan], null)).toBeUndefined();
    expect(placedRooms(site, anchor, [plan], { ...location, heading_deg: null })).toBeUndefined();
    expect(
      placedRooms(site, anchor, [plan], { ...location, longitude: 4 / 111320 })
    ).toBeUndefined();
    const cut = storey({
      ...shell,
      footprint: [
        [-4, -4],
        [4, -4],
        [4, 4],
        [0.2, 4],
        [0.2, 0],
        [-0.2, 0],
        [-0.2, 4],
        [-4, 4],
      ],
    })!;
    expect(placedRooms(cut, anchor, [plan], location)).toBeUndefined();
  });
  it('rejects a route across the vertices of a concave boundary or a duplicate floor', () => {
    const notched = storey({
      ...shell,
      footprint: [
        [-5, -5],
        [5, -5],
        [5, 5],
        [2, 5],
        [2, 1],
        [1, 0],
        [-1, 0],
        [-2, 1],
        [-2, 5],
        [-5, 5],
      ],
    })!;
    const unit: typeof plan = {
      ...plan,
      floor_index: 2,
      rooms: [
        {
          id: 'x',
          polygon: [
            [-4, -1],
            [4, -1],
            [4, 1],
            [-4, 1],
          ],
        },
      ],
    };
    expect(placedRooms(notched, anchor, [unit], location)).toBeUndefined();
    expect(
      placedRooms(
        site,
        anchor,
        [
          { ...plan, floor_index: 2 },
          { ...plan, floor_index: 2 },
        ],
        location
      )
    ).toBeUndefined();
    expect(
      storey({
        ...shell,
        footprint: [
          [0, 0],
          [1, 1],
          [2, 2],
        ],
      })
    ).toBeUndefined();
    expect(localPoint({ lat: 85.0001, lng: 0 }, 85, 0)).toBeUndefined();
    expect(placedRooms(site, anchor, [plan], { ...location, heading_deg: 721 })).toBeUndefined();
  });
  it('rejects malformed GLB metadata and remote pins', () => {
    for (const extra of [
      undefined,
      {},
      { ...shell, base_m: 5 },
      { ...shell, height_m: 3 },
      { ...shell, level_m: NaN },
      {
        ...shell,
        footprint: [
          [0, 0],
          [1, 2],
          [NaN, 0],
        ],
      },
    ]) {
      expect(storey(extra)).toBeUndefined();
    }
    expect(localPoint(anchor, 0, 1)).toBeUndefined();
  });
  it('builds the unit at the true selected height, keeps a unique nearby drone pin and ignores other tours', () => {
    const root = new Group();
    root.userData.tours360Building = shell;
    const exterior = {
      ...world,
      kind: 'exterior' as const,
      id: 'drone',
      geo_anchor: { lat: 0, lng: 10 / 111320 },
    };
    const placement = buildingPosition(root, world, {
      location,
      worlds: [world, exterior, { ...exterior, tour_id: 'other' }],
      plan_models: [plan],
    })!;
    expect(placement.unit).toBe(0);
    expect(placement.exterior).toBe('drone');
    expect(placement.box.max.y).toBe(14);
    expect(placement.box.max.x).toBeCloseTo(10);
    const actual = new Box3().setFromObject(root.children[0].children[0]);
    expect(actual.min.y).toBeCloseTo(7.04);
    expect(actual.max.y).toBeLessThan(10.5);
    expect(
      buildingPosition(root, { ...world, provenance: 'uploaded' }, { location })
    ).toBeUndefined();
  });
});

it('frames the full tower and pin in either screen orientation', () => {
  const box = new Box3(new Vector3(-8, 0, -11), new Vector3(11, 21, 7));
  const radius = box.getSize(new Vector3()).length() / 2;
  for (const aspect of [375 / 608, 1, 1152 / 668]) {
    const distance = buildingDistance(box, aspect, 55);
    const visibleAngle = Math.atan(Math.tan((55 * Math.PI) / 360) * Math.min(aspect, 1));
    expect(Math.asin(radius / distance)).toBeLessThan(visibleAngle);
  }
});
