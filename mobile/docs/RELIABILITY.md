# RELIABILITY

Failure modes and recovery for the capture → publish pipeline.

## Upload queue

`core/upload/upload_queue.dart` runs a persistent, sequential queue.

### Standard camera and additional rooms

```text
createTour → pUpload → pCreate → csFollow → csVerify → done
```

- Persist the tour ID, original key, upload receipts and preprocessing job
  before continuing. A retry reuses the original title, property and tour
  key. After an uncertain batch response, look up the same original and
  replay by key. A finished job cannot start a second upload.
- Use the private transfer below. Only the locally stitched panorama goes
  to storage. Standard camera frames lack the calibration required by the
  private stitch API and remain on the device. No paid assembly runs here.
- Verify the preprocessing job, both blur checks, tour, scene, original key
  and delivered web URL. A processor failure can retry with `pRetry`.
  Do not publish a withdrawn draft, change an existing tour's visibility
  or publish as part of adding a room.
- Upgrade interrupted public uploads by discarding signatures and source
  URLs. A known scene can only resume via `pRecover` if the server has
  a private original. If a legacy scene create may have succeeded but its
  ID is unknown, stop and preserve the local scan for reconciliation.
- An extra room waits for the main scene ID. Publication resumes once the
  last pending room has a verified image or has been removed. Both automatic
  publication and explicit sharing check current owner and scene receipts.
- Store safe failure codes. Terminal 4xx errors stop the job. A 408, 429
  or temporary outage uses bounded backoff. Authentication holds and
  signed storage retries use the private transfer rules below.

**Spatial jobs.** A pending poll or transient failure saves its deadline.
Every pump, including after a restart, respects that deadline and schedules
one alarm per job. Switching accounts or disposing the queue cancels these
alarms. Polls keep their own budget across transport retries.

**Startup sweep.** `sweepStuckUploads` (`upload_sweep.dart`) runs at app start and
after each sign-in, for the signed-in account only. It re-enqueues an asset or
room that has a panorama but no job, marks one with no panorama `failed`, and
gives an asset from an older build its main scene id. The queue runs only the
signed-in account's jobs.

**Auth expiry.** A 401 that survives the client's single refresh parks the job on
`waiting-auth` instead of burning attempts; `_drain` releases held jobs on the
next pump (app start, connectivity, re-auth). Holds are bounded by
`_maxAuthHolds` (8): each hold needs one more `pump()` (app start, connectivity, re-auth), so a session that never comes back reaches `failed` only after eight such pumps. With none, the job stays on `waiting-auth` and the row shows the sign-in prompt. Any
successful call clears the hold budget. The room list surfaces the parked state
as "Paused — sign in to resume", and delete is always available.
A 403 `USER_INACTIVE` (deactivated account) signs the user out and parks the job
the same way.

**Rule:** Do not bypass the queue with one-off multi-parallel uploads from UI for the main panorama path.

## Private uploads

`UploadQueue` checks the signed-in owner, asset, optional room and queue
revision before advancing a private job. The API client scopes both an
initial call and a refresh replay to that owner. Saving a result merges it
into the latest record. A later rename survives. A deletion or cancellation
invalidates old callbacks. A sign-out clears upload tickets and timers.
Only the owner can resume. Authentication holds and transient retries use
separate limits of eight. Backoff honors `Retry-After` up to five minutes.

### Transfer receipts

Persist the original key, byte count, multipart ID and each part's ETag.
Signed URLs stay in memory. Stream from the private file with a bare
client. A 401 or 403 from storage invalidates the ticket. Resume a
multipart transfer at the next unacknowledged part with refreshed URLs.
For a lost single PUT response, try completion by key before replacing
the ticket. Check the returned key, kind, size and any returned content
type. Keep confirmation and frame registration as separate checkpoints.
Reconcile uncertain completion before aborting an unused upload.
A single PUT ticket may omit `parts`. A multipart ticket must include a
nonempty `parts` list. Headers are optional. Reject a supplied value with
the wrong type. If a private transfer receipt cannot be
decoded, retain the pending deletion for recovery.

### Guided captures

```text
csCreate → csFrames → csComplete → csFollow → csVerify → [csPublish] → done
```

- The camera resolution must still match the saved capture on resume. Before upload require one frame for each planned
  target. Read `target_count` from the sidecar or, for an older standalone
  scan, the asset's recorded plan size. An older room with no plan size
  needs recapture. Never infer the plan size by counting files.
- Validate the saved session, sidecars, frame paths, owner, mode and
  frame metadata. Create one session with an idempotency key per
  attempt. Register each confirmed frame under its room, waypoint and
  frame index. On an uncertain response, read the session and compare
  keys before registering again.
- Complete the session. A replacement must still have the expected
  scene and image. Follow the stitch job and its `next_job_id`. Poll
  from 5 to 60 seconds with a two-hour limit. Validate the job, tour,
  scene and image result. Require the successful stitch's original key
  to match the processed scene. Check the processed scene in current tour
  details before sharing. A pending room can use its verified parent
  scene ID while publication waits for that room's own receipt.
- Only a newly created tour with saved link consent can be switched to
  unlisted and published. Existing tours, rooms and replacements keep
  their visibility. An unreadable log, a changed scene or a failed job
  leaves the private preview available. The local asset stays `ready`.
- An explicit retry first checks any outstanding job. Resume an open
  chain. A new five-credit stitch attempt re-registers confirmed keys.
  If stitching succeeded, `csRetryImage` starts free preprocessing from
  the private original. It does not start another stitch.
- The app never sends a guided preview to the legacy uploader. Older
  previews without proof of consent remain at `awaitingCaptureSession`.
  A mixed tour waits at `awaitingPrivacyProcessing` when a guided room
  lacks proof. An older request may still complete remotely.

## Stitch ladder

`features/capture/domain/stitching/stitcher_service.dart`:

1. **OpenCV device stitch** (optional, timeout 90s) when `preferDevice` is true.
2. **Naive orientation compositing** in an isolate — always produces a 2:1 equirect (visible seams OK).
3. Send the resulting panorama through private preprocessing before publication.

Settings domain exposes processing preference (device vs cloud-first).

The ladder serves the legacy capture flow only. A guided capture (iOS and Android) has its own preview stitch (`runPreviewStitch`, 4096×2048, in an isolate) before the save, and uses the private capture pipeline above.

## Guided capture recovery

**Private metadata.** `CaptureSidecars` writes `map_anchor.json` by atomic rename before the camera opens. The host has three seconds, with a Dart timeout at 3.5 seconds. No fix produces null coordinates. Only the first three good pose readings over at least 50 ms can anchor a heading. The first must be within 1.5 seconds of the north attitude. Movement over 3°, tilt above 60°, a heading error over 30° or excessive delay leaves the heading empty. The first saved frame commits the matched heading. Suspending before a frame drops the pending bearing. Neither suspend nor recovery re-reads GPS.

Save writes `cloud_meta.json` from the recorded mode, platform, yaw origin and planned target count before persisting or queuing an asset. A write failure leaves the session available for retry. Both sidecars stay outside capture log v1.

Guided capture (ExecPlan `docs/exec-plans/active/ws1-m1-1-capture-ux.md`, C2) keeps each session in its own folder `<docs>/captures/<epochMs>/` (`session.json` (capture log v1), `frames/`, `preview/`, `stitch/`) and a progress record `GuidedSessionRecord` in `CaptureSessionStore` under `active_guided:<owner>`. Legacy capture uses `active:<owner>`. Read previous device-wide records only for a matching owner. Never offer records with missing or blank owners. The capture entry can remove these locally after an explicit tap. `session.json` and the record are written after each accepted photo. Before the first accepted photo, the record also gets the yaw origin and the pivot anchor, so a kill between the `session.json` write and the record save keeps that photo (step 4). `writeSessionJson` writes `session.json` atomically (a flushed temporary file, then a rename), so a kill during the write keeps the last good log.

**Camera loss.** On a terminal pose error, suspend shooting and wait for the active shutter to settle. A Retry starts the same camera and waits for alignment if photos exist.

**Launch check.** When the guided controller builds, it checks the record in this order:

1. The record cannot be read (`loadGuided()` throws `FormatException`, also for a missing or unknown mode; there is no fallback mode) → clear it, show "cannot resume".
2. No record → nothing.
3. The record's folder is **owned**: an asset record's `captureLogDir` names it, or an asset path or a room panorama is under it (`referencedCapturePaths`, `isFolderOwned` in `data/capture_references.dart`, also over the quarantine collections). This is the kill window between the save and the record clear → clear the record silently. The saved asset and its files stay.
4. No accepted photo in the record and none that can resume in `session.json` → delete the folder (guarded, see "Folder deletes") and clear the record silently. A photo that is only in `session.json` (the kill window above) goes to step 5. A `session.json` that cannot be read (a storage error) keeps the record and the folder and shows "cannot resume"; the next launch checks again.
5. `session.json` decodes with the record's session id and mode, and every frame and preview file exists → offer Resume / Discard.
6. Else → clear the record, show "cannot resume".

**Resume and re-anchor.** Resume starts the stored mode; it never changes the mode, and a stored mode that cannot run now gives `modeUnavailable` with Discard only. A new ARKit or CoreMotion session has a new yaw origin (and, for ARKit, a new position origin). The user points at the spot of the lowest captured target and taps Continue (at least 3 poses slower than 0.1 rad/s; Precise also needs 10 good positions). The controller then maps every new pose into the first session's world (`PoseAlignment`: yaw turn `o1 − o2`, position shift from the pivot anchor). Exposure is locked again before the next photo. Times and file numbers continue after the stored ones. A residual of a few degrees is expected; the preview residual check and the M1.3 bundle adjustment take it. A failed restart keeps the record and the files and offers Retry or Discard. A permission refused during a shot does the same: Retry resumes the session, or starts a new one when no photo was accepted.

**App lifecycle.** The controller decides (`handleLifecycle`); the screen only forwards every `AppLifecycleState`:

- Camera phases (`starting`, `aiming`, `shooting`, `reanchor`): `paused` stops the plugin and keeps the record (phase `suspended`); `resumed` restarts the stored mode with a re-anchor (with no accepted photo: a restart with a new yaw origin). A restart first waits for a photo still in its quality check, so that photo keeps the old pose basis and the restart re-anchors.
- `checking` and `results`: `paused` stops the plugin, and the phase does not change; a later re-shoot starts the stored mode and re-anchors first.
- `idle`, `naming`, `saving`, `error`, `suspended`: no action. `inactive` and `hidden` never act (system alerts, Control Centre).

**Save.** Merge the room or asset by session ID, enqueue the approved capture job, then clear the guided record. Guard the owner and parent on every retry. A locked merge keeps fields written concurrently. A kill before the clear is handled by launch check step 3.

**Private previews.** The legacy queue holds recovered guided assets
and rooms at `awaitingCaptureSession`, including unfinished confirmation
and publication steps. Keep existing upload and job IDs for reconciliation.
Drop saved signatures and raw URLs. Older mixed-tour publication jobs
wait at `awaitingPrivacyProcessing` until room receipts verify or the pending room is removed.
A direct link request cannot bypass the hold. New private jobs use the
separate image checks above.

**Room deletion.** Compare the saved room and its upload job, including
completed jobs. Before deleting a server scene, read the parent tour as
its owner and confirm that the target belongs to it and is not the main
scene. Check the stored original key and delivered URL when available.
Keep local state on an identity mismatch or a failed verification.

**Folder deletes.** Every recursive delete of a session folder needs, after normalisation, a direct child of the captures root (`isDirectChildOf` in `core/storage/capture_paths.dart`; never the root, no `..`). The other guards depend on the path:

- Asset delete: `LocalAssetRepository(capturesRoot:)` (`main.dart` passes `<docs>/captures`) first removes the asset, its rooms and its upload jobs, then deletes the asset files, each room panorama, the session folder of a guided room panorama, and `captureLogDir`. It has no ownership check: the deleted records were the owners. Without `capturesRoot` it deletes no folder (the orphan sweep removes it later).
- Launch check (step 4) and `discard()`: the folder must also have no owner (`isFolderOwned`), and no set-aside collection file (`<name>.json.corrupt-*` of `assets`, `rooms`, `assets_quarantine`, `rooms_quarantine` or `capture_sessions`) may exist. Else only the record is cleared. Only the `assets` and `rooms` files have a restore path; a set-aside file of the other three keeps every folder until it is removed (TD-031).
- Account purge (guided folder): the same guards as `discard()`, checked after the owner's assets are deleted. The purge deletes no session file when the read of the owned paths fails, and touches only session records that name the owner (`ownerId`).

**Orphan sweep.** `sweepOrphanedCaptures` (`capture_recovery.dart`) runs at app start. It deletes capture folders older than 24 h that no record names, and deletes nothing while a set-aside collection file exists. It keeps a folder named by `captureLogDir`, every folder of every guided or legacy session across accounts (read raw, so an unreadable record also keeps its frames).

**Frame deletes.** `CaptureSessionStore.deleteFrameFiles` (legacy discard and the account purge) deletes a frame only when its path lies under the captures root (`isSafeCapturePath` checks for dot segments and symbolic links), and removes its folder only when that folder is a direct child of the root and empty.

**Storage.** A guided asset keeps its full-resolution frames and `session.json` on the phone (about 100 MB for a Precise capture) until the asset is deleted. The capture-session pipeline uses the saved frames for resumable transfer.

## Gallery selection

`IntakeFiles` streams one source at a time. It stops an unsupported
panorama at the header prefix, validates the reported and actual lengths
and enforces the 200 MiB cap even for an unknown length. Only a flushed
copy can move from `NNN.part` to `NNN.ext` under
`<docs>/intake/<assetId>/`. An interrupted stream leaves no selected item.

`IntakeDraft` checks the private marker, owner ID, asset ID and file names
before cleanup. Symlinks, other owners, unrecognised files and manifests
make a folder ineligible. Normal recovery skips active routes. Account
deletion also covers this owner’s pending drafts. Approved uploads use
the separate handoff below.

## Gallery upload

An explicit Upload writes `.queue.json` before moving the selection to
`<docs>/captures/intake-<assetId>/`. This marker identifies the owner,
copies, asset and stable request IDs. The handoff retires `.draft.json`.
After the asset and the `intake-<assetId>` job are durable, rename the
pending marker to `.manifest.json`. A restart looks in both locations and
can finish either write. Ordinary draft and orphan cleanup spare pending
handoffs. Delete and account purge check owner and path before removal.

```text
createTour → inUpload → inDerive → inFollow → inVerify
  → inAssemble → inAssembleFollow → publish → done
```

- If the owner unpublishes on another device, the draft keeps its short
  code. Stop before assembly or publication if this code is present.
  An image retry starts a new polling interval for the returned job.
- Create the approved unlisted draft and confirm each private original.
  The Stop action invalidates the current revision and runs `inCancel`.
  Reconcile writes before aborting unused transfers. Stopping keeps
  private copies until the scan is removed. After a failed stop, retry
  cancellation only. Never resume transfer or publication from this state.
- Send at most 50 confirmed originals per scene request. After a lost
  response, compare original keys and replay the same batch to recover
  its scene and job IDs. A rejected item keeps a safe error code while
  the others continue. The progress card identifies each by number.
- Follow each preprocess job. A ready result needs a privacy check,
  a matching scene, the same original key and a processed web image.
  A failed item that unexpectedly has a visible image blocks publication.
  If no scene is ready, the asset fails. The startup sweep cannot treat
  the first private copy as a legacy panorama.
- Queue assembly with a stable idempotency key. Wait 30 seconds on
  `SCENES_PROCESSING`. Check job IDs and tour ownership during the
  bounded two-hour follow. A credit refusal, `SCENE_NOT_READY` or a
  terminal assembly failure permits sharing verified scenes with a
  warning. Verify the scenes and unlisted visibility again before
  publishing. Store the first ready scene, web URL and short code.

## Local store

`core/storage/local_store.dart` writes one file per collection as `{"schemaVersion": 1, "items": [...]}`. A plain list from before the header reads as version 0. A file from a newer schema is set aside whole. A corrupt file is renamed `.corrupt-<ts>` (newest 3 kept). One unreadable record moves to the `<collection>_quarantine` collection (newest 50 kept). The asset repository checks `ownerId` on the raw record before it parses, and the models are strict: an unknown status fails closed, a missing `createdAt` is an error.

**Recovery.** Quarantined data has a way back. `recoverQuarantined` (`upload/upload_sweep.dart`) runs at start and after sign-in, ahead of the stuck-upload sweep. A quarantined asset or room that the current parser reads is restored to its collection. A `.corrupt-<ts>` file that this build can now read (for example one a newer app wrote) is merged back by id and deleted. A live record is never overwritten. Data that is still unreadable (a corrupt file, a record with a status this build does not know) stays quarantined. There is no screen that lists it.

### Local data on sign-out

**Sign-out.** `purgeAccountCaches` (`core/storage/account_caches.dart`) runs when the auth stream reports no user. It empties the image disk cache (floor plan images) and the in-memory image cache. It does not touch the local store: that holds the user's own captures and unfinished uploads, not a copy of server data, and the app has no call that lists a user's tours from the server, so deleting it would remove the only way back to them. The store is scoped by `ownerId`, the queue runs only the signed-in account's jobs, and reads filter before they parse. The API client has no response cache, so a `Cache-Control: no-store` response is never stored.

**Account deletion.** Account deletion (Settings → "Delete account", ExecPlan `docs/exec-plans/active/ws7-store-readiness.md` W2) is different: after `DELETE /users/me` returns 204, `LocalAccountPurge` (`features/settings/data/local_account_purge.dart`) deletes the owner's local data with no backend call: every asset record of the owner with its files, rooms, room panoramas, upload jobs and `captureLogDir`; the legacy session record and its frames, and the guided session record and its folder (with the folder-delete guards above), when the record names the owner. The capture screens stamp `ownerId` on both session records; a record of another account, or one from an older build with no `ownerId`, stays with its files (TD-032). Then it empties the image caches and the app signs out. On any error from the DELETE, nothing local changes. The purge also deletes the owner's quarantined asset records, the quarantined room records of the owner's assets, and their files. Those paths come from unreadable records, so the folder-delete guards above apply: no file goes when the owned paths cannot be read or a set-aside collection file exists; a file goes only under the captures root and a folder only as a direct child of it; a path in a capture folder that a remaining record or a session record owns stays. It does not reach a `.corrupt-<ts>` collection file, and a kill during the purge leaves the rest on the phone (TD-027).

## Remote deletes

Mark a tour as `deletePending` before sending its DELETE request. A
pending scan cannot start a new upload or open the share controls.
Let a create operation that already started save its server ID. Use
the asset or its matching owner and job record to identify the tour.
Conflicting IDs stop deletion.

A successful DELETE or a 404 permits local cleanup. Otherwise the
detail page keeps the scan and warns that the link may still work.
Retry from the detail page or on the next sign-in by the same owner.
The local purge after an account deletion sends no further requests.

For a pending guided room, cancel the session as the owner. On a terminal
400, re-read it and check the session, tour, room, waypoint and scene.
Reject any ambiguity, including a reference to the main scene.
For an uploaded room, remove the scene on the server first. A 404 also
means the scene is gone. Keep the room after other failures. Remove
the room record and its panorama after success. For a guided room under
`<session>/stitch/panorama.jpg`, remove its session folder subject to
the path checks above. The server removes links to the deleted scene.

## Auth / env

- Missing Supabase dart-defines → dedicated missing-env app, not a silent hang.
- Google iOS client may be null from `/auth/config` — show a clear message.

## Agent validation

When changing queue or stitch:

```sh
cd app && flutter test test/upload_queue_test.dart test/stitcher_test.dart test/orientation_engine_test.dart
```

For guided and gallery pipelines, run these focused suites from `app/`.

```sh
flutter test test/capture_upload_loader_test.dart test/capture_session_queue_test.dart test/cloud_cards_test.dart
flutter test test/intake_manifest_test.dart test/intake_entry_test.dart test/intake_queue_test.dart
flutter test test/contract/pipeline_test.dart test/contract/r2_transfer_test.dart test/share_owner_test.dart test/viewer_screen_test.dart
```

When changing guided capture recovery, deletes or the purge:

```sh
cd app && flutter test test/guided_capture_resume_test.dart test/local_asset_repository_test.dart test/capture_paths_test.dart test/capture_controller_test.dart test/account_deletion_test.dart
```
