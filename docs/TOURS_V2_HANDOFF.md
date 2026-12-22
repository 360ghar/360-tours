# 360 Tours v2 — Phase 1 handoff

**Start with web task T4.** Phase 0 is merged. Phase 1 is in progress.
The web client has seven tasks left. The mobile review has five open
findings, including a privacy issue that blocks release. Keep all six
PRs in draft while this work continues. This checkpoint is dated 2026-12-22.

## Open the right branches

Use the 360ghar Cloud environment. Each repository has one branch,
`tours-v2`, targeting `main`. Use these PRs for the rest of Phase 1.
Each link in the last column opens the repository's own record.

| Checkout | Draft | Progress and next step |
| --- | --- | --- |
| `360-tours` | [#108](https://github.com/360ghar/360-tours/pull/108) | [Finish the web client](#web-client) and [fix mobile review findings](#mobile-capture) |
| `360ghar-backend` | [#68](https://github.com/360ghar/360ghar-backend/pull/68) | [Implementation reviewed. Production preview pending.](https://github.com/360ghar/360ghar-backend/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360-vr` | [#1](https://github.com/360ghar/360ghar-vr/pull/1) | [Viewer fixes complete. Recheck with finished client output and Quest.](https://github.com/360ghar/360ghar-vr/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360ghar-web-ui` | [#57](https://github.com/360ghar/360ghar-web-ui/pull/57) | [Property links and map IDs fixed. Recheck live routing with owner.](https://github.com/360ghar/360ghar-web-ui/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360-ghar-app` | [#42](https://github.com/360ghar/360-ghar-app/pull/42) | [Property and cache tests complete. Installed links need devices.](https://github.com/360ghar/360-ghar-app/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360ghar-admin-dashboard` | [#40](https://github.com/360ghar/360ghar-admin-dashboard/pull/40) | [Job filters reviewed. Rerun against the final API.](https://github.com/360ghar/360ghar-admin-dashboard/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |

1. Read the [approved design](design/2026-12-15-tours-v2-design.md),
   [research](research/2026-12-15-tours-v2-research.md), [repo guide](../AGENTS.md),
   [web guide](../web/CLAUDE.md) and [mobile guide](../mobile/AGENTS.md).
   Keep the original brief and later owner decisions together.
2. In each checkout, check `git status -sb`, `git log -5 --oneline` and
   the PR head. Preserve later work. Use one writer per repository.
   Web and mobile share this repository. Commit only the paths for each step.
   Do not reset, stash, change branches or create worktrees to resume.
3. Use the verified personal GitHub account `saksham1991999` for these
   six repositories only. Cloud HTTPS pushes were approved. Do not switch
   accounts. Check the commit identity before writing.
4. Use the checked-in plans and the [backend OpenAPI](https://github.com/360ghar/360ghar-backend/blob/tours-v2/docs/openapi.json)
   for the wire contract. The original scratch paths in older plans are optional.
   Check the live diff and CI before reusing old evidence. Update this record
   and each affected plan when closing work.

## Web client

Read the [web plan](../web/docs/plans/2026-12-17-tours-v2-p1-web.md).
From `web/`, start with `npm run type-check` and failing regression tests.
Use loopback hosts for Playwright. Task T4 has no committed changes.

- [x] Sync the reviewed API (`5ddd9ca`). Add five create cards and let
      a ready world continue (`54231c4`). Check folder images and GPano
      crops (`84e5c09`). Add resumable private uploads (`646331a`).
- [ ] **T4**. Label estimated hotspots and scene positions. Add individual
      and bulk confirmation. Send only the current position for confirmation.
      Preserve estimates on title edits. Refresh the cache on owner drag.
      Cover editor and viewer behavior, including `tour-edit.spec.ts` and
      `public-viewer.spec.ts`. See [the T4 steps](../web/docs/plans/2026-12-17-tours-v2-p1-web.md#t4-estimated-badges-and-hotspot-confirm).
- [ ] **T5**. Resync before editing. Add the Phase 1 clients, scene state,
      fixtures and job labels. Use the actual generated contract.
- [ ] **T6**. Connect signed uploads to create, edit and folder entry points.
      Require rights, EXIF and privacy consent. Keep owner-scoped receipts,
      stop on account change, mark attachment before sending and reuse the
      same keys after a lost reply. Clear only after acknowledgement.
      Never remove an attached asset or an earlier draft.
- [ ] **T7**. Finish the wizard, assembly, cancellation, retry and empty
      scene handling. Reuse the idempotency key and body for retries.
      Publishing must not start a second paid spatial job.
- [ ] **T8**. Add scene status, cropped previews, property linking and retry
      via `POST /scenes/{scene_id}/preprocess` with `{}`. Follow the job.
      Require a processed scene image or ready world before continuing.
- [ ] **T9**. Let the owner correct positions, north and the map pin,
      start assembly and confirm the plan.
- [ ] **T10**. Update web docs. Run `npm run type-check`, `npm run lint`,
      `npm run test:run`, `npm run build` and the local Playwright suite.
      Arrange independent review, fix verified issues and repeat the checks.

T3 passed type checks, lint, 113 focused tests and 875 total unit tests.
Two existing files had Prettier differences. T1 passed 14 focused Chromium
checks. GitHub Web CI passed on `646331a`. Live R2 is NOT-RUN.

## Mobile capture

Keep the [mobile plan](../mobile/docs/exec-plans/active/ws1-m1-5-android-and-cloud-capture.md)
active. T1–T9 reached `e2ffbba` with CameraX Quick capture, optional pose
and location, consent, private guided and gallery transfers, recovery,
assembly, verified scene playback and English and Hindi UI. The independent
review compared `78fa52c` through `e2ffbba`. Finding numbers below refer
to that review. Paths start in `mobile/app/lib/`.

- [x] **2 and 6**. Respect unpublish on another device. Restart the polling
      clock on a privacy retry. Two queue suites passed 66 tests at `5b8af72`.
- [x] **4**. Retain owner deletion requests across failures. Wait for a late
      create, reconcile the server ID and retry after sign-in or on request.
      Keep a known remote tour until success or a 404. The focused deletion
      and queue run passed 212 tests, including concurrent requests (`288d7b1`).
- [ ] **1 — release blocker**. `core/upload/upload_pipelines.dart` can send
      standard panoramas and extra rooms to public storage before privacy
      processing. Use private input and verified preprocessing for new and
      resumed jobs. Test unsupported phones, published tours and processor
      failure. Keep raw frames and previews private. Avoid a paid assembly.
- [ ] **3**. In `features/tours/presentation/room_list_screen.dart` show
      failed guided rooms and sign-in state. Route both retry buttons to
      `retryRoomRefinement`. Require consent for a new five-credit stitch.
      Retrying privacy on an existing stitch is free. On a terminal cancel
      400, re-read the session as its owner. Match session, tour, room,
      waypoint and scene before removing that scene. Preserve the room
      on uncertainty. Never delete the main scene.
- [ ] **5**. Wake a mixed tour at `awaitingPrivacyProcessing` after the last
      held room finishes or is removed. Revalidate owner, scene, source and
      delivered image in both the queue and share repository. Test sharing
      and a stale response as well as the initial hold.
- [ ] **7**. When Android advertises Quick but rejects camera metadata at
      startup, recheck capabilities and offer a working fallback. Exercise
      the transition with a fake host. Leave release support enabled.
- [ ] **8**. Handle consent denial and storage failure when capture is the
      only route. Test the LiDAR replacement path and `capture_access.dart`.
- [ ] Cover fixes with regression tests, refresh [quality](../mobile/docs/QUALITY_SCORE.md)
      and [the feature map](../mobile/docs/generated/feature-map.md), then
      rerun the full mobile checks and independent review.

The local rerun at `288d7b1` passed both analyzers, docs, architecture,
1,146 app tests with three skips, 11 plugin tests, the debug APK and
11 Kotlin tests. Swift 6.2.3 parsed 14 files on Linux. iOS builds and
physical devices are NOT-RUN. On the opening head `646331a`,
[Mobile Harness](https://github.com/360ghar/360-tours/actions/runs/51165280553)
stopped at the contract step when the OpenCV 4.13.0 download returned
HTTP 429. Check the run on the latest commit. All four browser schema
copies matched the backend and the mobile fixture and enum checks passed.

Use Flutter 3.50.4, JDK 21 and stable Android tools. From `mobile/` run
`bash scripts/check_docs_harness.sh` and `dart run scripts/check_architecture.dart`.
From `app/` run `flutter pub get --enforce-lockfile`, `flutter analyze`,
`flutter test` and `flutter build apk --debug`. Also check the capture
plugin, Pigeon bindings and `:pano_capture:testDebugUnitTest`.
On macOS run `flutter build ios --simulator --debug` and
`flutter build ios --debug --no-codesign`. Use only the existing iPhone 18 Pro
simulator. Do not create or erase devices. Real camera and sensor checks
need hardware.

## Decisions to preserve

- Copy processing scenes and queue one free derive per copy. Public
  world creation requires a ready file. The implementation chose this
  restriction because that route does not start a build.
- Keep guided capture enabled in release builds. Require mode selection.
  Leave the M5 table blank pending physical tests. Keep app and Google
  client IDs, the deep-link parser and the main app's Flutter 3.44.6 pin.
- Prevent resume of ownerless captures. Offer explicit local removal.
  Use `dangerStrong` where needed for WCAG AA. Keep blur on by default.
- Revoke public media on unpublish and restore access on republish in
  Phase 2. A hidden tour alone does not establish file revocation.
- Continue with synthetic fixtures until the 111 property folders are
  available. Keep Agnes behind `get_ai_provider`. Leave provider accounts,
  buckets, hostnames, quotas and final app IDs to the owner.
- Preserve provenance and the estimated label until human confirmation.
  Follow the licence exclusions in research Appendix E. Change embed
  generators and [the golden file](embed-parity-golden.html) together.

## Phase 1 exit checklist

- [ ] After any backend contract change, regenerate OpenAPI. Run
      `api:sync` and `api:types` in web, VR, admin and the website.
      Compare each `openapi/openapi.json` with the backend using `cmp`.
      Check mobile DTOs, enums and fixtures. Use the repository package manager.
- [ ] Validate new GitHub comments against the code. Add tests for
      defects and explain rejected findings. Draft reviews can be skipped.
      WellMerged reported failures on multiple opening commits. Inspect
      current checks and required approvals. Do not bypass a failed check.
- [ ] After fixes, independently rerun every repository's gates. Record
      only observed results under “orchestrator reruns” in
      [the verification log](VERIFICATION_LOG.md). Update [features and flows](FEATURES_AND_USER_FLOWS.md)
      once at phase end. Earlier results above are checkpoints.
- [ ] Obtain the owner's read-only production migration preview and show
      the actual list before backend merge. The owner offered to bind
      `DATABASE_URL` in Cloud. Wait for confirmation. See [backend release steps](https://github.com/360ghar/360ghar-backend/blob/tours-v2/docs/TOURS_V2_HANDOFF.md).
      Never use a hosted test database. No production writes, provider calls,
      signing or store uploads are part of this checkpoint.
- [ ] Ask before each merge. Merge the backend first after CI and review.
      Check web and worker startup, healthy API, readiness and property
      listing before clients. Obtain code owner approval on admin, website
      and main app. An admin override needs separate authorization.
- [ ] Record NOT-RUN items with reasons and owners. Device checks include
      iPhone pose direction, 20 immediate restarts per mode, oldest-device
      memory, camera lock recovery, M5, Android sensors and Quest 3. The real
      seed data, production providers and store checks require owner access.

## Later phases

Phases 2–5 remain open. Use the approved order of work. Start each phase
with the backend contract, reviewed plans and a fresh baseline after merge.
Phase 2 covers viewing, access, sharing, leads and moderation. Phase 3 covers
floor plans and building shells. Phase 4 covers video and 3D worlds.
Phase 5 includes ARCore, Atlas, native visionOS and remaining backlog.
The final acceptance run needs one real Gurugram property per creation mode.
