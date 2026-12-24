# Spec: auth and sync

## Auth

- Provider: Supabase (`supabase_flutter`).
- Methods: email/password, Sign in with Apple, Google Sign-In.
- Backend `GET /auth/config` supplies Google client ids for native sign-in.
- Without `SUPABASE_URL` + `SUPABASE_ANON_KEY`, app shows missing-env UI.

## Account deletion

- Settings → "Account" → "Delete account" (shown only when signed in) opens `/settings/delete-account` (ExecPlan `docs/exec-plans/active/ws7-store-readiness.md` W2; App Store Guideline 5.1.1(v)).
- The screen says what is deleted: the 360ghar account for all 360ghar apps (sign-in stops working), personal details, and the captures stored on this phone, also the ones not uploaded. It does not promise that published tours are removed: the backend keeps them.
- After a confirm step the app calls `DELETE /users/me`. On 204 it deletes the owner's local data (`LocalAccountPurge`, see `docs/RELIABILITY.md` "Local data on sign-out"; a capture session record of another account or of an older build stays) and signs out. On an error (503 → "Try again in a moment", no connection, other) the account and the data on this phone do not change, and the user can retry without a second confirm.
- English and Hindi text. The live DELETE with a test account is NOT-RUN (no hosted writes).

## Session → API

- Dio client (`core/api/api_client.dart`) attaches Supabase access token.
- All `BackendApi` calls assume JWT is present when signed in.

## Local assets

- `LocalStore` persists JSON collections under app documents.
- `LocalAssetRepository` is local-first; upload is asynchronous via `UploadQueue`.
- When an owner deletes an uploaded tour, keep the local record until
  the server confirms deletion or reports that the tour is gone.
  A pending deletion blocks uploads and sharing. On a connection error,
  show a retry button and explain that the link can still work. Retry
  only for the same owner on sign-in. Apply the same server confirmation
  rule to an uploaded room before removing the local room.

## Upload pipeline

See [reliability](../RELIABILITY.md). Each private upload follows the
signed-in account. A failed token refresh parks it at `waiting-auth`.
When the account changes, `accountChanged` clears signed tickets and
timers. Sign in with the original account to resume. Guided captures
can remain locally ready while cloud work continues. The detail card
separates progress from publication.

## Acceptance

- Sign-in redirect works (go_router auth notifier).
- Upload queue tests: resume without duplicate tours.
- Local store tests: upsert/read durability.
- Account deletion: `account_deletion_test.dart` (purge with real files, order DELETE → purge → sign-out, 503 keeps all), `account_deletion_screen_test.dart` (text, confirm, retry, Hindi, Settings entry, route).

## Key files

- `app/lib/features/auth/data/supabase_auth_repository.dart`
- `app/lib/features/assets/data/local_asset_repository.dart`
- `app/lib/core/upload/upload_queue.dart`
- `app/lib/core/storage/local_store.dart`
- `app/lib/features/settings/presentation/account_deletion_screen.dart`, `account_deletion_controller.dart`, `app/lib/features/settings/data/local_account_purge.dart`
