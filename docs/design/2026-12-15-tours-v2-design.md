# 360 Tours v2 — design

> Status: approved 2026-12-15. Research: [`docs/research/2026-12-15-tours-v2-research.md`](../research/2026-12-15-tours-v2-research.md) (Appendices A–F). Each workstream gets its own ExecPlan in its repo before code starts (step E2).

## Context

**Request.** Let users make 360 tours themselves and view them on web, mobile and VR headsets. Five creation modes (the fifth came from the GIS answer):

1. iPhone AR-guided capture of normal photos, stitched into a 360 photo.
2. Upload 360 photos (iPhone or 360 camera); AI analyses them and builds the tour.
3. A video walkthrough becomes a walkable tour or 3D world (GIS, Blender, Unreal, Unity, or any working tool).
4. A floor plan alone becomes a 360 tour.
5. (From the GIS answer) Map/building: a building shell from map and RERA data, alone or added to a tour from modes 1–4.

Plus: research of competitors, repos, models, MCP servers, skills, X posts; a full feature list.

**User decisions (2026-12-15).**
- Creators: owners (self-serve), builders/developers, brokers/agents, and the 360Ghar team. All four.
- Scope: all modes in one plan.
- AR capture: iPhone (ARKit) first, Android (ARCore) next.
- Heavy 3D compute: our own serverless GPU worker first. World Labs Atlas comes later, behind the same provider interface, for AI restyle and fast 3D drafts only.
- Access to costly modes at launch: a free monthly quota per user, larger for agents, builders and the 360Ghar team. A credit ledger is built now so that paid packs can follow. No payment flow at launch.
- Capture app: release the 360 Tours app in the stores under the 360Ghar team. The 360Ghar app and 360ghar.com link to it ("Create 360 tour").
- "GIS" means three things: (a) a 3D walk inside the home (the 3D world from video), (b) a map anchor (GPS + heading) and a 3D exterior of the building and street, (c) a building shell made from map and RERA data when no plan or video exists.

**Research results that changed the plan** (details in appendices):
- World Labs Marble and its API shut down on 2027-01-08. Atlas accepts normal photos only (no 360, no video upload) and needs camera movement. So 360 photos and 3D worlds are two separate paths.
- The X post is not about World Labs. It shows iPhone photos → meshes in Blender. Research option only.
- The linked Teleport app takes 16 wide-lens shots and stitches in about 30 s. Its 3D feature used Marble.
- The capture code already uses the gyro-based OS rotation sensor with no compass (`orientation_engine.dart` sets `ReferenceFrame.arbitrary` → Android `TYPE_GAME_ROTATION_VECTOR`, iOS `.xArbitraryZVertical`). The weak points are: a guessed FOV (55°×69°), 1080p 16:9 frames, no white-balance lock, no feature-based alignment, 2048×1024 output, and no real-device test.

**Second review (2026-12-15) found these gaps:**
- The 360 Tours mobile app is not released: placeholder iOS Google client ID, bundle ID `app.agentpilot.tours360`, no in-app account deletion (App Store rule 5.1.1(v); backend has `DELETE /users/me`), no Hindi text.
- `360-vr` is not deployed (`360-vr/README.md` "Deploy": "has not been run"). No live listing has a linked tour yet.
- 360ghar.com (`360ghar-web-ui/src/features/property/{Gallery.tsx,VirtualTourPage.astro}`) and the 360Ghar app show a tour only through the property field `virtual_tour_url`. The backend never fills it from a linked tour.
- There is no builder role (`UserRole` = `user | agent | admin`). `ai_limit()` keys on the client IP, not the user.
- The web editor uploads through the API server (2048 px WebP, 50 MB cap). Only mobile uses presigned uploads.

**What exists today** (`360-tours/` repo, `web/` React + `mobile/` Flutter, backend in `360ghar-backend/`):
- Upload panoramas → tour; AI tour wizard (`POST /ai/tours/generate`), scene analysis, descriptions, hotspot suggestions, spatial linking, AI floor-plan sketch.
- Mobile guided capture with pose from phone sensors only. Stitch = pose-only reprojection, with OpenCV and cloud re-blend rungs. **Never tested on a real device** (`mobile/docs/exec-plans/active/phase-3-device-validation.md`).
- RoomPlan LiDAR scan exists but is not wired into tours (USDZ is only shared).
- Splat Lab / 3D viewer removed on 2026-10-21 (commit `2730399`) because backend routes were removed.
- Viewing: web Photo Sphere Viewer v5 (markers, gyroscope, stereo); mobile shows the web `/embed/:id` in a WebView; separate `360-vr/` WebXR Quest app (R3F) shows listings as orbs and walks rooms.

## Design calls (mine — correct any you disagree with)

1. **One tour model, many renderers.** The backend holds one tour model. Web (Photo Sphere Viewer), mobile (WebView of web), and VR (`360-vr`, WebXR) all read it.
2. **Two output types.** Modes 1–4 produce a *panorama tour* (scenes + hotspots + floor plan). Modes 3 and 4 can also produce a *3D world* (Gaussian splat or mesh). Mode 5 produces only a 3D world (building shell). A tour is valid with ≥ 1 scene **or** ≥ 1 ready `tour_worlds` entry; with no scenes, the viewer opens the 3D tab. Modes 1 and 2 do not make a 3D world: one 360 photo has no camera movement, and one photo per room is too sparse for a usable splat. They do get a depth map per scene (measure tool, estimated plan).
3. **Floor plan mode is geometry-first.** Parse the plan to metres → build a 3D model in Blender → render one 360 per room. Generative models only restyle on top of that geometry. All such output carries the label "AI visualisation — artist's impression".
4. **Blender, not Unreal or Unity, for the automatic pipeline.** Blender runs headless on Linux GPUs, is free, and is scriptable in Python. Unreal and Unity stay available for premium builder projects through their MCP servers (team tooling, Appendix E).
5. **Durable jobs in Postgres.** The existing `ai_jobs` table becomes a queue (claim with `SELECT … FOR UPDATE SKIP LOCKED`, lease, heartbeat, retry). A new Railway worker service runs CPU jobs and sends GPU jobs to the GPU worker. The database goes through the Supabase pooler (`app/core/config.py:20`), so `LISTEN/NOTIFY` is not safe. The worker writes progress to the job row; the `/ws/jobs/{id}` handler reads the row every 1 s and pushes changes. This also works with more than one API replica, which the in-memory WebSocket manager (`app/core/websocket.py`) does not. If Redis is live in production (`REDIS_URL`; today only cache and rate limit use it, and the cache default is `disk`), switch progress to Redis pub/sub.
6. **GPU worker = one Docker image on a serverless GPU provider** (my pick: Modal; the image stays portable to RunPod). It holds ffmpeg, COLMAP 4.2, gsplat, `@playcanvas/splat-transform`, Blender 5 (Python 3.13), OpenCV, LaMa, EgoBlur, DA-2, PanoVGGT. Only commercial-OK licences (Appendix E).
7. **Storage.** Cloudflare R2 holds originals and large binaries: full-size panoramas (8K–16K), panorama tiles, depth maps, input video (up to 4 GB, multipart), splats, GLB. Cloudinary keeps what it does today: the 4096 px web variant, thumbnails, and existing scene URLs. Reason: Cloudinary per-file and megapixel limits depend on the plan, and R2 has free egress. The sites already run on Cloudflare. All clients upload large files directly with presigned URLs; the web editor stops uploading through the API server.
8. **AI provider rule stays.** The backend rule is "Agnes only" (`360ghar-backend/AGENTS.md:189`). All vision and text calls go through `get_ai_provider`. If Agnes fails the floor-plan accuracy target (WS4), I bring a provider decision back to you.
9. **VR lives in `360-vr`.** It gets a direct tour route. The tours web viewer gets an "Enter VR" button that opens it. No second XR code base.
10. **Web guided capture is retired.** A browser cannot reach a full sphere, and today it makes one scene per raw photo. The page becomes "Capture with the app" (QR code + deep link).
11. **AR capture is not fixed on paper.** One native plugin takes the pose source and lens as parameters. A device spike that compares the modes picks the default (WS1 M1.0).
12. **Android gets an improved non-AR capture in Phase 1, and ARCore in Phase 5.** Reason: ARCore pose quality varies by phone maker (a Xiaomi update in June 2026 made the pose drift 13 m in 35 s), and high-resolution stills during ARCore are available only on high-end phones. A gyro + ultra-wide path with real lens data works on most Android phones in India now. ARCore then comes only for phones that pass a start-up self-test. If you want ARCore sooner, say so.
13. **AI vision calls use a downscaled copy.** Full-resolution originals will exceed the 25 MB download cap (`tour_ai/helpers.py:287`). Vision jobs read the 4096 px web variant, not the original.
14. **Entitlements by tier, not by role.** A new `tour_entitlements` row per user holds a tier (`free | agent | builder | team`) and the monthly grant. `agent` and `admin` roles map to tiers by default; an admin grants `builder`. The quota check is per user; `ai_limit()` stays as a per-IP burst limit.
15. **Workspace (your decision, 2026-12-15).** Work in place in each repo on the current branch `refactor/untangle-2026-12-15`. No worktrees, no new branches. Commit pending work first (all repos were clean), then commit as each step is done.
16. **A person confirms AI geometry.** Every AI result that changes geometry (positions, plan, hotspots) is shown as "estimated" until a person confirms it in the editor.

## Target architecture

```text
 Capture/inputs                    Backend (FastAPI)                         Viewers
 ─────────────                     ─────────────────                         ───────
 iOS AR capture ─┐                 API process ── ai_jobs queue ─┐            Web  /view /embed (PSV + tiles + Spark)
 360 photo upload├─ presign ──►    (routes, quota) │             ├─► Railway worker (CPU jobs, OSM massing)
 Video ──────────┤   (to R2)                       │             └─► GPU worker (Modal): stitch v3, COLMAP,
 Floor plan ─────┤                                 ▼                   gsplat, Blender, depth, blur, LaMa
 RoomPlan JSON ──┤                 Tour model v2 (Postgres) ──► R2 (originals, tiles, video, splats, GLB)
 Map / RERA data ┘                                              + Cloudinary (web variants, thumbnails)
                                                                         Mobile WebView of /embed
                                                                         VR   360-vr /t/:tourId (WebXR, Spark)
                                                                         360ghar.com + 360Ghar app via virtual_tour_url
```

**Tour model v2 (additive migration, nothing removed)**
- `scenes`: add `position_m {x,y,z}`, `heading_deg`, `floor_index`, `room_key` (all nullable); `assets` JSON (`original {url,w,h}`, `tiles {base_url, levels[{width, cols, rows}]}` (equirect tiles), `depth_url`, `fill_mask_url`, `variants[]` for style/day-night); `provenance` enum (`camera_360 | phone_stitch | rendered_from_plan | video_keyframe | ai_edited | ai_generated`); `capture_meta` JSON (method, device, pose source, quality metrics). Write the existing, never-written `scenes.vr_url` (`models/tours.py:139`) with the single 8192 px texture that `360-vr` loads.
- `tours`: add `source_mode` enum (`capture | upload | video | floor_plan | mixed | map`). Reuse `tour_locations` (has `latitude`, `longitude`, `elevation`) and add `heading_deg`. The "Enter VR" link is not stored: web builds it as `VITE_VR_BASE_URL` + `/t/:tourId`.
- New `tour_worlds`: `tour_id, kind (splat|mesh|dollhouse|massing|exterior), format (sog|spz|rad|glb), url, transform_4x4, geo_anchor (lat, lng, alt, heading), splat_count, provenance, status`.
- New `plan_models`: metric plan JSON (walls, openings, rooms in metres), `source (image|roomplan|video)`, `verified` flag, link to `floor_plans`.
- `hotspots`: add `auto_source (geometry|llm|manual)`.
- `ai_jobs`: add `queue (cpu|gpu)`, `attempts`, `lease_until`, `heartbeat_at`, `cost_credits`, `input_ref`.
- New `ai_credit_ledger`: `user_id, delta, reason, job_id, created_at`. New `tour_entitlements`: `user_id, tier, monthly_grant, granted_by`.

## Workstreams

### WS0 — Foundations (backend; runs in parallel with WS1 M1.0–M1.2 and WS7; blocks WS1 M1.3–M1.4, WS2, WS3, WS4, WS5, WS5b)

1. **Job queue + worker service.** Extend `app/services/tour_ai/jobs.py` with claim/lease/heartbeat/retry and start-up recovery of expired leases. New entry point (for example `worker.py`) as a second Railway service from the same Docker image. The worker must not start the in-process schedulers (blog, notifications, data hub) that the API process runs — set its config so they stay off. Move `helpers._track_background_task` callers (`background.py`, `stitch.py`) onto the queue. Keep `/ws/jobs/{id}` (`app/api/api_v1/endpoints/websocket.py`) and feed it from the job row (design call 5). Respect the DB pooler budget (`railway.toml`: `DB_POOLER_CLIENT_BUDGET=120`) — the worker gets its own small pool.
2. **GPU worker.** Code in a new top-level folder `360ghar-backend/workers/gpu/` with its own image (Python 3.13 for `bpy`) and its own tests; registered in `docs/repo-contract.json`. A thin adapter `app/services/compute/gpu.py` submits, polls and cancels (signed R2 URLs in and out; webhook back to the API). Per-job limits: video ≤ 10 min and ≤ 4 GB, plan ≤ 15 rooms, hard GPU timeout, cost logged on the job.
3. **Full-resolution images.** Today every server-side image upload without an `OPTIMIZE_SETTINGS` entry becomes WebP at 2048 px (`services/storage/service.py:70-75`, default `(2048, 80)` at `:138`). New panoramas go by presigned upload to R2 as originals. A `pano_derive` job makes the 4096 px web variant (reuse the uncalled `upload_scene_image`, `services/storage/processing.py:30`) and thumbnail in Cloudinary, the 8192 px VR texture in R2 (`scenes.vr_url`), and multi-level **equirect tiles** in R2 (the format that PSV `EquirectangularTilesAdapter` reads). Existing scenes keep their Cloudinary URLs.
4. **R2 storage** module next to `services/cloudinary/service.py`. Two buckets:
   - **Private** (originals, video, capture logs, job inputs): presigned single and multipart upload, short-lived signed read URLs for workers.
   - **Public** behind a custom domain (proposal: `media.360ghar.com`) for viewer files: tiles, VR texture, depth maps, splats, GLB. Keys start with a random tour prefix (not the tour id) and never change, so stored URLs (`scenes.vr_url`, `String(500)`) stay valid and CDN caching works. CORS for `tours.360ghar.com`, the VR host and `360ghar.com`.
   - Unpublish keeps the files (the random prefix keeps them unlisted). Tour delete removes every key under the prefix in both buckets and the Cloudinary folder (DPDP).
5. **Quotas.** `tour_entitlements` + `ai_credit_ledger` + a cost table per job type. Check and reserve credits when a job is queued; refund on failure. Add `ai_limit()` (`app/middleware/ai_limits.py`, per IP; tour AI routes skip it today) to every tour AI route as a burst limit. Out of quota → error envelope with a clear reason.
6. **Admin.** In `360ghar-admin-dashboard`: job list with status, time and GPU cost; tier grants; manual credit adjust; a review queue for flagged public tours (WS6). Sync its OpenAPI copy (E3).
7. **Provider interface** `app/services/tour_ai/world_providers/` with `SelfHostedProvider` now and an `AtlasProvider` slot for later.
8. **Schema v2 migration** (above) + OpenAPI regen + client sync (step E3). Register new modules and routes in `docs/repo-contract.json`.

### WS1 — AR-guided phone capture → 360 photo (iOS first)

- **M1.0 Spike and logger (gate for the rest).**
  - New plugin `mobile/app/packages/pano_capture/` (Pigeon: HostApi `startSession(plan, poseSource, lens)`, `captureTarget(id)`, `stopSession()`; EventChannel `poseUpdates` 30 Hz). Swift first.
  - Two iOS modes: **A** = ARKit world tracking + main lens + `captureHighResolutionFrame` (about 26 shots). **B** = ultra-wide via AVFoundation + CoreMotion `.xArbitraryZVertical` (about 14 shots). The existing `CaptureTargetPlanner` derives the shot count from the real K; it already snaps the top ring to the zenith (`capture_targets.dart:207-209`). We add one nadir shot. ARKit cannot use the rear ultra-wide, so B has no translation check.
  - Capture log per session: frames, 4×4 pose, intrinsics K, distortion, exposure, ISO, WB gains, timestamps, tracking state.
  - Offline replay harness in the backend (`scripts/replay_capture.py`) + stored fixtures. It contains the first version of the seeded stitch (Python `cv2.detail`: pose-seeded `BundleAdjusterReproj` with fixed intrinsics, GraphCut seams, MultiBand blend; built 2026-12-15, results in `docs/VERIFICATION_LOG.md`). M1.3 later turns it into the production job. In the spike, capture logs leave the phone through the share sheet (AirDrop to the Mac), because R2 upload comes with WS0.
  - **Synthetic fixtures with ground truth:** render pinhole frames from the 111 seed equirect panoramas (`seed_data/hardcoded/properties/*/equirectangular_images/`) with a known K, known rotations, and added pose noise (±1–5°). An agent can then test the stitch with no phone. These fixtures cannot show parallax (one centre); real captures cover that.
  - **Comparative gate** on a physical iPhone, same rooms, three captures each: A, B, and a tripod + nodal-slider reference. Measure rotation error against the reference, ARKit tracking state under pure rotation, capture time, and mean seam residual at 8192 wide. Starting targets (provisional, set again from the data): rotation error < 1°; tracking `normal` on ≥ 95 % of shots; median time ≤ 90 s (A) / ≤ 50 s (B). Note: a rotation-only alignment cannot remove parallax. At a 2 cm pivot error with walls at 1.5–2 m, expect about 13–17 px at 8192 wide (Appendix F formula). The tripod reference shows the floor for each room. The mode with the better residual-to-time trade-off becomes the default; the other stays as "Quick" or "Precise".
  - Runs on the current upload path (presign → scene → publish). No WS0 work is needed for M1.0–M1.2.
- **M1.1 iOS capture UX.** Keep the iOS 15.0 target. Gate mode A with `if #available(iOS 16, *)`; iOS 15 phones use mode B or the current capture. Capture instructions in English and Hindi (add `flutter_localizations`; the app has no l10n today). Native preview in a platform view; world-fixed target dots; painted coverage sphere; pivot ring (warn > 2 cm, block > 4 cm, measured over the last few seconds); auto-shutter at ≤ 3° aim and angular rate < 0.1 rad/s; AE/AWB lock; 50 Hz antibanding; nadir shot last (step back). Reuse `CaptureTargetPlanner` with a runtime `CameraProfile` from K (drop the 55°×69° guess when K is known), `frame_quality.dart`, session recovery (`capture_session_store.dart`), and the upload queue.
- **M1.2 On-device preview.** Reuse `panorama_geometry.dart` / `panorama_blending.dart` with per-frame K and full quaternion, at 4096×2048. Coverage map + low-resolution residual check → re-shoot prompts while the user still stands there. Move to Metal only if it takes more than 30 s.
- **M1.3 Cloud stitch v3** (GPU or CPU worker job `pano_stitch_v3`). Extend `SceneStitchRequest` (`schemas/tour.py`) with per-frame quaternion, position, K, distortion, exposure (additive). Pipeline: undistort → SIFT → pair mask from poses → reject pairs > 3° from the prior or without a homography → `BundleAdjusterReproj` (intrinsics fixed) per connected component, seeded by poses (keep unmatched frames at their seed pose) → equirect warp → `BlocksGainCompensator` → `GraphCutSeamFinder` → `MultiBandBlender` → LaMa nadir fill on a cube face with a stored fill mask → 8192×4096 original in R2 → `pano_derive` (web variant + tiles). Keep the quality gate in `stitch.py`. Hugin CLI as server-side fallback.
- **M1.4 Use the capture-session tables.** Mobile creates a `capture_session` and posts frames + poses to `capture_frames`. Finish the completion stub (`services/capture/sessions.py:380-417`): complete → enqueue `pano_stitch_v3` → create or replace the scene.
- **M1.5 Android interim** (same plugin, Kotlin): CameraX/Camera2 full 4:3 stills, runtime intrinsics (`LENS_INFO_AVAILABLE_FOCAL_LENGTHS`, `SENSOR_INFO_PHYSICAL_SIZE`), ultra-wide via zoom ratio < 1, AE/AWB lock, 50 Hz antibanding, mode B. Keep the existing pose source (game rotation vector through `flutter_rotation_sensor`) or read it natively in the plugin, so that pose and shutter time come from one clock. ARCore comes in Phase 5, with a device allowlist from a start-up self-test (reject if position moves > 10 cm while rotating in place).
- **Web:** replace `GuidedCapturePage.tsx` capture with the QR/deep-link handoff.

### WS2 — Upload 360 photos → AI tour v2

1. **Intake** (web and the tours app gallery picker; presigned upload to R2, WS0-3). Accept equirect JPEG/PNG/WebP/HEIC up to 16K. Read GPano XMP and the 2:1 ratio.
   - **iPhone Pano photos** (wide, not full sphere): accept them as *partial* scenes. Store the covered angles in `capture_meta` and show them with PSV `panoData` (cropped panorama). Offer "fill the rest with AI" as an opt-in `ai_generated` variant, never as the default.
   - **Insta360 `.insp`/`.insv` and dual-fisheye files:** detect them and show "Export as 360 photo from the Insta360 app first". Ricoh Theta and most 360 cameras already save equirect JPEG.
   - Folder upload, one photo per room.
2. **Per-scene pre-process job.** Level the horizon; EgoBlur faces and plates (on by default); nadir patch (brand logo or LaMa, masked); DA-2 depth map → `assets.depth_url`.
3. **Tour assembly job** (extend `generate_tour` in `background.py`):
   - Room type and title: existing `scene_analysis.py`.
   - Positions: PanoVGGT relative poses (one photo per room) or COLMAP spherical (dense sets) → `position_m` (scale from depth + 1.5 m camera height).
   - Hotspots by geometry: project each neighbour's position to yaw/pitch on the floor, `auto_source=geometry`. Fall back to the existing LLM doorway graph in `spatial.py` when poses fail.
   - Estimated floor plan: room footprints from depth + positions → `plan_models` (`verified=false`), shown as "estimated". Replaces the Pillow schematic (`floorplan_layout.py`) when poses exist.
4. **Wizard and editor** (`web/src/components/features/ai/AITourWizard.tsx`, `pages/tours/TourCreatePage.tsx`): cancel the job on close; retry failed uploads; block "Continue" with zero scenes unless the tour has a ready world (`TourCreatePage.tsx:546-548`, design call 2). The create chooser gets five cards: Capture with the app, Upload 360 photos, Video, Floor plan, Map/building. The editor gets a scene-position view on the floor plan (drag a scene to fix an estimated position) and a "Link to property" control (sets `tours.property_id`).
5. **Evaluation set:** the 111 seed properties (`seed_data/hardcoded/properties/`). Metrics: room-type accuracy, hotspot-link precision/recall against `tour.json`.

### WS3 — View everywhere (web, mobile, VR)

- **Web viewer** (`web/src/components/features/PanoramaViewer.tsx`, PSV 5.15 with its own three.js 0.185):
  - PSV `EquirectangularTilesAdapter` for scenes with tiles; progressive load (thumbnail → 4096 web variant → tiles); per-room loading. Old scenes keep the single image.
  - Move to PSV `VirtualTourPlugin` in `positionMode: 'manual'` when scenes have positions (arrows + directional transitions). Each link takes a yaw/pitch, which the backend already computes from `position_m` for geometry hotspots, so no lat/lng is needed. Keep marker hotspots for scenes without positions. New dependencies `@photo-sphere-viewer/virtual-tour-plugin` and `equirectangular-tiles-adapter`, pinned to the core version (5.15.0).
  - Floor-plan minimap with live position and heading (`components/features/FloorPlanOverlay.tsx`).
  - Measure tool from the depth map.
  - Provenance badges: "AI visualisation", "AI edited", "Verified capture".
  - "3D" tab: new `WorldViewer.tsx` in its own canvas: Spark for splats, three.js `GLTFLoader` + Draco for dollhouse, massing and exterior GLB. Pin one three.js version for Spark and PSV, or keep the 3D tab lazy-loaded so two copies never load on the same page.
- **VR (`360-vr`)**: deploy it first. Today it has only `netlify.toml`; use Cloudflare Workers like the tours web (`360-tours/web/wrangler.jsonc`, route `tours.360ghar.com/*`), on a new subdomain (proposal: `vr.360ghar.com`). New route `/t/:tourId` that opens a tour directly (today only property-linked tours, `src/lib/api.ts:62`). Keep one texture per scene (`scenes.vr_url`, 8192 px; fall back to today's 6144 px Cloudinary transform for old scenes), not tiles. Splat walk with Spark `SparkXr` (500K splat budget on Quest). Tours web shows "Enter VR" when `navigator.xr.isSessionSupported('immersive-vr')` is true and links to `VITE_VR_BASE_URL/t/:tourId`. Quest Browser, Vision Pro Safari and Android XR Chrome all use this one route.
- **360ghar.com and the 360Ghar app:** fill the property's `virtual_tour_url` (`models/properties.py:153`) from a linked tour:
  - **Link rule:** "Link to property" works only when the tour owner (`tours.user_id`) is the property owner (`properties.owner_id`) or an admin.
  - **Fill:** on publish, set `virtual_tour_url` to `https://tours.360ghar.com/embed/:id` only if the field is empty or already holds a `tours.360ghar.com` URL. Never overwrite another host's URL (for example a Kuula tour).
  - **Several tours on one property:** the most recently published wins; the owner can pick another in the editor.
  - **Clear:** on unpublish or delete, clear the field only if it equals this tour's embed URL, then fall back to another published linked tour if one exists.
  - 360ghar.com already renders the field (`Gallery.tsx`, `VirtualTourPage.astro`). The 360Ghar app adds the tours host to `lib/core/utils/tour_url.dart`. Both get a "Create 360 tour" link to the tours app (store link or deep link).
- **Mobile:** the tours app keeps the WebView viewer.
- **Embed:** any change to embed code updates `web/src/utils/embedCode.ts`, `mobile/.../embed_code.dart` and `docs/embed-parity-golden.html` together.

### WS4 — Floor plan → 360 tour

1. **Input:** plan image or PDF. Optional: declared carpet area, ceiling height (default 3.0 m), facing direction, style preset (for example Indian modern, minimal, premium), furnished or empty.
2. **`floorplan_parse` (CPU job).** Vision call through `get_ai_provider` → strict `PlanModel` JSON (walls, openings, rooms, metres). Scale from dimension labels or declared area. Checks: closed room polygons; total area within 10 % of declared carpet area. Extend `floor_plan_ai.py` and route the unrouted `analyze_floor_plan_ai` (`background.py:1050`). Pattern reference: the `Nyxera0x/blueprint` skill (MIT).
3. **Plan check (web).** Extend `FloorPlanEditor.tsx`: parsed walls and rooms over the image; drag walls, fix labels and sizes; "Confirm plan" sets `verified=true`. Render needs a verified plan.
4. **`floorplan_build` (GPU worker, Blender headless).** Extrude walls, cut doors and windows, floors, ceilings, skirting; materials from the style preset; furniture from a licensed library (CC0 + our GLBs) placed by room-type rules (bedroom, living, dining, modular kitchen, bathroom, balcony); sun from facing and time of day.
5. **`floorplan_render`.** Cycles equirect camera at each room's best point (1.5 m high), 8192×4096 denoised, plus depth; export a Draco GLB dollhouse → `tour_worlds(kind=dollhouse)`.
6. **Tour assembly.** Exact positions, hotspots from real door openings, exact floor-plan markers, `provenance=rendered_from_plan`, and the "artist's impression" label in the viewer and share page.
7. **Builder features.** Style variants per scene (`assets.variants[]`); clone to unit variants (mirror transform); day/night; place the unit at its floor inside the building shell from WS5b, so that balcony views and sunlight use the real height and facing.
8. **RoomPlan as a second input.** The LiDAR plugin room JSON (`packages/lidar_scanner`, today share-sheet only) maps to the same `PlanModel` (measured, `verified=true`) → same build, render and dollhouse. Upload the USDZ too.
9. **Later:** Atlas `atlasChisel` photoreal restyle on rendered depth, through `AtlasProvider`.
10. **Evaluation:** the 111 seed `floor_plan.png` files. Targets: room count exact on ≥ 80 %; room type correct on ≥ 85 %; total area within 10 % on ≥ 70 %. Miss → provider decision to you.

### WS5 — Video → walkable tour / 3D world

1. **Inputs.** (a) 360 video (Insta360 X4/X5 equirect MP4). (b) Phone video: in-app guided "Walkthrough" recording on iOS (ultra-wide, AE/AWB lock, walking-speed meter, ARKit pose side-car for scale). (c) Drone video for the exterior.
2. **Upload:** R2 multipart, resumable, new step kinds in the mobile upload queue (`core/upload/upload_queue.dart`); web uploader with resume.
3. **`video_to_tour` (GPU).** ffmpeg at about 2 fps + blur filter → COLMAP 4.2 (spherical camera for 360, sequential matcher, global mapper; ARKit poses as priors) → keyframes every 1.5–2.5 m + room centres → scenes with positions → hotspots by geometry → room labels via `scene_analysis.py` → floor plan from trajectory + depth.
4. **`video_to_world` (GPU).** gsplat training on the COLMAP result → floater clean-up → `splat-transform` → streamed SOG (LoD) + SPZ + glTF `KHR_gaussian_splatting` archive → `tour_worlds`. For phone video, also render equirect panoramas from the splat at each node, so that the panorama tour exists too.
5. **Drone video → `tour_worlds(kind=exterior)`** with a geo anchor from the drone GPS track (WS5b places it on the map).
6. **Targets (verify in a spike):** one 2BHK in ≤ 60 min and ≤ $3 GPU cost. Test input without a shoot: render a walk-through video from a WS4 Blender model (known camera path = ground truth).
7. **Later:** Atlas `posedImages2Splats` as a fast draft, through `AtlasProvider`.

### WS5b — GIS: map anchor, exterior, building from map data

1. **Map anchor** (built in Phase 1 with WS1 M1.4, because WS6 vastu needs it). Every capture stores GPS and compass heading once at the start, outside the AR session (`tour_locations` + new `heading_deg`). Indoor compass error is about 17°, so the editor shows a north arrow that the user can turn to fix it. Uploads read GPS from EXIF. The tour shows on the property map in the viewer.
2. **Building shell (`building_massing`, CPU job).** Inputs: property `latitude`/`longitude`, `floor_number`, `total_floors` (`app/models/properties.py:103-134`); RERA `rera_project_profiles` (`towers`, `floors`, lat/lng, `app/models/data_hub.py:770-800`); `zoning_data.max_height_m`. Steps: fetch the OSM building footprint at the point (Overpass, same queries as `360-vr/scripts/fetch-osm.mjs`) → height = floors × 3.0 m (or the OSM height tag) → extrude → highlight the unit's floor → neighbour buildings and roads within 300 m as low-detail context → GLB → `tour_worlds(kind=massing)` with a geo anchor. Show "© OpenStreetMap contributors" (ODbL). The "Map/building" create card runs this job for a property and makes a `source_mode=map` tour with no scenes (design call 2); on an existing tour it adds the world to that tour.
3. **When no footprint exists** (under-construction project): the builder draws the tower outline on a map in the web editor, or uploads the site plan (parsed like WS4).
4. **Combine.** The floor-plan unit (WS4) and the drone exterior (WS5) attach to the shell at the right floor and position. The viewer opens at the building, then "walk in" moves to the unit's first scene.
5. **VR.** `360-vr` already draws the OSM city. Place the massing and exterior there, so a buyer can go from the city model to the building to the flat.

### WS7 — Release the 360 Tours app (iOS first, Android next)

1. **Identity.** New bundle ID and Android application ID under Apple team `HMWGCVU4SV` (the team both `360-ghar-app` and the tours app use today, per `DEVELOPMENT_TEAM` in each `project.pbxproj`) and the 360Ghar Play account (proposed: `com.the360ghar.tours360`, same pattern as `com.the360ghar.ghar360` and `com.the360ghar.flatmates360`; final ID is your call at release). Real Google and Apple sign-in client IDs (replace the placeholder in `ios/Runner/Info.plist`). Before any signing work, check the inventory (`security find-identity -p codesigning`, `~/Library/Developer/Xcode/UserData/Provisioning Profiles/`) and never delete or move signing material (global `CLAUDE.md`).
2. **Store rules.** In-app account deletion screen calling `DELETE /users/me`. Permission texts for camera, motion, photo library and location (English + Hindi). Privacy labels. Deep links: iOS already declares `applinks:api.360ghar.com` (`ios/Runner/Runner.entitlements`) and `main.dart` already handles cold start; confirm the association file is served on that host for the new bundle ID, and add the matching Android app links.
3. **Channels.** TestFlight internal build as soon as step 1 is done (Phase 0), so the M1.0 spike runs on more phones; Play internal testing when M1.5 is ready; public release when WS1 and WS2 are done.
4. **Entry points.** "Create 360 tour" in the 360Ghar app (owner listing flow) and on 360ghar.com → store page or deep link into the tours app with the property id.

### WS6 — Feature backlog (from Appendix D gaps; reuse noted)

- **P1 (next after the modes; cheap, high value)**
  - WhatsApp-first sharing: per-recipient tracking links on the existing `/v/{code}` OG page; opens in analytics.
  - In-tour lead form and visit booking: reuse `endpoints/leads.py`, `visits.py`, `bookings.py`.
  - AI tour guide (English, Hindi, Hinglish; text + voice): reuse the assistant SSE `/api/v1/agent/chat` with tour context; TTS of `scene_metadata.narration_script`.
  - Measure tool and carpet-area check (RoomPlan vs declared RERA carpet area).
  - Vastu overlay: compass heading at capture start + existing `endpoints/vastu.py`.
  - "Verified capture" badge (provenance, GPS, time, no AI edits).
  - Heatmaps and time per room: existing `GET /tours/{id}/heatmap`.
  - Moderation before a self-serve tour goes public: a vision check for unsafe content and visible people or documents; flagged tours wait in the admin review queue (WS0-6).
- **P2**
  - AI staging and declutter consistent across the tour: reuse `design_studio.py` image model on cube faces with seam handling; `provenance=ai_edited`; buyer-side restyle toggle.
  - Live co-viewing: an agent leads the buyer; scene sync over WebSocket.
  - Construction-progress timeline for builders: dated captures at the same positions.
  - Tour → MP4 reel; Google Street View publishing; custom domains (`custom_domains` table exists).
- **P3:** ARCore on Android (allowlist); Insta360 SDK (NDA); native visionOS; portal syndication; partner API/MCP (backend already serves `/mcp`).

## Order of work

| Phase | Content | Runs in parallel with |
|---|---|---|
| 0 | WS0 foundations | WS1 M1.0–M1.2 (spike, iOS capture UX, on-device preview — on the current upload path); WS7 steps 1–2 and TestFlight internal |
| 1 | WS1 M1.3–M1.5 (cloud stitch v3, capture sessions, Android interim); WS5b step 1 (map anchor); WS2 upload → AI v2 | WS7 Play internal testing |
| 2 | WS3 viewing (tiles, minimap, `360-vr` deploy + route, 360ghar.com/app link); WS6 P1 sharing, leads, moderation | WS7 public release |
| 3 | WS4 floor plan → tour (builders) | WS5b steps 2–3 (building shell, builder fallback); WS6 P1 rest |
| 4 | WS5 video → tour / world | WS5b steps 4–5; WS6 P2 |
| 5 | ARCore, Atlas provider, WS6 P2/P3 | — |

**First session after approval:** E0 (worktrees), E1 (save research and design to the repo), then the WS1 ExecPlan, then build WS1 M1.0: plugin skeleton, capture logger, synthetic fixtures, replay harness. The WS0 ExecPlan follows in the same session or the next.

## Execution steps (repo duties)

- **E0.** Per design call 15: check `git status` in each repo and commit pending work. Run the baseline tests of the touched app before the first change; report failures before going on.
- **E1.** Move Appendices A–F to `360-tours/docs/research/2026-12-15-tours-v2-research.md`. Write this design to `360-tours/docs/design/2026-12-15-tours-v2-design.md`. Offer the research as a private shareable page.
- **E2.** Before each workstream: write its detailed plan (superpowers:writing-plans) in the repo's own format — mobile `mobile/docs/exec-plans/active/` (per `mobile/docs/PLANS.md`); backend per `docs/contribution-contract.md`, with new modules and routes in `docs/repo-contract.json`; web under `web/docs/`.
- **E3.** Backend first. Regenerate `360ghar-backend/docs/openapi.json` (`uv run python scripts/generate_openapi.py`), then sync `360-tours/web/openapi`, `360-vr/openapi`, `360ghar-admin-dashboard/openapi` (each: `npm run api:sync && npm run api:types`), `360ghar-web-ui` (`pnpm api:sync && pnpm api:types`) if property fields change, and mobile DTOs (`mobile/app/lib/core/models/api_dtos.dart`).
- **E4.** Keep `docs/FEATURES_AND_USER_FLOWS.md`, `docs/VERIFICATION_LOG.md`, mobile `docs/generated/feature-map.md` and `QUALITY_SCORE.md` current. Move the finished phase-5 plan to `completed/`. Remove stale Splat Lab mentions (`360-tours/README.md:5`, mobile `viewer_screen.dart:44` `'3d'` mode, backend `.wiki/`). Fix the `spatial-360-tour` skill: point it at `360ghar-backend/seed_data/hardcoded/properties/` and the v2 fields (positions, provenance).
- **E5.** Git: account `saksham1991999` only, current branch, commit after each finished step (your instruction), `github.com-personal` remotes, no push unless you ask (workspace `AGENTS.md`).

## Verification

- **Backend:** `uv run pytest` for queue claim/lease/recovery, quotas, schema v2, R2 presign. Never point `TEST_DATABASE_URL` at hosted Supabase. `uv run ruff check app/`, `uv run mypy app/`.
- **Stitch:** synthetic fixtures from seed panoramas (known poses):
  - Seed noise ±2° (inside the 3° gate of M1.3) → recovered rotation error < 0.5°, coverage ≥ 98 %, pixel error against the source panorama below a set limit.
  - Seed noise ±5° on some frames → those pairs are rejected, the frames keep their seed pose, and the quality metrics flag them (no silent bad alignment). Real replay fixtures → mean seam residual at 8192 wide no worse than the tripod reference of the same room plus a margin set in M1.0. The quality gate refuses bad output.
- **Evaluations:** WS2 and WS4 metrics on the 111 seed properties, recorded in `VERIFICATION_LOG.md`.
- **GPU worker:** container smoke tests per job type on tiny fixtures (5-frame COLMAP, one-room plan at low samples); time and cost logged per job.
- **Mobile:** `flutter analyze`, `flutter test`, `./scripts/check_docs_harness.sh`, `dart run scripts/check_architecture.dart`; plugin tests with a fake platform. **ARKit does not run in the simulator.** An agent tests through replay fixtures; you run the device matrix (`phase-3-device-validation.md` tables, Appendix F) on physical iPhones.
- **Web:** `npm run type-check`, `npm run lint`, `npm run test:run`, `npm run test:e2e` (tiles, minimap, VR button, provenance badges, embed golden).
- **360-vr:** `npm test`; `?emulate` Quest 3 emulator on `/t/:tourId`; you confirm on a real Quest.
- **360ghar.com and 360Ghar app:** a published tour linked to a test property appears in the property gallery on 360ghar.com (`pnpm test`, `pnpm test:e2e`) and plays in the 360Ghar app WebView (`fvm flutter test`; manual check on the iPhone 18 Pro simulator).
- **Release (WS7):** `flutter build ipa` and `flutter build appbundle` succeed with the new IDs; you sign and upload. Account deletion works against a test account.
- **End to end:** one real Gurugram property per mode (capture, upload, video, floor plan, map/building), viewed on web, iPhone, Android and Quest 3.

## Risks and open items

- ARKit pure-rotation tracking quality and no ultra-wide in ARKit (re-check on iOS 26). M1.0 decides.
- Cost of public R2 delivery and Cloudinary variants as tour count grows (both logged per tour from WS0).
- DB pooler budget with a second service.
- Unpublish does not revoke public files (WS0 step 4). The random prefix keeps them unlisted, but it is not access control: a viewer who saw the URLs, or a CDN cache, can still load the VR texture, tiles and worlds after unpublish. Cloudinary scene images behave the same today. Decide before WS3 (Phase 2) serves R2 files to viewers whether unpublish moves or deletes the public keys.
- Agnes accuracy on plan parsing (WS4 target), under the Agnes-only rule.
- RERA advertising rules for rendered (not real) flats — legal check of the label wording before launch.
- Privacy of owner interiors: no third-party provider that trains on our data (Atlas only with paid opt-out). India's DPDP Act 2023: consent text at capture and upload, face/plate blur on by default, and full delete of a tour's files (R2 + Cloudinary) when the owner deletes it.
- App Store review of the tours app (camera, motion, location use; account deletion; AI-generated content disclosure).
- Spark and PSV each bring three.js; two copies on one page cost memory on phones (WS3 mitigation).
- OSM footprints are missing or wrong for many new Gurugram towers; the builder fallback (draw or upload a site plan) must exist from the first release of WS5b.
- Every [U] claim in the appendices is unconfirmed.

**What you need to provide:** a GPU provider account (Modal or similar) with a monthly spend cap; Cloudflare R2 (two buckets, keys, and a media subdomain); a 360ghar.com subdomain for `360-vr`; App Store Connect and Play Console access for the tours app; physical iPhones (one without ultra-wide, one 11–15, one Pro with LiDAR), a tripod with a panoramic nodal slider (for the M1.0 reference), and a Quest 3 for tests; free-quota numbers per tier before launch.


