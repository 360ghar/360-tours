# Player & Embed

This document defines the public tour player and embedding experience.

Related docs:

- Viewer requirements: `../technical/360-viewer-implementation.md`
- Hotspots: `hotspots-interactivity.md`
- Floor plans: `floor-plan-integration.md`
- Analytics: `analytics.md`
- Sharing: `social-sharing-analytics.md`

## MVP scope

- Public tour player works on desktop + mobile.
- Scene navigation (including via navigation hotspots).
- Floor plan overlay navigation.
- Fullscreen.
- Simple embed via iframe with URL params.
- Embed `postMessage` API for basic integrations.

## Player behavior (MVP)

- Viewer loads the tour’s initial scene (see `TourSettings` in `../00-conventions.md`).
- Viewer supports hotspots (see `hotspots-interactivity.md`).
- Viewer emits analytics events (see `analytics.md`).

## Embed (MVP)

### Embed code

Embed is delivered as an iframe URL pointing at the embed viewer.

Example:

```html
<iframe
  src="https://app.example.com/embed/tours/{tour_id}?navbar=true&branding=false"
  width="100%"
  height="600"
  style="border:0"
  allow="fullscreen; xr-spatial-tracking"
></iframe>
```

### URL parameters

The embed generator (`src/utils/embedCode.ts`) emits boolean params as lowercase `true|false` (URLSearchParams format; the page parser also accepts `1/0`). Its default snippet is pinned byte-for-byte in the cross-app contract fixture `docs/embed-parity-golden.html` (repo root), asserted by both the web and mobile unit suites — see root `AGENTS.md`.

- `scene`: initial scene id
- `autoplay`: `true|false`
- `navbar`: `true|false`
- `branding`: `true|false`
- `minimal`: `true|false`
- `autohide`: `true|false` (auto-hide overlay controls)
- `fullscreen`: `true|false` (legacy override)
- `vr`: `true|false` (legacy override)
- `rotate`: `true|false` (legacy override; forces auto-rotate)
- `editmode`: `1` (editor surface — panorama clicks are posted to the parent as `panoramaClick`)

In edit mode, navigation-type hotspot clicks do **not** change scene — the host must drive scene changes via the inbound `goToScene` command. Hotspot markers look draggable in the viewer UI, but drags are not persisted; the host listens for `panoramaClick` and handles placement/persistence itself.

### postMessage API

Outgoing events:

- `ready`
- `sceneChange` (payload: `scene_id`)
- `hotspotClick` (payload: `hotspot_id`, `type`)
- `panoramaClick` (only with `editmode=1`; payload: `yaw`, `pitch` in degrees, `sceneId`)
- `fullscreenChange` (payload: `is_fullscreen`)
- `error` (payload: `message`)

Incoming commands:

- `goToScene` (payload: `scene_id`)
- `nextScene`
- `previousScene`
- `toggleFullscreen`

## Post‑MVP scope

- JS SDKs and CMS plugins.
- Advanced embed customizations (theme injection, custom UI modules).

**Document Links**:

- [Hotspots & Interactivity](hotspots-interactivity.md) ← Previous
- [Floor Plan Integration](floor-plan-integration.md) → Next

## Released media and buyer tools

The public player and embed resolve current published assets. A release refreshes on focus and every minute when a generation is available. A changed generation remounts the panorama. On the Phase 2 release gateway, unpublishing or a moderation hold invalidates generation-bound media URLs. Verify gateway enforcement in the deployment before relying on revocation. Legacy public storage URLs and downloaded copies can remain accessible.

Eligible panoramas use a base image and progressively load visible tiles. Manual links keep their stored target and direction. The minimap shows room outlines and estimated positions. Measurement uses radial depth and skips missing or filled samples. Treat dimensions and sums of room polygons as estimates.

Ready GLB, SOG, RAD and SPZ models use a separate 3D viewer. Mixed tours with an exterior or massing open at the building on the public page unless a room was requested. **Walk in** returns to the room viewer. The model selector sorts by creation date, which may differ from construction or capture dates. Room links are an alternative when a model cannot load.

**Guide** on the public page streams English, Hindi or Hinglish answers with property context when available. Browser speech support enables reading narration and answers. Vastu sends a public layout drawing and available room labels only on request. A released variant replaces the room image and hides the base verification and measurement data. **Present rooms** on compatible displays uses the browser Presentation API to synchronize room IDs. It strips recipient codes from the display URL. This does not synchronize the camera or create an internet meeting.

### Progressive 3D

A self-contained SOG may include a small preview as its first archive member. When the response arrives in parts, the viewer can show the preview while the remaining detail downloads. It keeps the camera and controls when replacing the preview. A complete response may go straight to full detail. Spark selects detail locally without fetching extra pages or requesting another URL. The 64 MiB download limit and 2 MiB preview limit apply to SOG data. Close the model or select another date to cancel the download.

The integration fixture uses synthetic 512 and 1,024 point clouds. Both were encoded with splat-transform 3.13.1 using SOG version 2, then stored without compression or data descriptors in the same order as the export service. The browser regression holds back the final bytes until the preview appears.

Gallery embeds with a building and rooms open at the building. Choose **Walk in** for the first room. An explicit scene link, minimal mode or hotspot editing starts in the panorama. Valid parent navigation commands close the model and show the requested scene. A viewable 3D-only embed reports `ready` with zero scenes and omits the current scene ID. The hotspot editor still requires a room.

In a standard embed, **Guide & styles** appears when the selected room has released alternatives. The player accepts only variants from the same tour and release as the base panorama. Changing styles removes the base view’s measurement data and capture badge.
