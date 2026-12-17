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

- Presigned upload flow: app receives short-lived Cloudinary params from backend, then uploads with a **bare Dio** (no Authorization header) to Cloudinary.
- Do not log full presigned signatures or tokens.

## Local data and caches

- The local store is scoped by `ownerId`: list and sweep reads filter by owner before they parse, and the upload queue runs only the signed-in account's jobs. A direct lookup by id (`getAsset`) parses first; `assetProvider` then hides an asset that belongs to another account.
- Sign-out empties the image caches (`purgeAccountCaches`). The local store is kept: it holds the user's unsent captures (TD-023).
- The API client keeps no response cache, so `Cache-Control: no-store` bodies are never written to disk.

## Deep links

- `applinks:api.360ghar.com` requires AASA on the backend listing this app's team + bundle id. The Android verified app link for `https://api.360ghar.com/tours/` requires `assetlinks.json` with the release SHA-256 fingerprint (TD-004).
- Validate that deep-link handlers do not open privileged actions without a session. `DeepLinkCoordinator` keeps a link pending until a user is signed in and the session has restored; a create link only opens the capture flow, and the property is linked only when it is in the user's own list.
- `app_links` is the only owner of incoming links (`FlutterDeepLinkingEnabled` and `flutter_deeplinking_enabled` are false), so no route opens from a link without the coordinator's checks.

## Native / local network

- Insta360 path uses local WiFi / `NEHotspotNetwork` / camera HTTP endpoints — local network usage strings are required in Info.plist.
- LiDAR / camera permissions: request with system APIs; fail closed with user-visible errors.
- **Do not vendor** NDA Insta360 SDK binaries into git.

## Dependency caution

- Prefer well-known packages already in `pubspec.yaml`.
- New native code in plugins is high risk: keep surface small and documented in `docs/references/native-plugins.md`.
