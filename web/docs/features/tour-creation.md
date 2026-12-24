# Tour Creation

Tour creation is the authoring workflow for building a tour from uploaded panoramas.

Related docs:
- Conventions and schemas: `../00-conventions.md`
- API contract: `../technical/api-specification.md`

## MVP scope

- Create a tour (`draft` status).
- Upload panorama images and create scenes (single or bulk).
- Reorder scenes via drag-and-drop.
- Configure tour settings (initial scene, auto-rotate, viewer options, branding).
- Publish/unpublish.
- Duplicate an existing tour.
- Generate a share link, embed code, and QR code (see `player-embed.md`, `social-sharing-analytics.md`).
- AI auto-ordering or auto-grouping of scenes (opt-in, see `../ai-features/`).

## Post-MVP scope

- Offline export packages.
- Templates and multi-version history.

## Create a draft

Choose **Capture with the app** to open the phone handoff. Choose **Upload 360 photos** for manual upload or AI assembly. Choose Video, Floor plan or Map/building to start a private build workflow. The capture link and both upload paths accept a positive property ID. If a link fails, open tour settings and use **Link to property**. The draft stays in My Tours.

## Upload photos

1. Choose files or a folder, or drop them into the uploader. Each photo adds one scene. The uploader sorts relative paths in natural order. It counts hidden files, system files and unsupported files as skipped.
2. Confirm photo rights and consent to processing. EXIF coordinates may become public. Remove the tour from My Tours to request deletion.
3. Use JPEG, PNG, WebP, HEIC or HEIF up to 200 MiB. A full panorama is 2:1. Wide and GPano crops can be partial panoramas. For an Insta360 project the uploader says “Export as 360 photo from the Insta360 app first”.
4. The browser checks headers, then transfers at most three photos at once to private storage. It sends up to 50 keys per scene request. A failed row can be retried. Select the same file in the same tab and account to resume a stored transfer.
5. Open the editor after attachment or with a ready world. The scene list shows processing and errors. Retry processing for an unavailable scene with an original. Check privacy warnings before publishing. Only ready images appear in the viewer.

Publishing requires a ready scene or world. It does not request another paid spatial job. See [AI assembly](../ai-features/automatic-tour-creation.md) and [positions](floor-plan-integration.md).

## Scene ordering (MVP)

- Scenes have an `order_index`, owned by the server: a new scene goes last, and `scene_metadata` is the metadata key.
- The editor MUST support drag-and-drop ordering (implemented with `@dnd-kit`).
- Backend MUST support a reorder endpoint: `POST /api/v1/tours/{tour_id}/scenes/reorder`.

## Tour settings (MVP)

### Status vs visibility

- `status`: `draft | published | archived`
- `visibility`: `private | unlisted | public`

### Settings fields

See `TourSettings` in `../00-conventions.md`. Key settings exposed in the editor:

| Setting | Type | Description |
|---------|------|-------------|
| `auto_rotate` | boolean | Enable automatic rotation |
| `auto_rotate_speed` | number | Rotation speed multiplier |
| `show_navbar` | boolean | Show scene navigation bar |
| `enable_fullscreen` | boolean | Allow fullscreen mode |
| `enable_vr` | boolean | Enable VR/stereo mode |
| `enable_gyroscope` | boolean | Enable device orientation |
| `gyroscope_auto_start` | boolean | Auto-start gyroscope on mobile |
| `initial_scene_id` | string | First scene to display |
| `initial_view` | object | Default camera yaw/pitch/zoom |
| `branding` | object | See `branding-whitelabel.md` |

## Tour duplication

Users can duplicate an existing tour:

- `POST /api/v1/tours/{tour_id}/duplicate`
- Creates a full copy of the tour, all scenes, and all hotspots.
- The new tour starts in `draft` status with a title like "Copy of {original}".

## Preview (MVP)

- Editor must provide an in-app preview that uses the same viewer behavior as public viewing.

## Publish/unpublish (MVP)

- Publish: `POST /api/v1/tours/{tour_id}/publish`.
- Unpublish: `POST /api/v1/tours/{tour_id}/unpublish`.

## Analytics (MVP)

Viewer emits:
- `scene_view` (with numeric `event_data.yaw` and `pitch`), `session_start`, `session_duration`
- A page view is not an event: the server counts it when the public tour is fetched.

**Document Links**:
- [Features Index](README.md) ← Back
- [Hotspots & Interactivity](hotspots-interactivity.md) → Next

## Build from a draft

The owner can reopen a draft and choose **Add or resume a build**. Processing requires an explicit checkbox and submission. The browser retains the upload and job receipts in account-scoped session storage. If the server response was lost, retry from the same tab using the same options and file. The browser rejects a different request while a build receipt is unresolved. Check your jobs before attempting a new request from another tab.

- **Floor plan** accepts PNG, JPEG, WebP and RoomPlan JSON up to 16 MiB. Inspect the parsed room outlines, area and declared carpet area difference before confirming. Choosing a style and daylight submits the confirmed plan version. A conflicting revision requires another review.
- **Video** accepts an MP4 or MOV up to 4 GiB and ten minutes. Choose phone, 360° or drone. Drone builds need latitude and longitude. Phone builds accept an optional JSON array of camera samples with time_s, x, y, z, qx, qy, qz and qw.
- **Map/building** accepts a pin, building height in floors and unit floor. Ground is 1 in the form and 0 in the request. Supply a local x,z footprint in metres or leave the outline empty for OpenStreetMap.
- **Atlas AI** appears on draft details only in builds with `VITE_ATLAS_ENABLED=true`. Keep it disabled unless the server has a paid provider with model training disabled. Select 2–12 ordinary JPEG views taken from different positions, up to 50 MiB each. Describe the style for a restyle. Explicit consent and submission precede private uploads and the provider request. Switching files, output or notes resets consent.

Publishing can be held for moderation or fail if a release cannot be created. Keep the draft and retry after the indicated problem has cleared.

## Add a buyer-selectable room style

Open the draft preview and choose a processed 4096 × 2048 room. Select **AI staging**, then stage or declutter and choose a style. A new submission requires permission for the edit and applicable charges. The source panorama stays unchanged. Use **Preview style** to check the result. After release, buyers can compare available versions under **Guide & styles**.
