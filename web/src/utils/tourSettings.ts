import { DEFAULT_TOUR_SETTINGS } from '@/constants/defaults';
import { parseBooleanParam } from './url';
import type {
  BrandingSettings,
  ResolvedBranding,
  ResolvedTourSettings,
  TourSettings,
} from '@/types';

/** A tenant font may not be loaded on the visitor's page, so the body stack always follows it. */
export function brandFont(font: string | null | undefined): string | undefined {
  return font ? `${font}, var(--font-body)` : undefined;
}

/**
 * Branding with every default applied. The backend stores branding as optional,
 * nullable keys, so a key can be missing or null on read.
 */
export function resolveBranding(branding: BrandingSettings | null | undefined): ResolvedBranding {
  const defaults = DEFAULT_TOUR_SETTINGS.branding;
  return {
    primary_color: branding?.primary_color ?? defaults.primary_color,
    secondary_color: branding?.secondary_color ?? defaults.secondary_color,
    accent_color: branding?.accent_color ?? defaults.accent_color,
    text_color: branding?.text_color ?? defaults.text_color,
    background_color: branding?.background_color ?? defaults.background_color,
    font_family: branding?.font_family ?? defaults.font_family,
    button_style: branding?.button_style ?? defaults.button_style,
    show_watermark: branding?.show_watermark ?? defaults.show_watermark,
    watermark_position: branding?.watermark_position ?? defaults.watermark_position,
    ...(branding?.logo_url ? { logo_url: branding.logo_url } : {}),
    ...(branding?.custom_css ? { custom_css: branding.custom_css } : {}),
  };
}

/** Tour settings with every default applied (see `DEFAULT_TOUR_SETTINGS`). */
export function resolveTourSettings(
  settings: TourSettings | null | undefined
): ResolvedTourSettings {
  const defaults = DEFAULT_TOUR_SETTINGS;
  return {
    auto_rotate: settings?.auto_rotate ?? defaults.auto_rotate,
    auto_rotate_speed: settings?.auto_rotate_speed ?? defaults.auto_rotate_speed,
    show_navbar: settings?.show_navbar ?? defaults.show_navbar,
    enable_fullscreen: settings?.enable_fullscreen ?? defaults.enable_fullscreen,
    enable_vr: settings?.enable_vr ?? defaults.enable_vr,
    enable_gyroscope: settings?.enable_gyroscope ?? defaults.enable_gyroscope,
    gyroscope_auto_start: settings?.gyroscope_auto_start ?? defaults.gyroscope_auto_start,
    branding: resolveBranding(settings?.branding),
    ...(settings?.initial_scene_id ? { initial_scene_id: settings.initial_scene_id } : {}),
    ...(settings?.initial_view ? { initial_view: settings.initial_view } : {}),
  };
}

export function resolveViewerSettings(
  settings: TourSettings | null | undefined,
  params: URLSearchParams,
  route: 'public' | 'embed'
): ResolvedTourSettings {
  const base = resolveTourSettings(settings);
  const flag = (name: string) => parseBooleanParam(params.get(name));
  // A link can hide controls, but cannot show a control the owner hid.
  // Auto-rotation is a view option, not a control: `rotate` sets it both ways
  // (the embed code writes it), and `autoplay=false` turns it off.
  return {
    ...base,
    auto_rotate: flag('autoplay') !== false && (flag('rotate') ?? base.auto_rotate),
    show_navbar: base.show_navbar && flag('navbar') !== false,
    enable_fullscreen: base.enable_fullscreen && flag('fullscreen') !== false,
    enable_vr: base.enable_vr && flag('vr') !== false,
    branding:
      route === 'embed' && flag('branding') === false
        ? { ...base.branding, show_watermark: false }
        : base.branding,
  };
}
