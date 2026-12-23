import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { ImageLoader, NoColorSpace, SRGBColorSpace } from 'three';
import { createFinishes } from '@/components/features/walkthrough/finishes';

beforeEach(() => {
  vi.stubGlobal(
    'ImageData',
    class {
      data = new Uint8ClampedArray(4);
    }
  );
  vi.spyOn(ImageLoader.prototype, 'load').mockImplementation(() => new Image());
});

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

it('loads glass on demand and keeps a white pane until the local image is available', () => {
  const redraw = vi.fn();
  const finishes = createFinishes(redraw);
  const load = vi.mocked(ImageLoader.prototype.load);
  expect(load).not.toHaveBeenCalled();
  const pane = finishes.glazing();
  expect(finishes.glazing()).toBe(pane);
  expect(load).toHaveBeenCalledTimes(1);
  expect(pane.image).toMatchObject({ data: new Uint8ClampedArray([255, 255, 255, 255]) });
  expect(redraw).not.toHaveBeenCalled();
  const image = new Image();
  load.mock.calls[0][1]?.(image);
  expect(pane.image).toBe(image);
  expect(redraw).toHaveBeenCalledOnce();
  finishes.dispose();
});

it('shares the maps across tints and keeps data channels linear', () => {
  const finishes = createFinishes(vi.fn());
  const wood = finishes.paint('oak');
  const furniture = finishes.paint('f:oak:#493623');
  expect(furniture.vertexColors).toBe(true);
  expect(wood.vertexColors).toBe(false);
  expect(wood.map).toBe(furniture.map);
  expect(wood.map?.colorSpace).toBe(SRGBColorSpace);
  expect(wood.normalMap?.colorSpace).toBe(NoColorSpace);
  expect(ImageLoader.prototype.load).toHaveBeenCalledTimes(2);
  finishes.dispose();
});

it('releases shared maps once and ignores decodes after teardown', () => {
  const redraw = vi.fn();
  const finishes = createFinishes(redraw);
  const cloth = finishes.paint('linen');
  finishes.paint('linen:#8c4837');
  const map = cloth.map!;
  const fallback = map.image;
  const release = vi.spyOn(map, 'dispose');
  finishes.dispose();
  for (const [, loaded] of vi.mocked(ImageLoader.prototype.load).mock.calls) loaded?.(new Image());
  expect(map.image).toBe(fallback);
  expect(release).toHaveBeenCalledOnce();
  expect(redraw).not.toHaveBeenCalled();
});
