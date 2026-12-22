import { act, renderHook, waitFor } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { useImmersiveVrSupport } from '@/hooks/useImmersiveVrSupport';

type NavigatorWithXr = Navigator & { xr?: unknown };

function setXr(isSessionSupported: (mode: string) => Promise<boolean>) {
  Object.defineProperty(navigator, 'xr', {
    configurable: true,
    value: { isSessionSupported },
  });
}

/** A fake XRSystem that is an EventTarget, like the real one. */
function setEventTargetXr(isSessionSupported: (mode: string) => Promise<boolean>) {
  const xr = Object.assign(new EventTarget(), { isSessionSupported });
  Object.defineProperty(navigator, 'xr', { configurable: true, value: xr });
  return xr;
}

function dispatchDeviceChange(xr: EventTarget) {
  act(() => {
    xr.dispatchEvent(new Event('devicechange'));
  });
}

function flushMacrotask() {
  return act(() => new Promise<void>(resolve => setTimeout(resolve, 0)));
}

afterEach(() => {
  delete (navigator as NavigatorWithXr).xr;
  vi.restoreAllMocks();
});

it('gives false first, then true when the headset check resolves true', async () => {
  const isSessionSupported = vi.fn().mockResolvedValue(true);
  setXr(isSessionSupported);

  const { result } = renderHook(() => useImmersiveVrSupport());

  expect(result.current).toBe(false);
  await waitFor(() => expect(result.current).toBe(true));
  expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr');
});

it('stays false when navigator.xr is missing', async () => {
  expect('xr' in navigator).toBe(false);

  const { result } = renderHook(() => useImmersiveVrSupport());
  await flushMacrotask();

  expect(result.current).toBe(false);
});

it('stays false when the headset check resolves false', async () => {
  const isSessionSupported = vi.fn().mockResolvedValue(false);
  setXr(isSessionSupported);

  const { result } = renderHook(() => useImmersiveVrSupport());
  await waitFor(() => expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr'));
  await flushMacrotask();

  expect(result.current).toBe(false);
});

it('does not update or warn when the check resolves after unmount', async () => {
  const consoleError = vi.spyOn(console, 'error');
  let resolveCheck: (value: boolean) => void = () => undefined;
  const isSessionSupported = vi.fn(
    () =>
      new Promise<boolean>(resolve => {
        resolveCheck = resolve;
      })
  );
  setXr(isSessionSupported);
  let renders = 0;

  const { result, unmount } = renderHook(() => {
    renders += 1;
    return useImmersiveVrSupport();
  });
  await waitFor(() => expect(isSessionSupported).toHaveBeenCalledWith('immersive-vr'));
  const rendersBeforeUnmount = renders;
  unmount();

  resolveCheck(true);
  await flushMacrotask();

  expect(renders).toBe(rendersBeforeUnmount);
  expect(result.current).toBe(false);
  expect(consoleError).not.toHaveBeenCalled();
});

it('checks again on devicechange and gives true when a headset connects', async () => {
  const isSessionSupported = vi.fn().mockResolvedValueOnce(false).mockResolvedValueOnce(true);
  const xr = setEventTargetXr(isSessionSupported);

  const { result } = renderHook(() => useImmersiveVrSupport());
  await waitFor(() => expect(isSessionSupported).toHaveBeenCalledTimes(1));
  await flushMacrotask();
  expect(result.current).toBe(false);

  dispatchDeviceChange(xr);

  await waitFor(() => expect(result.current).toBe(true));
  expect(isSessionSupported).toHaveBeenCalledTimes(2);
  expect(isSessionSupported).toHaveBeenLastCalledWith('immersive-vr');
});

it('checks again on devicechange and gives false when the headset disconnects', async () => {
  const isSessionSupported = vi.fn().mockResolvedValueOnce(true).mockResolvedValueOnce(false);
  const xr = setEventTargetXr(isSessionSupported);

  const { result } = renderHook(() => useImmersiveVrSupport());
  await waitFor(() => expect(result.current).toBe(true));

  dispatchDeviceChange(xr);

  await waitFor(() => expect(result.current).toBe(false));
  expect(isSessionSupported).toHaveBeenCalledTimes(2);
});

it('keeps the latest result when an older check resolves later', async () => {
  let resolveFirst: (value: boolean) => void = () => undefined;
  const isSessionSupported = vi
    .fn()
    .mockImplementationOnce(
      () =>
        new Promise<boolean>(resolve => {
          resolveFirst = resolve;
        })
    )
    .mockResolvedValueOnce(true);
  const xr = setEventTargetXr(isSessionSupported);

  const { result } = renderHook(() => useImmersiveVrSupport());
  await waitFor(() => expect(isSessionSupported).toHaveBeenCalledTimes(1));

  dispatchDeviceChange(xr);
  await waitFor(() => expect(result.current).toBe(true));

  await act(async () => {
    resolveFirst(false);
  });
  await flushMacrotask();

  expect(result.current).toBe(true);
});

it('removes the devicechange listener on unmount', async () => {
  const isSessionSupported = vi.fn().mockResolvedValue(false);
  const xr = setEventTargetXr(isSessionSupported);
  const removeEventListener = vi.spyOn(xr, 'removeEventListener');

  const { unmount } = renderHook(() => useImmersiveVrSupport());
  await waitFor(() => expect(isSessionSupported).toHaveBeenCalledTimes(1));
  unmount();

  xr.dispatchEvent(new Event('devicechange'));
  await flushMacrotask();

  expect(removeEventListener).toHaveBeenCalledWith('devicechange', expect.any(Function));
  expect(isSessionSupported).toHaveBeenCalledTimes(1);
});
