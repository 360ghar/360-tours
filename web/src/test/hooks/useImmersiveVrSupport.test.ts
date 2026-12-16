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
