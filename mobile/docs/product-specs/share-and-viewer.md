# Spec: share and viewer

## Share

- `ApiShareRepository` creates or returns short link via backend.
- Public share URL form: `{API_ROOT}/v/{code}` (not under `/api/v1`).
- Embed snippet from `features/share/domain/embed_code.dart` must stay compatible with the web viewer's `embedCode.ts` (byte-sensitive tests) — now a monorepo sibling at `../web/src/utils/embedCode.ts`.
- Share screen: copy link, embed, system share, QR when available.

## Viewer

- `ViewerScreen` loads the chromeless `/embed/:id` page in a WebView. It has no other mode (the '3d' mode was removed in 2026-12, plan `ws1-m1-1-capture-ux.md` E4). The web viewer's public page is `/view/:id`: a viewer deep link for a tour that this device does not own opens it in the browser (`deepLinkBrowserUrl`). The web app keeps `/view3d/:id` as a legacy route that redirects to `/view/:id`, and a legacy `view3d` deep link opens the in-app panorama viewer (`core/deep_links.dart`). This is a live cross-app contract with `../web` (routes defined in `web/src/constants/routes.ts` and `web/src/lib/router.tsx`).
- Canonical viewer host: `Env.viewerBase` (default `https://tours.360ghar.com`, verified live 2026-08-10). The legacy `360viewer.360ghar.com` does NOT resolve in DNS and must never be used (mobile default, web `embedCode.ts` fallback, and both `.env.example`s updated).
- Local file or remote tour id modes depend on asset state.
- The deployed viewer must rewrite the SPA routes (`/view/*`, `/embed/*`, and the legacy `/view3d/*`) to `/index.html` with status 200, or deep links 404 at the edge (Phase 4 finding). The Cloudflare Worker config `web/wrangler.jsonc` does this with `not_found_handling: single-page-application`.

## Acceptance

- `flutter test test/embed_code_test.dart` green.
- Share screen shows code after successful publish linkage.
- Viewer opens without crashing when URL is valid; shows error state when asset missing.
- Load timeout (45s), HTTP/resource errors, and Retry are handled (spec §11).

## Key files

- `app/lib/features/share/presentation/share_screen.dart`
- `app/lib/features/share/domain/embed_code.dart`
- `app/lib/features/share/data/api_share_repository.dart`
- `app/lib/features/viewer/presentation/viewer_screen.dart`
- `app/lib/core/env.dart`
