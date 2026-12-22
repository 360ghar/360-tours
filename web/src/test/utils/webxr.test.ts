import { describe, expect, it, vi } from 'vitest';
import {
  IMMERSIVE_VR_MODE,
  XR_DEVICE_CHANGE_EVENT,
  buildVrTourUrl,
  isImmersiveVrSupported,
  normalizeBaseUrl,
  onXrDeviceChange,
  readVrBaseUrl,
} from '@/utils/webxr';

function fakeNav(xr: unknown): Navigator {
  return { xr } as unknown as Navigator;
}

describe('isImmersiveVrSupported', () => {
  it('gives false when the navigator has no xr', async () => {
    expect(await isImmersiveVrSupported({} as unknown as Navigator)).toBe(false);
  });

  it('gives false when xr has no isSessionSupported function', async () => {
    expect(await isImmersiveVrSupported(fakeNav({}))).toBe(false);
    expect(await isImmersiveVrSupported(fakeNav({ isSessionSupported: true }))).toBe(false);
  });

  it('gives true when the check resolves true', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue(true);
    expect(await isImmersiveVrSupported(fakeNav({ isSessionSupported }))).toBe(true);
    expect(isSessionSupported).toHaveBeenCalledTimes(1);
    expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr');
    expect(IMMERSIVE_VR_MODE).toBe('immersive-vr');
  });

  it('calls the check as a method of xr', async () => {
    const xr = {
      isSessionSupported(this: unknown, mode: string) {
        return Promise.resolve(this === xr && mode === 'immersive-vr');
      },
    };
    expect(await isImmersiveVrSupported(fakeNav(xr))).toBe(true);
  });

  it('gives false when the check resolves false', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue(false);
    expect(await isImmersiveVrSupported(fakeNav({ isSessionSupported }))).toBe(false);
    expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr');
  });

  it('gives false when the check resolves a value that is not true', async () => {
    const isSessionSupported = vi.fn().mockResolvedValue('yes');
    expect(await isImmersiveVrSupported(fakeNav({ isSessionSupported }))).toBe(false);
  });

  it('gives false when the check rejects', async () => {
    const isSessionSupported = vi.fn().mockRejectedValue(new Error('SecurityError'));
    expect(await isImmersiveVrSupported(fakeNav({ isSessionSupported }))).toBe(false);
    expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr');
  });

  it('gives false when the check throws', async () => {
    const isSessionSupported = vi.fn(() => {
      throw new Error('blocked');
    });
    expect(await isImmersiveVrSupported(fakeNav({ isSessionSupported }))).toBe(false);
    expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr');
  });
});

describe('onXrDeviceChange', () => {
  it('calls the listener on each devicechange event until it is removed', () => {
    const xr = new EventTarget();
    const listener = vi.fn();

    const stop = onXrDeviceChange(listener, fakeNav(xr));
    xr.dispatchEvent(new Event('devicechange'));
    xr.dispatchEvent(new Event('devicechange'));
    expect(listener).toHaveBeenCalledTimes(2);
    expect(XR_DEVICE_CHANGE_EVENT).toBe('devicechange');

    stop();
    xr.dispatchEvent(new Event('devicechange'));
    expect(listener).toHaveBeenCalledTimes(2);
  });

  it('ignores other events', () => {
    const xr = new EventTarget();
    const listener = vi.fn();

    onXrDeviceChange(listener, fakeNav(xr));
    xr.dispatchEvent(new Event('sessiongranted'));

    expect(listener).not.toHaveBeenCalled();
  });

  it('gives a function that does nothing when there is no xr or no addEventListener', () => {
    const listener = vi.fn();

    expect(() => onXrDeviceChange(listener, {} as unknown as Navigator)()).not.toThrow();
    expect(() => onXrDeviceChange(listener, fakeNav(null))()).not.toThrow();
    expect(() =>
      onXrDeviceChange(listener, fakeNav({ isSessionSupported: vi.fn() }))()
    ).not.toThrow();
    expect(() => onXrDeviceChange(listener, undefined)()).not.toThrow();
    expect(listener).not.toHaveBeenCalled();
  });

  it('does not throw when addEventListener or removeEventListener throws', () => {
    const throwing = () => {
      throw new Error('blocked');
    };

    expect(() =>
      onXrDeviceChange(vi.fn(), fakeNav({ addEventListener: throwing }))()
    ).not.toThrow();
    expect(() =>
      onXrDeviceChange(
        vi.fn(),
        fakeNav({ addEventListener: vi.fn(), removeEventListener: throwing })
      )()
    ).not.toThrow();
  });

  it('removes the same listener that it added', () => {
    const addEventListener = vi.fn();
    const removeEventListener = vi.fn();
    const listener = vi.fn();

    onXrDeviceChange(listener, fakeNav({ addEventListener, removeEventListener }))();

    expect(addEventListener).toHaveBeenCalledWith('devicechange', listener);
    expect(removeEventListener).toHaveBeenCalledWith('devicechange', listener);
  });
});

describe('normalizeBaseUrl', () => {
  it.each([
    ['https://vr.360ghar.com/', 'https://vr.360ghar.com'],
    ['http://localhost:5173//', 'http://localhost:5173'],
    ['  https://vr.example.com  ', 'https://vr.example.com'],
    ['https://example.com/vr/', 'https://example.com/vr'],
  ])('normalizes %j', (raw, expected) => {
    expect(normalizeBaseUrl(raw)).toBe(expected);
  });

  it.each([
    'ftp://x',
    '',
    '   ',
    'x',
    'https://',
    'https://vr.example.com/?a=1',
    'https://vr.example.com/#top',
    42,
    null,
    undefined,
  ])('returns null for %j', raw => {
    expect(normalizeBaseUrl(raw)).toBeNull();
  });
});

describe('readVrBaseUrl', () => {
  it('reads and normalizes VITE_VR_BASE_URL', () => {
    expect(readVrBaseUrl({ VITE_VR_BASE_URL: 'https://vr.example.com/' })).toBe(
      'https://vr.example.com'
    );
  });

  it('gives null for an empty, invalid or missing value', () => {
    expect(readVrBaseUrl({ VITE_VR_BASE_URL: '' })).toBeNull();
    expect(readVrBaseUrl({ VITE_VR_BASE_URL: 'ftp://x' })).toBeNull();
    expect(readVrBaseUrl({})).toBeNull();
  });
});

describe('buildVrTourUrl', () => {
  it('builds the 360-vr tour link and encodes the tour id', () => {
    expect(buildVrTourUrl('https://vr.example.com', 'abc 1')).toBe(
      'https://vr.example.com/t/abc%201'
    );
    expect(buildVrTourUrl('https://vr.example.com', '0b8f3c2e-1d2a-4f6b-9c3d-5e6f7a8b9c0d')).toBe(
      'https://vr.example.com/t/0b8f3c2e-1d2a-4f6b-9c3d-5e6f7a8b9c0d'
    );
    expect(buildVrTourUrl('https://vr.example.com', 'a/b?c')).toBe(
      'https://vr.example.com/t/a%2Fb%3Fc'
    );
  });

  it('gives null when the base URL or the tour id is empty', () => {
    expect(buildVrTourUrl(null, 'abc')).toBeNull();
    expect(buildVrTourUrl('', 'abc')).toBeNull();
    expect(buildVrTourUrl('https://vr.example.com', '')).toBeNull();
    expect(buildVrTourUrl('https://vr.example.com', null)).toBeNull();
    expect(buildVrTourUrl('https://vr.example.com', undefined)).toBeNull();
  });
});
