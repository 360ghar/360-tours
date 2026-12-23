# SECURITY

## Secrets

- **Never commit** Supabase keys, API tokens, or Cloudinary secrets.
- Runtime config is build-time `--dart-define` via `app/lib/core/env.dart`:
  - `SUPABASE_URL`, `SUPABASE_ANON_KEY` (required)
  - optional `API_BASE`, `API_ROOT` (default: `API_BASE` without `/api/v1`), `VIEWER_BASE`
- Anon key is a public client key; still treat it as non-writable to git history and screenshots in issues when possible.

## AuthZ model

- Supabase issues the user JWT.
- Dio client attaches JWT; **backend verifies** the token (`api.360ghar.com`).
- Client must not invent authorization logic that the API does not enforce.

## Uploads

- The standard camera sends its panorama as a private original with a short-lived storage ticket. Raw fallback frames stay on the device. The queue discards credentials from interrupted public uploads and verifies preprocessing before publication.
- `R2Transfer` streams a file or byte range over HTTPS with a separate
  client. Accept the signed content headers and `x-amz-*` headers only.
  Reject redirects, embedded credentials, mismatched lengths and
  malformed multipart receipts. Keep URLs in memory. Never put signed
  URLs, API tokens or storage responses in logs or user messages.
- The queue uses `forApiOwner` for authenticated calls and refresh
  replays. Check the owner, revision and matching asset or room before
  each private step. An account change drops signed tickets and timers.
- A local preview and a stored tour ID cannot prove that sharing is
  safe. Check the job result, current processed scene and web image.
  Only new drafts with explicit consent can become unlisted and publish
  automatically. Never send a local file path to the public viewer.

## Local data and caches

- The local store is scoped by `ownerId`: list and sweep reads filter by owner before they parse, and the upload queue runs only the signed-in account's jobs. A direct lookup by id (`getAsset`) parses first; `assetProvider` then hides an asset that belongs to another account.
- Sign-out empties the image caches (`purgeAccountCaches`). The local store is kept: it holds the user's unsent captures (TD-023).
- Account deletion (Settings → "Delete account") calls `DELETE /users/me` after a confirm step. Only after a 204 does `LocalAccountPurge` delete the owner's local records and capture files (no backend call after the DELETE), then the app signs out. An error from the DELETE keeps the session and the local data. A failed purge step is logged and skipped, and the sign-out still runs. Capture session records use owner-specific keys. Purge deletes only records naming the owner. Another account’s record and earlier records without an owner stay on the device (TD-032). When the owned paths cannot be read, the purge deletes no session file. The confirm text does not promise that published tours are removed: the backend keeps them. The purge also deletes the owner's quarantined asset and room records, and their files under the same folder-delete guards. Gaps: records in a `.corrupt-<ts>` collection file, a failed purge step and a kill during the purge (TD-027). See RELIABILITY.md "Local data on sign-out".
- Folder deletes of capture sessions run only inside the captures root (`<docs>/captures`, direct children only). The guided discard, the launch check and the purge also skip a folder that a remaining record owns (RELIABILITY.md, "Folder deletes").
- Check the capture root and its parent before creating capture folders
  or sweeping them. Keep folders referenced by surviving legacy frames.
  A foreign or ownerless queue job cannot authorize deletion.
- The API client keeps no response cache, so `Cache-Control: no-store` bodies are never written to disk.

## Gallery drafts

Use the system picker and its individual grants. No extra storage or photo
permission is needed. The app never derives a local path from the original
filename. Declining consent opens no files. Original bytes, including
metadata, stay private. Never log picker errors, signed URLs or EXIF data.
Discard late grants after an account change. Reject XML with declarations
of document types or entities before parsing GPano. A malformed packet
cannot override the aspect check.

Approved gallery copies move from the private selection directory to
`captures/intake-<assetId>`. The handoff and cleanup both verify the
manifest, owner, asset ID and file paths. Original files remain private
even when tour location derived from EXIF is public.

## Deep links

- `applinks:api.360ghar.com` requires AASA on the backend listing this app's team + bundle id. The Android verified app link for `https://api.360ghar.com/tours/` requires `assetlinks.json` with the release SHA-256 fingerprint (TD-004).
- Validate that deep-link handlers do not open privileged actions without a session. `DeepLinkCoordinator` keeps a link pending until a user is signed in and the session has restored; a create link only opens the capture flow, and the property is linked only when it is in the user's own list.
- `app_links` is the only owner of incoming links (`FlutterDeepLinkingEnabled` and `flutter_deeplinking_enabled` are false), so no route opens from a link without the coordinator's checks.

## Native / local network

- Insta360 path uses local WiFi / `NEHotspotNetwork` / camera HTTP endpoints — local network usage strings are required in Info.plist.
- LiDAR / camera permissions: request with system APIs; fail closed with user-visible errors.
- Each iOS usage key in `Info.plist` (six: camera, motion, photo library read and add, location when in use, local network) has a Hindi text in `hi.lproj/InfoPlist.strings`. Android declares foreground coarse and fine location. The camera plugins merge `CAMERA`. A rationale precedes each Android permission prompt. Add a permission only with the feature that uses it.
- Guided capture asks once for optional foreground location after media consent. A denial, timeout or missing sensor never blocks capture. Without permission the host is asked for no fix and Dart discards unexpected coordinates. A discarded or signed-out session rejects late results. No background location is requested.
- The private session folder contains `map_anchor.json` with an optional fix and true bearing. The legacy upload queue never sends this file. The upload sends coordinates only on new tours, and a known heading on target 0. `cloud_owner.json` binds the capture to its owner, session, parent and link choice. `cloud_meta.json` stores the pose basis separately from capture log v1. Public location is disclosed at consent. Do not log a fix or put it in a public preview.
- **Do not vendor** NDA Insta360 SDK binaries into git.

## Dependency caution

- Prefer well-known packages already in `pubspec.yaml`.
- New native code in plugins is high risk: keep surface small and documented in `docs/references/native-plugins.md`.
