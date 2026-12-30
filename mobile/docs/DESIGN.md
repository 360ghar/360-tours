# DESIGN

Mobile product UX principles for the Tours360 Flutter client. This is not a marketing design system.

## Surfaces

| Surface | Feel |
|---------|-------|
| Auth / list / settings | Standard Material, calm, high contrast ink on the light theme from `core/theme/app_theme.dart` |
| Capture | Full-screen, instrument-like: camera preview stays dark behind the target overlay, orientation feedback, minimal chrome |
| Viewer | WebView chrome thin; content is the web viewer (`../web` in this monorepo; deployed separately, loaded by URL at runtime) |
| Share | Practical: link, copy, embed snippet, system share sheet |

## Hierarchy

- Primary action per screen is obvious (Capture, Publish/Share, Sign in).
- Small text uses `inkDim`, or `accentDim` when it must stand out: `inkFaint` (2.5:1) and `accent` (3.2:1) are for icons, dots and disabled controls only.
- A status on a photo is white text on a solid tag; a failed one is on `dangerStrong`.
- One filled button per screen. A second action beside it is outlined; the rest are rows. An action that cannot work yet is not drawn greyed out: one line says when it becomes available.
- Destructive actions (delete tour) require clear labeling; do not bury next to navigation.
- Loading and error states always show something readable (never an empty hung scaffold).

## Capture overlay

- Targets guide the user through yaw/pitch samples (`capture_targets` + `target_overlay`).
- Orientation comes from the OS rotation-vector sensor (gyro-fused) with an accel/mag fallback (`orientation_engine`), so the reticle stays steady on real devices.
- Feedback must stay legible on camera preview (high contrast strokes, not low-contrast grey on grey).
- Avoid decorative motion that hides whether a frame was accepted.

## Consistency

- Use `AppColors` / theme tokens from `app_theme.dart` rather than one-off hex in screens.
- Prefer existing list/detail patterns in assets before inventing new card kits.
- Do not introduce web-landing "AI slop" patterns (gradient pills, fake metrics, glowing CTAs) into this utility app.

## Accessibility and device

- Respect safe areas on notched iPhones during capture.
- Camera, motion, LiDAR paths require a physical device; UI must say so when hardware is missing.
- Simulator paths (auth, list, share, queue) must remain usable without sensors.
