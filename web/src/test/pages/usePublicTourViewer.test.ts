import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderHook } from '@testing-library/react';
import { usePublicTourViewer } from '@/pages/usePublicTourViewer';
import { makePublicScene, makePublicTour } from '@/test/fixtures';

vi.mock('@/api', () => ({
  toursApi: {
    getPublicTour: vi.fn(),
    trackEvent: vi.fn().mockResolvedValue(undefined),
  },
}));

const tour = makePublicTour({ scenes: [makePublicScene({ id: 'scene-1' })] });

function renderViewer() {
  return renderHook(() =>
    usePublicTourViewer('public', 'tour-1', tour, new URLSearchParams())
  ).result.current;
}

describe('usePublicTourViewer fullscreen', () => {
  const root = document.documentElement as { requestFullscreen?: unknown };
  const saved = root.requestFullscreen;

  afterEach(() => {
    root.requestFullscreen = saved;
    delete (document as { fullscreenElement?: unknown }).fullscreenElement;
    delete (document as { exitFullscreen?: unknown }).exitFullscreen;
  });

  it('does nothing when the browser has no element fullscreen (iPhone Safari)', () => {
    root.requestFullscreen = undefined;
    const { toggleFullscreen } = renderViewer();
    expect(() => toggleFullscreen()).not.toThrow();
  });

  it('accepts a request that returns no promise', () => {
    const request = vi.fn().mockReturnValue(undefined);
    root.requestFullscreen = request;
    const { toggleFullscreen } = renderViewer();
    expect(() => toggleFullscreen()).not.toThrow();
    expect(request).toHaveBeenCalledOnce();
  });

  it('exits fullscreen when the page is in fullscreen', () => {
    const request = vi.fn();
    const exit = vi.fn().mockResolvedValue(undefined);
    root.requestFullscreen = request;
    Object.defineProperty(document, 'fullscreenElement', {
      configurable: true,
      get: () => document.documentElement,
    });
    Object.defineProperty(document, 'exitFullscreen', {
      configurable: true,
      value: exit,
    });
    const { toggleFullscreen } = renderViewer();
    toggleFullscreen();
    expect(exit).toHaveBeenCalledOnce();
    expect(request).not.toHaveBeenCalled();
  });

  it('ignores a rejected request', async () => {
    const request = vi.fn().mockRejectedValue(new Error('denied'));
    root.requestFullscreen = request;
    const { toggleFullscreen } = renderViewer();
    toggleFullscreen();
    await Promise.resolve();
    expect(request).toHaveBeenCalledOnce();
  });
});
