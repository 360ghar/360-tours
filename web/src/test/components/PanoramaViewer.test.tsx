import { describe, it, expect, vi, beforeEach } from 'vitest';
import { act, render } from '@testing-library/react';
import { makeHotspot, makeScene } from '@/test/fixtures';
import type { Scene } from '@/types';

vi.mock('@photo-sphere-viewer/virtual-tour-plugin', () => ({ VirtualTourPlugin: class {} }));
vi.mock('@photo-sphere-viewer/equirectangular-tiles-adapter', () => ({
  EquirectangularTilesAdapter: class {},
}));
// --- Photo Sphere Viewer mocks -------------------------------------------
// The real viewer needs WebGL/canvas; mock the minimum surface the component
// touches so we can assert on construct/destroy lifecycle.

const psv = vi.hoisted(() => {
  const constructorSpy = vi.fn();
  const destroySpy = vi.fn();
  const addEventListenerSpy = vi.fn();
  const instances: Array<{
    setPanorama: ReturnType<typeof vi.fn>;
  }> = [];

  const addMarker = vi.fn();
  const createPluginMock = () => ({
    addEventListener: vi.fn(),
    removeEventListener: vi.fn(),
    clearMarkers: vi.fn(),
    addMarker,
    start: vi.fn().mockResolvedValue(undefined),
    stop: vi.fn(),
  });

  class MockViewer {
    constructor(options: unknown) {
      constructorSpy(options);
      instances.push(this);
    }
    addEventListener = addEventListenerSpy;
    removeEventListener = vi.fn();
    destroy = destroySpy;
    getPlugin = vi.fn(() => createPluginMock());
    setPanorama = vi.fn().mockResolvedValue(true);
    getPosition = vi.fn(() => ({ yaw: 0, pitch: 0 }));
    rotate = vi.fn();
  }

  return { addMarker, constructorSpy, destroySpy, addEventListenerSpy, instances, MockViewer };
});

vi.mock('@photo-sphere-viewer/core', () => ({
  Viewer: psv.MockViewer,
}));
vi.mock('@photo-sphere-viewer/core/index.css', () => ({}));
vi.mock('@photo-sphere-viewer/markers-plugin', () => ({
  MarkersPlugin: class MarkersPlugin {},
}));
vi.mock('@photo-sphere-viewer/markers-plugin/index.css', () => ({}));
vi.mock('@photo-sphere-viewer/gyroscope-plugin', () => ({
  GyroscopePlugin: class GyroscopePlugin {},
}));
vi.mock('@photo-sphere-viewer/stereo-plugin', () => ({
  StereoPlugin: class StereoPlugin {},
}));

import { PanoramaViewer } from '@/components/features/PanoramaViewer';

const createScene = (overrides?: Partial<Scene>): Scene =>
  makeScene({ title: 'Test Scene', image_url: 'https://example.com/scene-1.jpg', ...overrides });

async function waitForViewerInit() {
  await act(async () => {
    await new Promise(resolve => window.setTimeout(resolve, 0));
  });
}

describe('PanoramaViewer viewer lifecycle stability', () => {
  beforeEach(() => {
    psv.constructorSpy.mockClear();
    psv.destroySpy.mockClear();
    psv.addEventListenerSpy.mockClear();
    psv.instances.length = 0;
  });

  it('waits for a photo and switches cropped, full and seam images without stale geometry', async () => {
    const crop = {
      yaw_min_deg: -90,
      yaw_max_deg: 90,
      pitch_min_deg: -45,
      pitch_max_deg: 45,
      estimated: false,
    };
    const scene = createScene({ assets: { coverage: crop } });
    const view = (room: Scene) => <PanoramaViewer scene={room} hotspots={[]} />;
    const { rerender, getByRole } = render(view(createScene({ image_url: '' })));
    expect(getByRole('status')).toBeInTheDocument();
    expect(psv.constructorSpy).not.toHaveBeenCalled();
    rerender(view(scene));
    await waitForViewerInit();
    const dimensions = { width: 800, height: 400 };
    expect(psv.constructorSpy.mock.calls[0][0].panoData(dimensions)).toMatchObject({
      fullWidth: 1600,
      croppedX: 400,
    });
    act(() => void psv.addEventListenerSpy.mock.calls.find(([event]) => event === 'ready')![1]());
    const swap = psv.instances[0].setPanorama;
    rerender(view(createScene({ assets: null })));
    await waitForViewerInit();
    expect(swap.mock.calls[0][1].panoData(dimensions)).toMatchObject({
      fullWidth: 800,
      croppedX: 0,
    });
    rerender(
      view(
        createScene({
          assets: {
            coverage: { ...crop, yaw_min_deg: 120, yaw_max_deg: 300 },
            vr: { url: 'https://example.com/vr.jpg', width: 800, height: 400 },
          },
        })
      )
    );
    await waitForViewerInit();
    expect(swap.mock.calls[1][0]).toBe('https://example.com/vr.jpg');
    expect(swap.mock.calls[1][1].panoData(dimensions)).toMatchObject({
      fullWidth: 800,
      croppedX: 0,
    });
    rerender(
      view(createScene({ assets: { coverage: { ...crop, yaw_min_deg: 120, yaw_max_deg: 300 } } }))
    );
    await waitForViewerInit();
    expect(swap.mock.calls[2][1].panoData(dimensions)).toMatchObject({
      fullWidth: 1600,
      croppedX: 800,
    });
  });
  it('advances on initial and queued errors and treats false as an aborted swap', async () => {
    const view = (url: string) => (
      <PanoramaViewer scene={createScene({ image_url: url })} hotspots={[]} />
    );
    const { rerender, getByText } = render(view('first.jpg'));
    await waitForViewerInit();
    const swap = psv.instances[0].setPanorama;
    let reject!: (reason: Error) => void;
    swap
      .mockImplementationOnce(
        () =>
          new Promise((_, fail) => {
            reject = fail;
          })
      )
      .mockResolvedValueOnce(false);
    rerender(view('second.jpg'));
    act(
      () =>
        void psv.addEventListenerSpy.mock.calls.find(([event]) => event === 'panorama-error')![1]()
    );
    expect(swap.mock.calls[0][0]).toBe('second.jpg');
    rerender(view('third.jpg'));
    await act(async () => reject(new Error('unavailable')));
    expect(swap.mock.calls[1][0]).toBe('third.jpg');
    expect(getByText(/panorama failed to load/)).toBeInTheDocument();
  });
  it.each([true, false])('marks estimates only in the editor (editor=%s)', async isEditor => {
    const hotspot = makeHotspot({ auto_source: 'llm', title: '<room>' });
    render(<PanoramaViewer scene={createScene()} hotspots={[hotspot]} isEditor={isEditor} />);
    await waitForViewerInit();
    act(() => void psv.addEventListenerSpy.mock.calls.find(([event]) => event === 'ready')![1]());
    const marker = psv.addMarker.mock.calls.at(-1)![0];
    expect(marker.html.includes('psv-hotspot--estimated')).toBe(isEditor);
    expect(marker.html.includes('dashed')).toBe(isEditor);
    expect(marker.tooltip).toBe('&lt;room&gt;' + (isEditor ? ' (estimated)' : ''));
  });
  it('does not destroy/recreate the viewer when callback or scene changes', async () => {
    const sceneA = createScene();
    const fn1 = vi.fn();
    const fn2 = vi.fn();

    const { rerender } = render(
      <PanoramaViewer scene={sceneA} hotspots={[]} isEditor onPositionClick={fn1} />
    );
    await waitForViewerInit();

    expect(psv.constructorSpy).toHaveBeenCalledTimes(1);
    expect(psv.destroySpy).not.toHaveBeenCalled();

    // Changing only the onPositionClick callback must NOT rebuild the viewer
    // (it is read via a ref inside the component).
    rerender(<PanoramaViewer scene={sceneA} hotspots={[]} isEditor onPositionClick={fn2} />);

    expect(psv.destroySpy).not.toHaveBeenCalled();
    expect(psv.constructorSpy).toHaveBeenCalledTimes(1);

    // Scene changes are loaded through setPanorama instead of rebuilding the
    // viewer, which avoids aborting in-flight panorama loads.
    const sceneB = createScene({
      id: 'scene-2',
      image_url: 'https://example.com/scene-2.jpg',
    });
    rerender(<PanoramaViewer scene={sceneB} hotspots={[]} isEditor onPositionClick={fn2} />);

    expect(psv.destroySpy).not.toHaveBeenCalled();
    expect(psv.constructorSpy).toHaveBeenCalledTimes(1);

    const readyCall = psv.addEventListenerSpy.mock.calls.find(([event]) => event === 'ready');
    expect(readyCall).toBeDefined();

    await act(async () => {
      (readyCall![1] as () => void)();
      await Promise.resolve();
    });

    expect(psv.instances[0].setPanorama).toHaveBeenCalledWith(
      'https://example.com/scene-2.jpg',
      expect.objectContaining({ transition: true })
    );
  });

  it('invokes the latest onPositionClick callback without rebuilding the viewer', async () => {
    const sceneA = createScene();
    const fn1 = vi.fn();
    const fn2 = vi.fn();

    const { rerender } = render(
      <PanoramaViewer scene={sceneA} hotspots={[]} isEditor onPositionClick={fn1} />
    );
    await waitForViewerInit();

    // Grab the editor click handler registered on the viewer.
    const clickCall = psv.addEventListenerSpy.mock.calls.find(([event]) => event === 'click');
    expect(clickCall).toBeDefined();
    const clickHandler = clickCall![1] as (e: { data: { yaw: number; pitch: number } }) => void;

    rerender(<PanoramaViewer scene={sceneA} hotspots={[]} isEditor onPositionClick={fn2} />);

    // The original viewer instance (and its click listener) is still alive;
    // it must dispatch to the NEW callback.
    clickHandler({ data: { yaw: 1, pitch: 0.5 } });

    expect(fn1).not.toHaveBeenCalled();
    expect(fn2).toHaveBeenCalledTimes(1);
    expect(fn2).toHaveBeenCalledWith({
      yaw: expect.any(Number),
      pitch: expect.any(Number),
    });
  });
});
