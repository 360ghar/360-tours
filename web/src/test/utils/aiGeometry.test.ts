import { it, expect } from 'vitest';
import { isEstimatedPosition, isEstimatedHotspot } from '@/utils/aiGeometry';
it('requires explicit AI provenance', () => {
  expect(
    ['geometry', 'llm', 'manual', null, undefined].map(auto_source =>
      isEstimatedHotspot({ auto_source })
    )
  ).toEqual([true, true, false, false, false]);
  expect(
    [null, {}, { estimated: false }, { estimated: true }].map(position_m =>
      isEstimatedPosition({ position_m })
    )
  ).toEqual([false, false, false, true]);
});
