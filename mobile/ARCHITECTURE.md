# ARCHITECTURE.md

Top-level map of domains and dependency rules for the 360 Tours Flutter app. Agents must keep this accurate when structure changes.

## Repository shape

```text
mobile/                 # in the 360-tours monorepo — agent knowledge base lives here
├── AGENTS.md           # short map
├── docs/               # system of record
├── scripts/            # harness checks
└── app/                # Flutter package (tours360)
    ├── lib/
    │   ├── main.dart           # composition root: DI wiring
    │   ├── core/               # shared infrastructure (also permissions/, deep links)
    │   ├── l10n/               # ARB files (en, hi) + generated AppLocalizations (committed)
    │   └── features/<domain>/  # feature slices
    ├── l10n.yaml               # gen-l10n config (output in lib/l10n/)
    ├── packages/
    │   ├── lidar_scanner/
    │   ├── insta360_capture/
    │   └── pano_capture/       # Pigeon, ARKit, CoreMotion, CameraX and map anchor
    └── test/
```

## Domains

| Domain | Path | Responsibility |
|--------|------|----------------|
| core | `app/lib/core/` | API client, models, repository contracts, local store (`storage/`, also `capture_paths.dart`), upload queue, router, theme, env, DI providers; deep links (`deep_links.dart` parser, `deep_link_coordinator.dart` link rules, `app_deep_links.dart` wiring to the router's auth state); permissions (`permissions/permission_rationale.dart`: `PermissionGate`, the Android camera rationale) |
| l10n | `app/lib/l10n/` | `app_en.arb` (template), `app_hi.arb`, generated `AppLocalizations` (`flutter gen-l10n`, config `app/l10n.yaml`). Not a feature: every layer above `domain/` may import it; `domain/` and controllers hold no user text |
| auth | `app/lib/features/auth/` | Supabase sign-in (email, Google, Apple); JWT session for backend |
| assets | `app/lib/features/assets/` | Owner-scoped asset list, detail, private previews, refinement and gallery progress |
| capture | `app/lib/features/capture/` | `/capture` entry; guided iOS and Android capture on `pano_capture` (mode choice with no default, auto-shutter, pivot check, preview stitch, re-shoot, session recovery); legacy capture (orientation engine, stitch ladder) for Android and as fallback; Capture lab (dev tool) |
| intake | `app/lib/features/intake/` | System picker, GPano and aspect checks, consent, private copies and handoff to `UploadQueue` from `/upload` |
| lidar | `app/lib/features/lidar/` | RoomPlan scan + photogrammetry UI |
| tours | `app/lib/features/tours/` | Rooms, hotspots, floor plans |
| viewer | `app/lib/features/viewer/` | WebView host for the web viewer (`../web` in this monorepo; deployed separately, loaded by URL at runtime) |
| share | `app/lib/features/share/` | Short links, embed code, system share sheet |
| analytics | `app/lib/features/analytics/` | Tour view analytics |
| settings | `app/lib/features/settings/` | Processing preference (standard camera OpenCV refinement or quick blend), app language (system, English, Hindi), account deletion (`DELETE /users/me`, local purge, sign-out) |

## Layers inside a feature

```text
presentation → domain → data → core
```

| Layer | Typical contents | May depend on |
|-------|------------------|---------------|
| `presentation/` | Screens, widgets, Riverpod UI providers | same feature `domain`, `core`, Flutter; other features' non-screen modules when necessary |
| `domain/` | Pure logic (math, embed strings, prefs) | `core/models`, Dart SDK; **not** widgets/`presentation`, Dio, Supabase. Riverpod notifiers in `domain/` are legacy-tolerated (see tech debt) |
| `data/` | Repository implementations | `core/api`, `core/storage`, `core/repositories`, domain types |
| `core/` | Shared only | packages, Flutter, platform APIs |

### Hard rules (enforced by `scripts/check_architecture.dart`)

1. **No cross-feature `*_screen.dart` imports** (relative or `package:` URIs under `features/`). Shared UI state belongs in `*_providers.dart` or `core/`.
2. **`domain/` must not import `presentation/`.**
3. **`domain/` must not import `package:dio` or `package:supabase_flutter`.**
4. **File length hard fail** above 600 lines per Dart file under `app/lib/` (soft warn above 400). The generated `app/lib/l10n/app_localizations*.dart` files skip this rule only.

### Conventions (documented; not all machine-checked yet)

1. **Composition root only in `main.dart`.** Concrete repos and queue are constructed once and injected via `ProviderScope` overrides (`core/providers.dart`).
2. **Router is the only module that wires all feature screens together** (`core/router.dart`).
3. **Native SDKs only behind `app/packages/*` public Dart APIs.**
4. Prefer repository interfaces in `core/repositories/repositories.dart` for auth, assets, share.
5. Parse JSON into typed models at the API/storage boundary (`core/models/models.dart`).
6. Upload and publish pipeline is sequential and resumable via `core/upload/upload_queue.dart` — do not reimplement parallel ad-hoc uploads in UI.

## Runtime object graph

```text
main.dart
  ├─ Supabase.initialize (if Env.hasSupabase)
  ├─ LocalStore(docsDir)
  ├─ BackendApi(createApiClient())  // Dio + JWT interceptor
  ├─ UploadQueue(store, api, asset hooks, captureUploadLoader, owner, capturesRoot)
  ├─ LocalAssetRepository(store, queue hooks, remote delete, capturesRoot: <docs>/captures)
  ├─ SupabaseAuthRepository(client, api)
  ├─ ApiShareRepository(api, saveAsset, verifyShare: queue.verifyShare)
  └─ sweepOrphanedCaptures, sweepStuckUploads (start, sign-in)
       → ProviderScope overrides (also documentsDirProvider, localStoreProvider)
       → ToursApp → GoRouter (routerProvider)
            └─ AppDeepLinks(router, authNotifier) ← app_links (the only link owner)
```

## Private uploads

The capture feature implements the `captureUploadLoader` passed by
`main.dart`. Core owns the typed `CaptureUploadPlan` interface. This
keeps capture log parsing and pose conversion in the feature and lets
the persistent queue handle transfers, sessions and verification.
The intake feature hands private copies to `IntakeManifest`, which
records an approved selection before the app queues it. Standard camera assets and rooms use the same private transfer and
scene attachment without a paid assembly. All three flows share `R2Transfer` and the owner's backend client.

Asset detail reads `CloudState` and `GalleryState` from queue records.
The in-app viewer opens an owned, published tour at its saved scene.
Automatic publication during upload is limited to approved new drafts.
Explicit sharing checks ownership and processing state before publishing an
owned tour without a usable share code, including an existing draft. See
[recovery](docs/RELIABILITY.md) and [security](docs/SECURITY.md).

## Stitch ladder (capture domain)

Documented in depth in `docs/RELIABILITY.md` and `docs/product-specs/capture-and-stitch.md`.

1. Blend frames on the device using their orientation.
2. Try OpenCV refinement when enabled and retain it only if quality improves.
3. Upload the resulting panorama privately and verify the processed image.

The ladder serves the legacy capture flow. The guided flow makes its panorama with the on-device preview stitch (`domain/stitching/preview_stitcher.dart`) and never gets the legacy cloud stitch (`ScanAsset.captureLogDir` set).

## External systems

| System | Role |
|--------|------|
| Supabase Auth | Identity; JWT |
| `api.360ghar.com/api/v1` | Tours, scenes, hotspots, presigned uploads, AI jobs |
| R2 | Private single or multipart PUT using a bare HTTP client |
| Cloudinary | Legacy signed form upload without the app Authorization header |
| `tours.360ghar.com` | Embed and view web app (`/embed`, `/view`); `/view3d` is a legacy route that opens the 360 viewer. Source lives at `../web` in this monorepo; coordinate route/embed-contract changes across both |
| Apple RoomPlan / RealityKit | LiDAR plugin |
| Insta360 camera WiFi | Optional capture path (SDK NDA-gated) |

## Changing architecture

1. Update this file and `docs/generated/feature-map.md`
2. Keep layer rules green under `dart run scripts/check_architecture.dart`
3. If introducing a new domain folder under `features/`, add product-spec or quality grade notes
4. Prefer additive, testable moves; extract shared providers before allowing new cross-imports
