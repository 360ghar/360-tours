# Phase 2 through 5 mobile

Use Flutter 3.50.4. Keep release publication and payment behind server checks.
Use simulated cameras and fake network adapters for local validation.

## Progress

- Phase 2. Owner detail and publication check moderation, visibility and the
  current short code. A new tracked link uses one request UUID while retrying
  a failed network request. Opens are per link. Revocation calls the owner
  endpoint. The WhatsApp action falls back to the OS share sheet. Verified
  241 contract, intake, recovery and sharing cases. A live send is out of scope.
- Phase 3. Import RoomPlan into a new private draft. Show the parsed floor to
  the owner and bind confirmation to the exact updated_at value. Include
  a map option with explicit coordinates and a zero-based unit floor.
- Phase 4. Preserve multipart receipts for a private MP4. Validate recording
  timing, pose geometry and drone coordinates. Use one build request key and
  poll a confirmed job instead of submitting again.
- Phase 5. Gate the Android position test behind an explicit model allowlist.
  Keep Quick available. No automatic mode decision or proprietary SDK binary.

## Gates

Run Flutter tests and analysis, docs and architecture checks. Keep Android
camera, physical ARKit interruption during a shutter, recording and re-anchor,
and the comparative M5 tests pending real hardware. Keep the M5 table blank.
Use synthetic data and fake transports. Hosted provider, storage and billing
checks require a separate approved run.

## Local implementation review

The private queue now restores multipart receipts, pauses for a versioned
RoomPlan polygon review, validates the build receipt and waits for the matching
ready world on the owner's draft. Synthetic contract, pose, gate and transfer
tests passed (132). Flutter analysis, architecture and docs checks passed.
The licensed Insta360 target must supply its own camera provider. The default
build retains WiFi discovery and rejects capture without a provider. Android
build and native tests remain unverified because the SDK licenses have not
been accepted here. iOS build, session interruption and camera checks require
Xcode and devices. No store, hosted service or hardware result is implied.

The optional Android walkthrough now records only after passing the startup
gate in its own live session. It displays a local low-resolution preview,
cancels on app pause and stores silent video with a pose sidecar. Device
enrollment remains off by default pending the physical validation above.

The Flutter suite passed 1,197 cases with three opt-in skips during integration.
A later run of 144 focused cases with the final stage_room and atlas_draft
contracts passed, including two owner-isolation widget tests. The Android
native ArCoreSampleTest still requires the SDK toolchain.

## Recovery review

- Journal the owner and flow before creating a local asset. Persist the
  request only once the asset exists. A private input must be complete at
  its expected path before any remote draft is created. A stopped copy or
  a pre-journal asset without a request requires a new import. Keep the
  source untouched. No picker path is saved to the queue.
- Use separate stable receipts for parse and confirm. Never adopt a newer
  plan on retry. Keep the automatic retry specific to a running parse.
- Remount the RoomPlan view on owner changes and ignore late native results.
  This clears measurements and export actions on sign-out or account switch.
- From app run `flutter test test/world_recovery_test.dart test/world_transfer_test.dart test/lidar_owner_test.dart`.
  These checks use fake adapters and synthetic room data.

## LiDAR acceptance review

Require fresh permission to scan for each local capture. Preserve local
export even when the JSON lacks the floor geometry needed for a cloud
build. Keep normalized metric files available through manual import.
Tests use synthetic wall, floor and opening fixtures. Run
`flutter test test/lidar_owner_test.dart test/room_plan_input_test.dart`.
Physical RoomPlan capture, USDZ sharing and real scan conversion are NOT-RUN.

## Walkthrough acceptance review

Prevent a one-second clip from entering a two-frame-per-second pipeline
that needs at least three camera positions. Keep a valid native recording
for retry if the queue cannot accept it. Stop the active iOS recorder by
its own token on an account change. Run
`flutter test test/walkthrough_test.dart test/world_build_test.dart`.
Test the native Finish button, permission dialogs, interruption, storage
exhaustion and sign-out on real devices before enabling a release.

## Long build recovery

A local polling timeout leaves the server job intact. Retry restarts the
owner's wait for that same receipt. A completed response at the timeout
boundary still requires the expected ready world. A server failure stays
terminal. The three polling cases in `test/world_recovery_test.dart` check
that no retry posts another build or requests another credit reservation.
