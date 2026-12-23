# 360 Tours v2 — Phase 1 handoff

**Check the latest CI results and release gates.** Phase 1 remains in draft.
The 2026-12-23 implementation includes web T4–T9, the mobile privacy
and recovery fixes, and the changes from customer operations in main.
Keep all six PRs in draft pending verification, review and owner approval.
The production migration preview could not connect. No migrations ran.

## Open the right branches

Use the 360ghar Cloud environment. Each repository has one branch,
`tours-v2`, targeting `main`. Use these PRs for the rest of Phase 1.
Each link in the last column opens the repository's own record.

| Checkout | Draft | Progress and next step |
| --- | --- | --- |
| `360-tours` | [#108](https://github.com/360ghar/360-tours/pull/108) | [Verify web changes](#web-client) and [check mobile builds](#mobile-capture) |
| `360ghar-backend` | [#68](https://github.com/360ghar/360ghar-backend/pull/68) | [Implementation reviewed. Production preview pending.](https://github.com/360ghar/360ghar-backend/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360-vr` | [#1](https://github.com/360ghar/360ghar-vr/pull/1) | [Viewer fixes complete. Recheck with finished client output and Quest.](https://github.com/360ghar/360ghar-vr/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360ghar-web-ui` | [#57](https://github.com/360ghar/360ghar-web-ui/pull/57) | [Property links and map IDs fixed. Recheck live routing with owner.](https://github.com/360ghar/360ghar-web-ui/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360-ghar-app` | [#42](https://github.com/360ghar/360-ghar-app/pull/42) | [Property and cache tests complete. Installed links need devices.](https://github.com/360ghar/360-ghar-app/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |
| `360ghar-admin-dashboard` | [#40](https://github.com/360ghar/360ghar-admin-dashboard/pull/40) | [Job filters reviewed. Check generated types and CI.](https://github.com/360ghar/360ghar-admin-dashboard/blob/tours-v2/docs/TOURS_V2_HANDOFF.md) |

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
Use loopback hosts for Playwright. The web plan lists the original tasks
and their validation. Check these cases before release.

- T1–T3 added the five choices, file and GPano checks and resumable uploads.
- T4 and T5 added estimate labels, hotspot confirmation, owner drag, the
  processing states and API clients. A text edit must keep the estimate.
- T6 takes consent and sends original files to private storage. Close the
  dialog during attachment. Select the same file again in the same tab.
  The client must reuse the original key even if the first reply arrived late.
- T7 keeps the draft on cancellation. A lost reply must not cause a second
  paid job. Use the draft job list when the client has no job ID.
- T8 shows processing, retry and cropped previews. Check property ownership.
  Publication needs a processed image or a ready world.
- T9 lets owners edit positions, north and the map pin. Confirm only the
  displayed estimates. If a plan changes during review, the API rejects
  the old timestamp. Review the replacement before confirming again.
- T10 covers docs and full checks. See the [verification log](VERIFICATION_LOG.md)
  for results and remaining work. Live R2 is NOT-RUN.

## Mobile capture

Keep the [mobile plan](../mobile/docs/exec-plans/active/ws1-m1-5-android-and-cloud-capture.md)
active until build and device checks finish. Findings 2, 4 and 6 covered
unpublish, deletion and retry timing. Commit `281e801` addresses the rest.

- Finding 1. A standard panorama and each room use private intake and
  verified processing. Uncalibrated frames stay on the device. Calibrated
  guided captures use the private cloud stitch pipeline. Stop a legacy
  retry if the original or scene cannot be identified safely.
- Findings 3 and 5. Require consent for a new five-credit stitch. Privacy
  retry is free. Check session ownership and room identity before deletion.
  Resume a mixed tour when the last hold clears. Verify the delivered image
  and publication state on share, including cached links.
- Findings 7 and 8. Offer a fallback after unsupported Android startup.
  Handle a denied consent request or a failed save on a single route.
- R7 and R8. Test ARKit recovery with replay data. Inject a failed read for
  both room and asset saves. Retry without duplicating the upload.

Use Flutter 3.50.4 and JDK 21. Run the docs and architecture checks, locked
dependency install, both analyzers and test suites, Pigeon comparison,
debug APK and `:pano_capture:testDebugUnitTest`. The GitHub harness does
not build the APK or run Kotlin tests. On macOS run the debug iOS simulator
and unsigned device builds. Use only the existing iPhone 18 Pro simulator.
Camera and sensor tests require hardware.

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

- [x] Regenerated OpenAPI after the plan confirmation change. Ran Run
      `api:sync` and `api:types` in web, VR, admin and the website.
      Compared each `openapi/openapi.json` with the backend using `cmp`.
      Checked mobile contracts, enums and fixtures.
- [ ] Validate new GitHub comments against the code. Add tests for
      defects and explain rejected findings. Draft reviews can be skipped.
      WellMerged reported failures on multiple opening commits. Inspect
      current checks and required approvals. Do not bypass a failed check.
- [ ] After fixes, independently rerun every repository's gates. Record
      only observed results under “orchestrator reruns” in
      [the verification log](VERIFICATION_LOG.md). Update [features and flows](FEATURES_AND_USER_FLOWS.md)
      once at phase end. Earlier results above are checkpoints.
- [ ] Obtain the owner's read-only production migration preview and show
      the actual list before backend merge. The owner approved the read-only Cloud
      binding. The pooler closed the connection. Retry only with read-only
      access. The PR diff does not identify the production backlog. See [backend release steps](https://github.com/360ghar/360ghar-backend/blob/tours-v2/docs/TOURS_V2_HANDOFF.md).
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
