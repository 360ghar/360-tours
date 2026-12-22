# VR/WebXR Support

This document defines VR capabilities for the web viewer.

Related docs:
- Viewer behavior: `../technical/360-viewer-implementation.md`
- Conventions: `../00-conventions.md`

## MVP scope

- **Gyroscope mode** on supported mobile devices.
- **Stereo/cardboard mode** (split-screen) for basic mobile VR.
- Clear UI controls to enter/exit VR modes.
- Graceful fallback when the device/browser lacks required sensors.

## Enter VR (headset)

Status: **Built in tours v2 P0; not deployed.** `VITE_VR_BASE_URL` is not set
yet, so the link does not show. The web app starts no WebXR session itself.
On a headset browser, it links to the separate `360-vr` WebXR app.

- **Where.** The public viewer only (`/view/:id`, `PublicTourPage`). The link
  sits in the top bar, before the Share button. `EmbedTourPage`,
  `TourViewPage`, the editor and `LocalTourPage` do not show it.
- **When.** The link "Enter VR" shows only when all three conditions are true:
  1. `navigator.xr.isSessionSupported('immersive-vr')` resolves `true`
     (`isImmersiveVrSupported` in `src/utils/webxr.ts`, through the hook
     `useImmersiveVrSupport`). A missing `navigator.xr`, a `false` result, or
     a call that throws or rejects hides the link. The hook checks again on
     each `devicechange` event of `navigator.xr` (`onXrDeviceChange`), so the
     link shows or hides when a headset connects or disconnects, with no
     reload. Only the latest check sets the result.
  2. `VITE_VR_BASE_URL` is a valid `http:` or `https:` URL. Spaces are trimmed
     and trailing slashes are cut. An empty value, or a value with `?` or `#`,
     counts as unset and hides the link (`readVrBaseUrl`).
  3. The tour setting `enable_vr` is not `false`.
- **Target.** `${VITE_VR_BASE_URL}/t/{tourId}` (`buildVrTourUrl`), with the
  tour id from the loaded tour. The link opens in a new tab
  (`target="_blank"`, `rel="noopener noreferrer"`).
- **Analytics.** A click sends `vr_enter` with `event_data {mode: 'headset'}`.
  There is no `vr_exit` for `headset`, because the VR session runs in the
  `360-vr` tab.
- **Name.** The link name is exactly "Enter VR". The stereo toggle inside
  `PanoramaViewer` is "Enter VR mode". Tests use exact-name queries.
- **Tests.** `src/test/pages/PublicTourPage.test.tsx` (mocked `navigator.xr`;
  one shown case and five hidden cases), `src/test/utils/webxr.test.ts`,
  `src/test/hooks/useImmersiveVrSupport.test.ts`.

Not checked on a real headset (Quest 3, Vision Pro, Android XR).

## Optional scope (later)

- Controller-based interactions are in the `360-vr` app, not in this web app.

## Capability detection

- VR controls MUST be hidden or disabled when not supported.
- The viewer SHOULD expose a clear message when the user attempts to enter VR on an unsupported device.

## Interaction model

- In VR modes, users must still be able to:
  - move between scenes (navigation hotspots)
  - trigger hotspots
  - exit VR quickly

## Performance targets

- VR rendering MUST prioritize smoothness over visual fidelity.
- The viewer SHOULD dynamically reduce quality if frame rate degrades.

## Analytics

- Emit `fullscreen_enter` / `fullscreen_exit` when fullscreen changes.
- The stereo and gyroscope toggles send `vr_enter` / `vr_exit` with
  `event_data.mode` `stereo` or `gyroscope`.
- The "Enter VR" link sends `vr_enter` with `event_data.mode` `headset`. It has
  no `vr_exit`.

**Document Links**:
- [Floor Plan Integration](floor-plan-integration.md) ← Previous
- [Video Integration](video-integration.md) → Next
