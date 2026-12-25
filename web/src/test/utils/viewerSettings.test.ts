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

// Every owner setting against every state of its URL flag, so this is exhaustive.
it.each(['public', 'embed'] as const)(
  'never lets a link show a control the owner hid on the %s route',
  route => {
    const owner = [true, false, null, undefined];
    const flags = [null, 'true', 'false', '1', '0', '', 'maybe'];
    const controls = [
      ['navbar', 'show_navbar'],
      ['fullscreen', 'enable_fullscreen'],
      ['vr', 'enable_vr'],
    ] as const;
    for (const [param, key] of controls) {
      for (const stored of owner) {
        for (const flag of flags) {
          const params = new URLSearchParams(flag === null ? {} : { [param]: flag });
          const shown = resolveViewerSettings({ [key]: stored }, params, route)[key];
          expect(shown).toBe(stored !== false && flag !== 'false' && flag !== '0');
        }
      }
    }
    for (const stored of owner) {
      for (const flag of flags) {
        const params = new URLSearchParams(flag === null ? {} : { branding: flag });
        const settings = { branding: { show_watermark: stored } };
        const shown = resolveViewerSettings(settings, params, route).branding.show_watermark;
        const hidden = route === 'embed' && (flag === 'false' || flag === '0');
        expect(shown).toBe(stored !== false && !hidden);
      }
    }
  }
);
