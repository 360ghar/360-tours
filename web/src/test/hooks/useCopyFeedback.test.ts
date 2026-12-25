import { act, renderHook } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { useCopyFeedback } from '@/hooks/useCopyFeedback';
import { copyToClipboard } from '@/utils/copyToClipboard';

vi.mock('@/utils/copyToClipboard', () => ({ copyToClipboard: vi.fn() }));

afterEach(() => {
  vi.resetAllMocks();
  vi.useRealTimers();
});

it('keeps each button independent and extends feedback after a second copy', async () => {
  vi.useFakeTimers();
  vi.mocked(copyToClipboard).mockResolvedValue(true);
  const { result, unmount } = renderHook(() => [useCopyFeedback(), useCopyFeedback()]);
  await act(async () => {
    await result.current[0].copy('link');
  });
  expect(result.current.map(button => button.copied)).toEqual([true, false]);
  act(() => void vi.advanceTimersByTime(1500));
  await act(async () => {
    await result.current[0].copy('link');
  });
  act(() => void vi.advanceTimersByTime(500));
  expect(result.current[0].copied).toBe(true);
  act(() => void vi.advanceTimersByTime(1500));
  expect(result.current[0].copied).toBe(false);
  await act(async () => {
    await result.current[1].copy('embed');
  });
  unmount();
  expect(vi.getTimerCount()).toBe(0);
});

it('does not show success on a failed copy', async () => {
  vi.mocked(copyToClipboard).mockResolvedValue(false);
  const { result } = renderHook(() => useCopyFeedback());
  expect(await result.current.copy('link')).toBe(false);
  expect(result.current.copied).toBe(false);
});
