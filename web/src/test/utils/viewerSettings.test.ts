import { describe, expect, it } from 'vitest';
import { resolveViewerSettings } from '@/utils/tourSettings';

describe('viewer links', () => {
  it.each(['public', 'embed'] as const)('keeps owner limits on the %s route', route => {
    const settings = resolveViewerSettings(
      { enable_vr: false, enable_fullscreen: false, show_navbar: false, auto_rotate: true },
      new URLSearchParams('vr=1&fullscreen=1&navbar=1&rotate=1&autoplay=0'),
      route
    );
    expect(settings).toMatchObject({
      auto_rotate: false,
      enable_vr: false,
      enable_fullscreen: false,
      show_navbar: false,
    });
  });

  it.each(['public', 'embed'] as const)('lets rotate set auto-rotation on the %s route', route => {
    // Documented URL override (docs/FEATURES_AND_USER_FLOWS.md, public viewer step 6).
    const on = resolveViewerSettings({ auto_rotate: false }, new URLSearchParams('rotate=1'), route);
    const off = resolveViewerSettings({ auto_rotate: true }, new URLSearchParams('rotate=0'), route);
    expect(on.auto_rotate).toBe(true);
    expect(off.auto_rotate).toBe(false);
  });

  it('allows the embed alone to hide the watermark', () => {
    const settings = { branding: { show_watermark: true } };
    const params = new URLSearchParams('branding=false');
    expect(resolveViewerSettings(settings, params, 'public').branding.show_watermark).toBe(true);
    expect(resolveViewerSettings(settings, params, 'embed').branding.show_watermark).toBe(false);
  });
});
