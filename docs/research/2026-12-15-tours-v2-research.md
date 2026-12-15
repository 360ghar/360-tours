# 360 Tours v2 — research (2026-12-15)

> Supports [`docs/design/2026-12-15-tours-v2-design.md`](../design/2026-12-15-tours-v2-design.md). Claims are dated 2026-12-15; re-check [U] items before relying on them.


Tags: **[V]** read on a primary source; **[U]** secondary source or inference. Treat every [U] as an open item, not a fact.

## Appendix A — Repo findings (code, not docs)

**Backend (`360ghar-backend/`)**
- Tour routes: `app/api/api_v1/endpoints/{tours,scenes,hotspots,floor_plans,capture,upload,public,ai,websocket,dashboard}.py`; share/OG `app/api/share.py` (`/v/{code}`). Registered in `app/api/api_v1/api.py:126-139`.
- Tables (`app/models/tours.py`, `app/models/capture.py`): `tours`, `scenes`, `hotspots`, `floor_plans` (markers JSON), `ai_jobs`, `media_files`, `tour_analytics_events`, `tour_likes`, `tour_locations`, `custom_domains`, `capture_sessions`, `capture_frames` (pose JSON).
- Scene image fields (`models/tours.py:137-141`): `image_url` (one equirect), `thumbnail_url` (512 px), `vr_url` (never written), `scene_metadata` (`schemas/tour.py:625`: initial view, camera, GPS, EXIF, room_type, caption, narration_script). No tiles, cubemaps or depth.
- Capture enums (`models/enums.py:550-565`): tracking `none|imu_pdr|arkit|arcore`; mode `multi_yaw|equirect|video_spin`. Metadata only.
- AI services `app/services/tour_ai/`: `helpers.py` (Semaphore(5), `asyncio.create_task`), `jobs.py` (AIJob + WS push), `scene_analysis.py`, `hotspot_suggestions.py`, `spatial.py` (LLM doorway → two-way graph), `background.py` (`generate_tour`, `optimize_tour`, `spatial_connect_existing_tour`, `analyze_floor_plan_ai`), `floor_plan_ai.py` (vision reads plan → rooms → markers), `stitch.py` + `panorama.py` (numpy pose blend 2048×1024, 60 % coverage gate, OpenCV fallback, Semaphore(1), 32 frames, 300 s), `daytona_service.py` (off). `services/tour/floorplan_layout.py` = Pillow schematic for `/floor-plans/generate` (sync, no AI job).
- AI provider: Agnes only (`services/ai/providers/agnes.py`, `agnes-3.0-flash`, `agnes-image-2.5-flash`). Gemini only in Daytona sandbox and embeddings.
- **Jobs: no queue, no worker, no GPU, no recovery.** One Railway web process (`railway.toml`, `Procfile`), in-memory WS manager (`app/core/websocket.py`).
- Storage: Cloudinary only (`services/cloudinary/service.py`, folders in `services/storage_paths.py:11`). 50 MB/file. **Server-side uploads are re-encoded to WebP at 2048 px max** (`services/storage/service.py:136-145`) — web editor uploads and `/ai/tours/generate` lose resolution. Presigned path (mobile) keeps originals.
- Unrouted / unused: `optimize_tour`, `analyze_floor_plan_ai`, `suggest_tour_hotspots`; `storage.upload_scene_image` (4096 px) has no callers; `vr_url` never written.
- Stub: capture-session completion (`services/capture/sessions.py:380-417`) marks ready with no tour and no stitch.
- No credits, plans or quotas for tours. Tour AI routes skip `ai_limit()` (`app/middleware/ai_limits.py`). Razorpay is used for bookings only.
- 3D leftovers: none in `app/`. Migrations `20260715000001_splat_jobs.sql`, `20260913000001_drop_splat_jobs_quarantine.sql`. Stale docs in `.wiki/`.
- Seed data: `360ghar-backend/seed_data/hardcoded/properties/` — 111 properties, each with `equirectangular_images/`, `floor_plan.png`, `tour.json` (v3–v7). Evaluation set for modes 2 and 4.

**Web (`360-tours/web/src`)**
- Renderer `components/features/PanoramaViewer.tsx` (PSV 5.15.0 installed, three 0.185.1; Markers, Gyroscope, Stereo). Crossfade scene change (:524-580). No tiles/cubemap adapters.
- VR: `isSessionSupported('immersive-vr')` checked (:339-347) but no session started. Stereo plugin = phone split-screen, not WebXR.
- Floor plan: `FloorPlanOverlay.tsx` (viewer), `FloorPlanEditor.tsx` (editor). Embed protocol `types/embedMessages.ts`.
- Web guided capture (`pages/tours/GuidedCapturePage.tsx:792-810`) makes one scene per raw frame, unstitched — broken output.
- Planned, not built: `docs/features/vr-webxr-support.md`, `docs/roadmap/future-features.md` (nadir patch, measurement, face blur, MP4 export, staging, Street View, dollhouse), `docs/ai-features/tech-stack.md` (job queue + quotas).

**Mobile (`360-tours/mobile/app/lib`)**
- Capture: `features/capture/{domain,presentation,data}`; stitch `domain/stitching/{panorama_geometry,panorama_blending,panorama_quality,stitcher_service}.dart`.
- Plugins (iOS only): `packages/lidar_scanner` (RoomPlan → USDZ + room JSON, measurements; share sheet only), `packages/insta360_capture` (SDK not linked).
- iOS deployment target 15.0 (`ios/Podfile:2`). ARKit `captureHighResolutionFrame` needs iOS 16.
- Spatial job after publish exists (phase 5, done, file still in `active/`).

**Other repos**
- `360-vr/`: loads `GET /public/tours/{id}` (`src/lib/api.ts:62`), immersive tour in `src/tour/TourView.tsx`. Only reaches tours linked to a property; no direct tour-id route.
- `360-ghar-app/`: no 360-tours integration; plays `virtual_tour_url` in a WebView with a Kuula host allowlist (`lib/core/utils/tour_url.dart`). Backend never fills `virtual_tour_url` from a linked tour.
- Repo skill `360-tours/.claude/skills/spatial-360-tour/` (manual tour.json builder + overlay check script). Its `web/seed_properties/` path is broken.

## Appendix B — Source checks (the three links)

**World Labs** [V unless marked]
- **Marble and its API shut down 2027-01-08**; credit purchases ended 2026-12-08 (docs.worldlabs.ai/discontinuation). Do not integrate. Community "World Labs MCP" repos wrap Marble — avoid.
- **Atlas** (worldlabs.ai/atlas; docs.atlas.worldlabs.ai): REST `https://api.atlas.worldlabs.ai/api/v2`, header `WLT-Api-Key`, `Idempotency-Key`; `POST /tasks:{name}` → Operation; poll `GET /operations/{id}` or signed webhooks. SDK `@worldlabsai/client` (Node 24), CLI, official MCP (`https://api.atlas.worldlabs.ai/mcp`), skills repo `worldlabsai/skills` (Apache-2.0).
- Inputs: perspective stills only. No video upload; no equirect. Needs camera translation; pure-rotation input fails (scale 0/NaN). `images2PosedRGBD` 1–64 images/call; `posedImages2Splats` 2–512 frames; `atlasChisel` = depth + masks + prompt (restyle a blockout render).
- Outputs: SPZ splats, GLB mesh with colliders, posed RGB-D, video. Views on fixed grids ≤1280×720.
- Accuracy: "can invent uncaptured areas"; dimensions not guaranteed.
- Cost: 1,000 credits = $1. Refined splat $5 (15–30 min). Draft $0.50 (~30 s). Other tasks priced behind login. Rate limits "to be announced"; over-cap tasks are refused, not queued.
- Licence: paid API owns outputs, commercial OK; free/trial outputs non-commercial. Trains on customer content unless paid opt-out. 30-day termination clause. Reported AMD acquisition [U]. India availability unknown.
- Viewer: Spark (MIT, three.js), Spark 2.x streaming `.RAD` LoD, `SparkXr` for WebXR; budgets 500K splats Quest, 750K Vision Pro.
- Showcase "Spatial Blueprints": floor plan → AI images → splats → Babylon WebXR [V, no accuracy notes].

**X post @abspawnd/status/2125098862620889308** (read via fxtwitter API) [V]
- Not about World Labs, Atlas or 360. "iPhone photos → 2000+ separate 3D meshes" (wet lab, SF). No splats ("messy topology"); novel-view augmentation (GEN3C [U]); mesh 30–35 min, textured ~1 h. Screenshots show Blender, 1,190 objects. No code shared. Research option only.

**Teleport: 360° Camera (HDReye, id6476905405)** [V]
- 16 shots with the wide-angle lens since v3.0 (Nov 2024); stitch ~30 s (was 51 shots, 3 min). Equirect JPEG; resolution not published. Street View publish with face blur; Vision Pro viewer.
- World Labs integration v3.4 (Feb 2026): 16 ultra-wide photos → stitch → 3D via API, "about $1 per generation" (founder post). Splat download v3.4.4.
- IAP: Pro $6.99, Explore in 3D $9.99, Pro $39.99. 4.3★ US (611), 4.5★ IN (142). Complaints: paywall, watermark, blurry ultra-wide, misalignment, failed stitches.
- Note: "Teleport (TabTab)" in Appendix C is a different app.

## Appendix C — Competitors and India pricing (condensed)

**Closest to the four modes**
- Matterport (CoStar): phone/360/LiDAR capture; Property Intelligence (room labels, measures, schematic plan, report); Defurnish; Genesis restyle (preview). ~$108/mo for 10 spaces [U].
- Zillow 3D Home/Showcase: free phone capture; interactive plan needs a 360 camera; buyer-side AI restyle (Sep 2025); SkyTour drone splat; MLS sync.
- Realsee: phone/360/LiDAR; "Pano to 3D"; credits ~$2.65–3 per tour-month; live 3D call; developer platform for AI agents.
- Giraffe360: robotic LiDAR camera + camera-free plan; AI Enhance (staging, declutter, twilight); AI-edit watermark.
- Asteroom: $110 phone kit → dollhouse + plan; $59/tour.
- **Splat Tour** (Barcelona): one ultra-wide phone video per floor → 360 views + splat moves + auto 2D plan in <2 h; per-room loading; WhatsApp share; €19/29/89 per month. Direct video-to-tour competitor.
- Real Horizons Spatial Studio: phone/360/drone video → splat tour; $0–149/mo.
- SpAItial Echo-3 (Oct 2026): short iPhone video → metric splat/mesh with generative fill; enterprise API for real estate.
- Floor plan → tour: Getfloorplan ($45/plan, 24 h, API), PropLine AI (Dubai off-plan), Coohom, Planner 5D, RoomSketcher, Collov [mostly U].
- AI guides in tours: Path (voice/text guide, 42 languages, intent scoring), 360tours.studio, RhinoAgents (WhatsApp), EyeSpy360 (avatars, live viewings).
- Phone-only capture: Travvir (₹299/mo, India), Vistura (browser), TeliportMe, Pedra, Vizion360, Sphere, Polycam 360 (on-device stitch + SD pole fill [U]).
- Tier 2: Polycam, Splat Labs, Ricoh360 Tours, Kuula, CloudPano, iGUIDE, Panoee, 3DVista, Pano2VR 8, Immoviewer, Floorfy, Metareal, Cupix, CubiCasa, magicplan, Scaniverse, KIRI, Varjo Teleport, SeekBeak.

**India**: NoBroker (walkthrough videos, video calls); MagicBricks owns PropViz (BlueTickVR/Convrse, Gurugram) — builder walkthroughs, quote-only; Square Yards owns PropVR (project services for DLF, Lodha, Prestige); 99acres owner plan ₹899; studios sell CGI walkthroughs. Hindi voice agents (DreamX, IndiaCalling) call leads; none guides inside a tour.

**India pricing**: DIY ₹299/mo (Travvir). Studios ₹4,900–80,000 per tour; Heritage India 360 ₹9,999–69,999 + ₹4,999/yr hosting, floor plan +₹6,000, dollhouse +₹10,000. Matterport resellers ~₹10/sq ft (min ₹10,000). Builder projects ₹2–50 lakh [U]. WhatsApp is the main agent channel [U].

## Appendix D — Feature inventory and white space

Have (360G) / competitor-only / gap. **Gaps (no competitor does it well):**
1. Video-to-tour for India: INR, Hindi UI, Android-first, per-room loading, WhatsApp delivery.
2. Self-serve floor plan → off-plan tour: RERA plan upload, per-unit INR price, clone to unit variants, live inventory, "artist's impression" label.
3. Carpet-area check in the tour: RoomPlan measure vs declared RERA carpet area.
4. Vastu overlay in the tour: compass heading at capture → room directions.
5. Hindi/Hinglish conversational guide inside the tour with WhatsApp handoff.
6. Staging that stays consistent across the whole tour; buyer-side restyle; Indian interior styles.
7. Quality-gated AR capture + generative pole fill.
8. Construction-progress timeline for buyers.
9. Broker sharing: rebrandable links, per-recipient open tracking.
10. "Verified capture" badge: GPS, time, unedited; AI edits disclosed.

**Full inventory (grouped):**
- Capture: 360-camera import; phone guided 360; AR targets + auto-retake; live quality score; phone kit; RoomPlan LiDAR; own LiDAR camera; phone video → plan; phone video → walkable tour; 360 video → tour; drone → 3D exterior; 2D plan → 3D/360; text/image → world; flat photos → 360; on-device processing; Android parity; done-for-you service.
- Processing/AI: auto stitch + HDR; enhancement; room labels; measurements; auto floor plan; dollhouse without LiDAR; listing description; property report; hotspot suggestions (360G only); defurnish; 2D staging; 360 staging; tour-wide consistent staging; buyer restyle; twilight/sky; generative fill; splat LoD streaming; AI-edit disclosure; auto video; privacy blur; CAD/BIM/E57 export; RERA carpet area; vastu.
- Editing: hotspot editor; plan wall editing; nadir patch; white label/custom domain; 3D objects; shoppable tags; measure tool; multi-language; team workspaces; API/SDK/MCP; clone across unit variants.
- Viewing: browser viewer; WebXR VR; dollhouse; plan with live position + heading; free-roam splat; 360 + splat hybrid; minimap/compass; AR portal; Vision Pro; day/night; audio/voice-over; per-room loading; password/private; construction timeline.
- Engagement: live co-viewing call; scripted narration; conversational AI guide; avatar presenter; lead forms; booking in tour; buyer-intent scoring; business card; rewards; WhatsApp share + chat handoff; Hindi guide.
- Analytics: views/visitors/locations; gaze heatmaps + time per room; per-recipient open tracking; Google Analytics.
- Distribution: portal/MLS sync; Street View / Google Business; embed + QR; CRM; construction tools; Indian portal integration.
- Business: free tier; pay per active tour-month; per tour / per sq ft; credits; hardware subscription; one-time licence; developer project packs with inventory; INR self-serve; co-broker links with attribution.

## Appendix E — Building blocks (licence-checked)

**Commercial-OK core**
- Poses/SfM: **COLMAP 4.2** (BSD-3; 4.1 added equirect cameras + `panorama_sfm`; GLOMAP merged in as global mapper).
- Splat training: **gsplat** (Apache-2.0) — use in our worker; **LichtFeld Studio** (GPL-3.0, server-side only; equirect cameras, exports SOG/SPZ/GLB/RAD, built-in MCP); **Brush** (Apache, WebGPU, Mac dev).
- Feed-forward (commercial weights only): `facebook/map-anything-apache`, `VGGT-1B-Commercial` (gated), Depth Anything 3 BASE/SMALL/METRIC/MONO (Apache). HY-World 2.0 (Tencent licence; India allowed; >1M MAU needs licence).
- Splat delivery: **@playcanvas/splat-transform** (MIT; SOG, streamed SOG LoD, SPZ, GLB); **SPZ** (MIT); **Spark 2.4** (MIT, three.js, WebXR); SuperSplat (MIT editor). glTF **KHR_gaussian_splatting ratified 2026-09-03** — archive/exchange format.
- 360 pose/depth: **PanoVGGT** (MIT code+weights; poses + depth from unordered equirects); **DA-2** (Apache, 360 depth); DA3-METRIC on cube faces.
- Detection/blur: Grounding DINO (Apache); **EgoBlur** (Apache, faces + plates).
- Inpaint: **LaMa** (Apache) for nadir and small holes on cube faces. FLUX.2-klein-4B (Apache) as base for own 360/edit LoRA.
- Floor plan: vision-LLM → strict JSON (pattern: `Nyxera0x/blueprint` Claude skill, MIT); Blender headless worker (`bpy` 5.3 needs Python 3.13 → separate container); Cycles equirect camera; Infinigen (BSD-3), Holodeck (Apache) for furnishing ideas; SpatialGen (code MIT, weights OpenRAIL-M).
- Stitching: OpenCV detail API (BundleAdjusterReproj with fixed intrinsics seeded by poses — `BundleAdjusterRay` refines focal length whatever the refinement mask says, found 2026-12-15; pair mask, GraphCut seams, MultiBand, BlocksGain). `opencv_dart` wraps only high-level `Stitcher`. Hugin CLI (GPLv2) seeded pipeline as server fallback.
- Viewers: PSV 5.15 (tiles adapters, VirtualTour); R3F 9.8 + @react-three/xr 6.6 + Spark for XR; PlayCanvas/SuperSplat viewer; Pannellum JSON as reference.
- MCP/skills (internal tooling): Atlas MCP + `worldlabsai/skills`; Blender Lab MCP (official, GPL); `ahujasid/mcp-for-blender` (39k★); LichtFeld MCP; Unity `CoplayDev/unity-mcp`; Unreal `ChiR24/Unreal_mcp`; `cloudinary/mcp-servers`; fal + Replicate hosted MCP. None for COLMAP or Skybox.

**Avoid (non-commercial or dead):** DUSt3R, MASt3R, MUSt3R, CUT3R, Fast3R, Pi3 weights, original VGGT weights, DA3 GIANT/LARGE, MoGe-2, UniK3D, CubiCasa5k, SceneScript, SALVe, FLUX.1-dev, FLUX.2-klein-9B, Inria 3DGS rasterizer, InstantSplat (bundles NC deps), DiT360 (loads FLUX.1-dev), GaussianSplats3D (unmaintained), Marzipano (archived), Marble API (shutting down). Genie 4 = 720p stream, no persistent 3D — not usable.

## Appendix F — Phone 360 capture numbers

- Products: Google Photo Sphere removed (Pixel 8, 2023) [U]; Street View app ended 2023 [U]; Teleport 16 shots wide lens [V]; Matterport phone: 6 ultra-wide shots (simple) or 18 (3 rings) [U]; Zillow: video + IMU + optical-flow parallax warp [U]; Polycam 360: on-device 15–20 s, SD fills poles [U].
- Pose: Android `TYPE_GAME_ROTATION_VECTOR` (no magnetometer) [V]; iOS CoreMotion `.xArbitraryZVertical` [V]. Indoor magnetometer heading error ~17° RMSE [U].
- ARKit: `ARCamera.transform` (6DoF) + `intrinsics` [V]; `captureHighResolutionFrame` iOS 16, 12 MP from Wide camera, set `recommendedVideoFormatForHighResolutionFrameCapturing` [V]; exposure/WB lock via `configurableCaptureDeviceForPrimaryCamera` (nil without ultra-wide) [V]. **ARKit cannot use the rear ultra-wide** (Apple forum 2022) [V] — re-check on iOS 26. VIO start degrades under pure rotation [U].
- ARCore: `Camera.getPose()`; shared camera for stills, 12 MP only on high-end [V]; OEM VIO faults (issue #1779: Xiaomi pose drift 13 m in 35 s) [V].
- Intrinsics without AR: iOS `videoFieldOfView`, `lensDistortionLookupTable`; Android `LENS_INFO_AVAILABLE_FOCAL_LENGTHS`, `SENSOR_INFO_PHYSICAL_SIZE` [V].
- Flutter: `camera` preset `veryHigh` = 16:9 crop (~41°×67° on 26 mm, not 55°×69°) [V/calc]. AR plugins stale or lack high-res capture [V] → write a native plugin (Pigeon HostApi + EventChannelApi; platform view preview).
- Shot plans (calc, portrait, 30 % overlap): **A** main lens + ARKit: 10 / 7 / 7 / zenith / nadir = 26 shots, 65–90 s. **B** ultra-wide + gyro: 6 / 4 / 4 = 14 shots, 35–50 s.
- Parallax: at 8192 px width, error ≈ 1304·b/Z px. 1 cm at 1 m = 13 px. Body rotation (~22 cm) = ~285 px. Warn > 2 cm, block > 4 cm (windowed, not absolute).
- Settings: lock AE/AWB; 50 Hz antibanding (India); pin one physical lens; no stabilisation; meter 3–4 horizon directions, lock ~0.7 EV under mean.
- Split: on device = pose reprojection 4096×2048 + coverage map + low-res ORB residual → re-shoot while standing. Cloud = SIFT, pose-predicted pair mask, reject pairs > 3° from prior, `BundleAdjusterReproj` (intrinsics fixed) seeded, keep unmatched frames at seed pose, BlocksGain → GraphCut → MultiBand, LaMa nadir with stored fill mask → 8192×4096.
- Resolution ceiling ≈ 2π·fx: 12 MP main ~19K px; ultra-wide ~9.5K; current 2048 output wastes most of it.
- Device matrix: iPhone SE 3, 11, 13, 15, 16 Pro; Pixel 8a, Galaxy A35, S24, Redmi Note 13/14, 4 GB budget phone. Tests: body rotation, blank walls, tiles/jaali, glossy floors, bright windows, 50 Hz banding, fans/people, low light, VIO faults, lens switching, EXIF orientation, heat/memory/background, poles. Ground truth: tripod + nodal slider.
