import { describe, expect, it } from 'vitest';
import { deviceSlices } from '@/utils/analytics';

describe('deviceSlices', () => {
  it('labels each device with its share and leaves out devices without views', () => {
    const slices = deviceSlices({ desktop: 250, mobile: 720, tablet: 30, vr: 0 });
    expect(slices.map(slice => slice.label)).toEqual(['Desktop 25%', 'Mobile 72%', 'Tablet 3%']);
    expect(slices.map(slice => slice.value)).toEqual([250, 720, 30]);
  });

  it('has no slices without views', () => {
    expect(deviceSlices(undefined)).toEqual([]);
    expect(deviceSlices({ desktop: 0, mobile: 0, tablet: 0, vr: 0 })).toEqual([]);
  });
});
