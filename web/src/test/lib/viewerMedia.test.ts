import { describe, it, expect } from 'vitest';
import {
  releasedRoom,
  tilePanorama,
  measurementPoint,
  distance,
  sceneLabel,
} from '@/lib/viewerMedia';
import { makePublicScene } from '../fixtures';
const tiles = {
  base_url: 'https://example.test/r/tiles',
  format: 'jpg' as const,
  tile_size: 512,
  levels: [
    { width: 1024, cols: 2, rows: 1 },
    { width: 2048, cols: 4, rows: 2 },
  ],
};
describe('released media', () => {
  it('keeps exact release paths, level order and bounds', () => {
    const pano = tilePanorama(
      makePublicScene({ assets: { tiles, web: { url: 'web', width: 4096, height: 2048 } } })
    );
    expect(pano?.baseUrl).toBe('web');
    expect(pano?.tileUrl(3, 1, 1)).toBe(tiles.base_url + '/1/3_1.jpg');
    expect(pano?.tileUrl(2, 0, 0)).toBeNull();
    expect(pano?.tileUrl(0, -1, 1)).toBeNull();
    expect(
      tilePanorama(
        makePublicScene({ assets: { tiles: { ...tiles, levels: [...tiles.levels].reverse() } } })
      )
    ).toBeNull();
    expect(
      tilePanorama(
        makePublicScene({
          assets: { tiles: { ...tiles, base_url: 'https://example.test?token=a' } },
        })
      )
    ).toBeNull();
  });
  it('preserves 16-bit millimetres and excludes masked, missing and out-of-crop samples', () => {
    const depth = { width: 4, height: 1, data: new Uint16Array([65535, 0, 3000, 4000]) };
    const point = (yaw: number) => measurementPoint(depth, { yaw, pitch: 0 });
    expect(point(-90)).toBeNull();
    expect(point(180)?.z).toBeCloseTo(-65.535);
    expect(distance(point(0)!, point(90)!)).toBeCloseTo(5);
    expect(
      measurementPoint({ ...depth, mask: new Uint8Array([0, 0, 255, 0]) }, { yaw: 0, pitch: 0 })
    ).toBeNull();
    expect(
      measurementPoint(
        depth,
        { yaw: 100, pitch: 0 },
        {
          yaw_min_deg: -60,
          yaw_max_deg: 60,
          pitch_min_deg: -30,
          pitch_max_deg: 30,
          estimated: false,
        }
      )
    ).toBeNull();
  });
  it('requires explicit evidence and never hides a synthetic source', () => {
    expect(sceneLabel({ provenance: 'phone_stitch' })).toBeNull();
    expect(sceneLabel({ provenance: 'phone_stitch', verified_capture: true })).toBe(
      'Verified capture'
    );
    expect(sceneLabel({ provenance: 'ai_edited', verified_capture: true })).toBe('AI edited');
    expect(sceneLabel({ provenance: 'rendered_from_plan' })).toMatch(/artist/);
  });
});

it('allows only alternate media from this room’s current release gateway', () => {
  const base = 'https://example.com/api/v1/public/tours/tour-1/media/g/';
  const good = {
    key: 's',
    label: 'Staged',
    provenance: 'ai_edited' as const,
    url: base + 'a'.repeat(32),
  };
  const room = makePublicScene({
    image_url: base + 'b'.repeat(32),
    assets: {
      variants: [
        good,
        ...[
          'https://other.com/f.jpg',
          good.url.replace('/g/', '/retired/'),
          base + '../original',
          good.url + '?private=1',
        ].map(url => ({ ...good, url })),
      ],
    },
  });
  expect(releasedRoom(room, 'tour-1', 'g').assets?.variants).toEqual([good]);
  expect(releasedRoom(room, 'wrong', 'g').assets?.variants).toEqual([]);
  expect(releasedRoom(room, 'tour-1').assets?.variants).toEqual([]);
});
