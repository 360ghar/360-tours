# Generated feature map

Inventory of `app/lib` for agent navigation. Update when features are added, renamed, or removed.

## core (`app/lib/core/`)

| Path | Role |
|------|------|
| `api/api_client.dart` | Owner-scoped Dio requests and JWT renewal |
| `api/api_exception.dart` | `ApiException` read from the error envelope, `describeError` |
| `api/backend_api.dart` | Typed backend endpoints |
| `api/backend_api_v2.dart` | Capture sessions, upload tickets, scenes, image jobs and assembly |
| `api/r2_transfer.dart` | Signed streaming PUT of one file or a byte range |
| `env.dart` | dart-define config |
| `models/api_dtos.dart` | Typed response DTOs (`CursorPage`, `TourDto`, `HotspotDto`, `AiJobSnapshotDto`, ...) |
| `models/capture_session_dtos.dart`, `models/intake_dtos.dart` | Capture, private inputs and attachment responses |
| `models/pipeline_result.dart`, `models/wire_object.dart` | Job results and strict JSON reads |
| `models/upload_state.dart` | Typed progress and safe actions for guided and gallery jobs |
| `models/models.dart`, `models/room.dart` | Shared domain models and the room model |
| `models/wire_enums.dart` | Generated wire enums (`tool/gen_enums.py`); an unknown value reads as null |
| `providers.dart` | DI seams (also `documentsDirProvider`, `localStoreProvider`, overridden in `main.dart`) |
| `repositories/repositories.dart` | Auth/Asset/Share contracts |
| `router.dart` | go_router; the router's auth state (`authNotifierProvider`, `AuthNotifier.settledUser`) |
| `deep_links.dart` | Deep-link parser (`DeepLinkIntent`: `OpenAssetIntent`, `CreateTourIntent`), `deepLinkLocation`, browser URL (a `tours/…` link is rebuilt, never returned) |
| `deep_link_coordinator.dart` | Link rules: pending link while signed out (last wins), create → push `/capture` (not while a capture is open), owned tour → go, else browser; a repeat of the last link within 2 s does nothing |
| `app_deep_links.dart` | Wires the coordinator to the router and its auth state (used by `main.dart` and the router test); `captureOnStack` |
| `storage/intake_drafts.dart`, `storage/intake_manifest.dart` | Private selections, durable handoff, interrupted save recovery and owner-scoped cleanup |
| `storage/local_store.dart` | JSON collections on disk, quarantine and restore |
| `storage/account_caches.dart` | Empties the image caches on sign-out and after account deletion |
| `storage/capture_paths.dart` | `isDirectChildOf`: the guard of every capture folder delete (direct child of `<docs>/captures` only) |
| `permissions/media_consent.dart` | Localized media consent before any camera or picker access |
| `permissions/permission_rationale.dart` | `PermissionGate` over `permission_handler`; `requestCameraWithRationale` (Android: rationale dialog before the system prompt) |
| `theme/app_theme.dart` | Theme + colors |
| `storage/guided_preview.dart`, `upload/private_capture.dart` | Keep guided previews out of legacy upload and sharing |
| `upload/upload_queue.dart` | Resumable publish pipeline (queue, enqueue, failure handling) |
| `upload/capture_upload_plan.dart` | Boundary between the guided log loader and the queue |
| `upload/upload_capture_session.dart`, `upload/upload_follow.dart` | Capture session creation, frame registration, stitch follow, verification and retry |
| `upload/upload_private.dart`, `upload/upload_transfer.dart` | Owner and revision guards, polling, private PUT and multipart receipts |
| `upload/intake_control.dart`, `upload/upload_intake.dart` | Gallery queue, cancellation, photo errors, scene checks and assembly |
| `upload/upload_pipelines.dart` | Private panorama uploads, migration of interrupted public jobs, preprocessing and free retry |
| `upload/upload_step_rules.dart` | Pure resume/staleness/failure-classification rules |
| `upload/upload_sweep.dart` | Startup and sign-in sweep for stuck uploads; `recoverQuarantined` |

## features

| Feature | Layers present | Notes |
|---------|----------------|-------|
| analytics | presentation | Uses `assetProvider` |
| assets | data, presentation | `data/pending_delete.dart` retries removal for the same account. Owner-scoped `asset_providers.dart`, local repository and detail widgets `asset_detail_actions.dart`, `asset_detail_controls.dart`, `cloud_refine_card.dart` and `intake_progress_card.dart` |
| auth | data, presentation | Supabase |
| capture | data, domain, presentation | Account and permission checks in `presentation/capture_access.dart` and `guided_session_core.dart`, Android camera configuration in `data/guided_camera.dart`, axes in `domain/android_pose.dart`. Optional heading and private sidecars in `domain/map_anchor.dart` and `data/map_anchor_store.dart`. `data/capture_upload_loader.dart` checks the owner, log and frame paths before sending poses in app yaw. Orientation, targets, stitch, controller, overlay, review sheet (`widgets/capture_review_sheet.dart`, property preselect), error text (`widgets/capture_error_text.dart`); capture log v1 model, pose conversion, Capture lab (`/capture-lab`, dev tool); plugin providers (`data/pano_capture_provider.dart`: `panoCaptureProvider`, `captureCapabilityProvider`); guided capture domain (K and profile from K, guided plan with the nadir last, pose maths, preview projector, aim tracker, pivot monitor, auto-shutter, coverage grid, capture modes and block reasons, guided session record, capture log decode) and the mode store (`data/capture_mode_store.dart`, no default mode); M1.2 preview stitch (`domain/stitching/`: `basisFromLogQuat`, per-frame-K blend `panorama_blending_k.dart`, `preview_stitcher.dart` `runPreviewStitch` at 4096×2048 in an isolate, `overlap_residual.dart` `checkOverlaps` with weak targets); guided capture controller (`presentation/guided_capture_controller.dart` with `guided_capture_state.dart`, `guided_run.dart`, `guided_aim.dart`, `guided_frames.dart`, `guided_save.dart`: plugin session, auto-shutter, lock, quality gate on the preview, `session.json` per frame, preview stitch and re-shoot in the same session, save to a tour or room and upload) and its providers (`data/capture_providers.dart`: captures root, session store, quality evaluator, stitch runner, guided kill switch `guidedCaptureEnabledProvider`, first-shot settle time); `/capture` entry (`presentation/capture_entry_screen.dart`: legacy screen when the kill switch is off, the capability is unknown or no mode runs, with an explicit fallback after unsupported Android startup; else the resume offer, then the stored mode with a "Change" chip or the mode picker `widgets/mode_picker_sheet.dart`, no default mode); guided capture screen (`presentation/guided_capture_screen.dart`: preview `widgets/guided_preview.dart`, world-fixed dots `widgets/world_target_overlay.dart`, `widgets/coverage_sphere.dart`, `widgets/pivot_ring.dart` (Precise), status and lock lines `widgets/guided_text.dart`, controls, step-back and re-anchor cards, results and re-shoot `widgets/guided_results_sheet.dart`, then the review sheet; cards and messages `widgets/guided_cards.dart` (`GuidedCard`, `GuidedMessage`, `GuidedBusy`), controls `widgets/guided_controls.dart`); guided recovery (`presentation/guided_capture_core.dart` (C1 flow; the controller extends it), `guided_resume.dart` (launch check, resume offer, guarded folder delete), `guided_run_resume.dart` (restart and re-anchor), `domain/pose_alignment.dart` (new poses into the first session's world), `data/capture_references.dart` (`referencedCapturePaths`, `isFolderOwned`: the ownership rule of the sweep, the launch check and the purge)); legacy recovery (`presentation/capture_recovery.dart`: `retryStitch` (no caller, refuses a guided asset), `sweepOrphanedCaptures`; `capture_session_persistence.dart`) |
| intake | data, domain, presentation | `/upload` uses `intake_picker.dart`, `intake_files.dart`, `pano_probe.dart`, `pano_metadata.dart`, `intake_rules.dart`, `intake_controller.dart` and `intake_screen.dart`. The asset list launches intake. The controller hands complete copies to the persistent queue. |
| lidar | presentation | RoomPlan UI |
| worlds | presentation | Private RoomPlan, map and video creation with an owner check, consent, gated camera recording and build queue |
| settings | data, domain, presentation | Processing preference, app language (`locale_preference.dart`, `AppLanguage`), account deletion (`/settings/delete-account`: `presentation/account_deletion_screen.dart` and `account_deletion_controller.dart`: `DELETE /users/me`, then `data/local_account_purge.dart` `LocalAccountPurge` and sign-out) |
| share | data, domain, presentation | Embed + API share |
| tours | presentation | rooms, hotspots, floor plan |
| viewer | presentation | Owner and publication checks before loading `/embed/{tourId}` with the saved `scene` when available |

## l10n (`app/lib/l10n/`)

| Path | Role |
|------|------|
| `app_en.arb`, `app_hi.arb` | English (template) and Hindi strings |
| `app_localizations*.dart` | Generated by `flutter gen-l10n` (`app/l10n.yaml`); committed, not formatted |

## tool (`app/tool/`)

| File | Role |
|------|------|
| `api_fixtures.py`, `pipeline_fixtures.py` | Writes `test/fixtures/api/*.json` from the backend's Pydantic models |
| `gen_enums.py` | Writes `lib/core/models/wire_enums.dart` from `360ghar-backend/docs/openapi.json` |

## packages

| Package | Path |
|---------|------|
| lidar_scanner | `app/packages/lidar_scanner/` |
| insta360_capture | `app/packages/insta360_capture/` |
| pano_capture | `app/packages/pano_capture/` (Pigeon 26.3.4, iOS ARKit and CoreMotion, Android CameraX and game rotation vector, JPEG previews, lock with 50 Hz antibanding, live preview `pano_capture/preview`) |

## tests (`app/test/`)

`contract/pipeline_test.dart` checks the P1 request bodies and job results.
`contract/r2_transfer_test.dart` checks signed headers, ranges, ETags and
redaction of storage errors. `support/fake_pipeline.dart` supplies scripted
API and storage responses for queue tests.

| File | Covers |
|------|--------|
| `support/panorama_api.dart` | Private panorama queue API fake |
| `support/room_tour.dart` | Owner tour fixture for remote room deletion |
| `private_panorama_test.dart` | Standard camera, interrupted uploads, processor failure, mixed-tour privacy and sharing |
| `capture_upload_loader_test.dart`, `capture_session_queue_test.dart` | Metadata, transfer interruption, stale images, privacy retry, rooms and publication |
| `intake_entry_test.dart`, `intake_manifest_test.dart`, `intake_queue_test.dart` | Gallery handoff, multipart recovery, partial failure, assembly, cancellation and cleanup |
| `cloud_cards_test.dart`, `share_owner_test.dart` | Bilingual progress and actions, publication guards and account changes during link reads |
| `map_anchor_test.dart` | North frames, startup timing, location denial, discard, sidecars and save retry |
| `pano_probe_test.dart` | JPEG, PNG, WebP, EXIF, GPano geometry and malformed inputs |
| `intake_picker_test.dart`, `intake_files_test.dart`, `intake_screen_test.dart` | Original streams, copy guards, consent, account changes, removal, both languages and upload eligibility |
| `capture_controller_test.dart` | Capture controller |
| `capture_targets_test.dart` | Target geometry |
| `capture_log_test.dart` | Capture log v1 encoder equals the contract golden byte for byte; decode (golden round trip, synthetic captures, unknown values throw) |
| `camera_intrinsics_test.dart`, `guided_plan_test.dart`, `pose_math_test.dart`, `screen_projection_test.dart`, `coverage_grid_test.dart` | Guided capture geometry: profile from K, preview size, plan with the nadir last, yaw maths, dots on the portrait preview, sphere coverage |
| `aim_tracker_test.dart`, `pivot_monitor_test.dart`, `auto_shutter_test.dart` | Aim error, angular rate, pivot states and auto-shutter rules, with pose replay |
| `capture_mode_test.dart`, `capture_mode_store_test.dart`, `guided_session_test.dart` | Capture modes and block reasons, stored mode (null on first run), guided session record (null, never a default mode) |
| `pose_replay_test.dart`, `support/pose_replay.dart`, `fixtures/capture_replay/` | Pose replay generator and reader; the committed Precise fixture equals the generator output |
| `log_basis_test.dart`, `panorama_blending_k_test.dart` | Log pose to stitcher basis (hand-checked anchors, no renderer); per-frame-K blend: culling equals a brute-force blend, parity with the legacy blend |
| `overlap_residual_test.dart`, `preview_stitch_test.dart`, `support/synthetic_capture.dart` | Residual threshold calibration (true poses, 1–2° error, offset frame, missing frame); preview stitch end to end on a small canvas |
| `guided_results_sheet_test.dart` | Results sheet: a residual-only target is advice ("may", Continue first, optional re-shoot); weak and skipped targets keep Re-shoot first; large text scrolls; Hindi |
| `capture_entry_screen_test.dart`, `guided_capture_screen_test.dart`, `support/capture_entry_overrides.dart` | `/capture` entry (mode picker with no default, a tap saves the mode, the stored mode and its "Change" chip, the one-runnable case in en and hi, legacy fallbacks, resume in the stored mode); guided screen (dots move with the pose, edge arrow, coverage sphere, pivot block prompt, step-back card, results and re-shoot, review and save, lifecycle forwarding, permission denied, Hindi) |
| `guided_capture_resume_test.dart` | Guided recovery: launch check (offer, broken record, zero-frame record, kill window for an asset and a room), resume and re-anchor into the first world, discard guards, lifecycle phase groups |
| `local_asset_repository_test.dart`, `capture_paths_test.dart` | Offline removal, account changes, concurrent requests, `deleteAsset` with a captures root (asset files, room panoramas, a guided room's folder, `captureLogDir`; nothing outside the root, no folder without a root); `isDirectChildOf` |
| `viewer_screen_test.dart`, `asset_detail_screen_test.dart` | Viewer loads the canonical `/embed/{tourId}` URL, error and upload states; detail screen actions |
| `guided_capture_controller_test.dart`, `guided_capture_save_test.dart`, `support/guided_capture_harness.dart` | Guided capture controller with the fake plugin and pose replay: one frame per target, lock first, `session.json` per frame, pivot block, step-back, reject and hysteresis, Quick, stitch failure and retry; re-shoot in the same session, tour and room save, save retry |
| `preview_stitch_perf_test.dart`, `preview_stitch_seed_eval_test.dart` | PERF only: stitch time of both modes, calibration at preview sizes, backend seed evaluation |
| `pose_conversion_test.dart` | ARKit / CoreMotion pose to log convention, yaw and pitch |
| `pano_frame_mapping_test.dart` | Plugin messages to capture log frames |
| `capture_log_writer_test.dart` | `session.json` (atomic write) and session zip layout |
| `capture_lab_test.dart` | Capture lab with a fake plugin: start, capture, finish, share |
| `capture_capability_provider_test.dart` | Plugin capability: null off iOS or on error |
| `fake_pano_capture_test.dart`, `support/fake_pano_capture.dart` | Shared plugin fake (previews, lock state, queued errors) |
| `embed_code_test.dart` | Embed snippet compatibility |
| `deep_links_test.dart`, `deep_link_coordinator_test.dart` | Link parsing (`tours` prefix, create ids, value equality), `deepLinkLocation`, browser URLs (no URL under `https://api.360ghar.com/tours/`); coordinator rules with fake callbacks |
| `capture_route_test.dart` | Real `routerProvider`: `/capture` query parameters reach the entry; a create link that waits for sign-in or for the session restore opens `/capture`; one tap delivered twice opens one capture page; a create link while `/capture` is open keeps it; an unowned viewer link opens the browser |
| `platform_config_test.dart` | Android link filters and flag, iOS `FlutterDeepLinkingEnabled`, URL schemes, applinks host; bundle ids, team, deployment target, `applicationId` stay unchanged |
| `local_store_test.dart` | Persistence |
| `local_store_schema_test.dart` | Schema header, quarantine and its recovery, owner filter, strict models |
| `account_caches_test.dart` | Sign-out cache purge |
| `env_test.dart` | Link root follows `API_BASE`; the guided capture kill switch (`GUIDED_CAPTURE`) is on by default |
| `hotspot_editor_test.dart`, `hotspot_editor_screen_test.dart` | Destinations, one-PATCH edit, error display |
| `room_list_screen_test.dart` | Room states, sign-in, paid consent and free retry |
| `share_repository_test.dart` | Share link from `short_code`, analytics |
| `upload_sweep_test.dart` | Startup sweep, quarantine recovery |
| `contract/` | Backend-shaped fixtures parsed by the DTOs, request bodies checked against the OpenAPI schemas, wire enums |
| `orientation_engine_test.dart` | Sensor fusion / wrap |
| `stitcher_test.dart` | Naive/OpenCV path behavior |
| `upload_queue_test.dart` | Recovery, duplicate tour prevention and private previews |
| `danger_contrast_test.dart` | AA error text contrast for both app themes |
| `upload_step_rules_test.dart` | Step rules in isolation |
| `widget_test.dart` | Smoke |
| `l10n_test.dart` | ARB keys, placeholders, Devanagari, generated class in sync |
| `locale_preference_test.dart` | `AppLanguage` wire values, stored choice |
| `settings_language_test.dart` | Language setting switches the UI to Hindi and back |
| `account_deletion_test.dart` | Local purge with real files (the owner's records and files go; another account, folders outside the captures root and owned folders stay); controller order: DELETE, purge, done, sign-out; 503 keeps all; a closed screen still purges |
| `account_deletion_screen_test.dart` | Deletion text (no promise on published tours), confirm and cancel, progress, 503 and retry, Hindi; Settings entry when signed in; the route in the app router |
| `permission_strings_test.dart` | Six iOS usage keys in English and Hindi, `CFBundleLocalizations`, the `hi` variant group; Android rationale strings equal the ARB texts; exact manifest list for network and foreground location |
| `permission_rationale_test.dart` | Camera rationale on Android (Continue, Not now, granted, restricted), none on iOS, Hindi, the legacy capture screen |
| `capture_review_sheet_test.dart` | Review sheet text (en, hi), save, property preselect, screen reader label of the property dropdown |
| `capture_warning_chip_test.dart` | Contrast of the review sheet messages |
| `capture_error_text_test.dart` | Capture error kinds and resume failure to en and hi text |
| `support/l10n_app.dart` | `localizedApp` test wrapper (delegates, locale) |

`world_playback_test.dart` covers owner review and editing from `world_actions.dart`, release checks and model playback. Private world tests in `world_build_test.dart`, `arcore_gate_test.dart` and `world_transfer_test.dart` cover import, pose limits, device eligibility and restart from signed part receipts.
