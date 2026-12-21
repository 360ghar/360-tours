# Capture with the app

Status: **Built in tours v2 P0; not deployed.** The store URLs are not set
yet, so the store buttons do not show. The web app does not capture photos.
The browser capture (camera, yaw targets, per-frame upload, capture sessions)
was removed in tours v2 P0.

Tours are captured with the 360 Tours phone app (`../../../mobile/`). The web
page `/tours/capture` hands the user over to the app. It shows a QR code and a
link that opens the app at its capture flow. When the page has a property id,
the link carries it, so the app opens with that property selected.

The phone app owns capture and capture sessions. See
`../../../mobile/docs/product-specs/capture-and-stitch.md`. The backend
capture-session contract is in
`../../../../360ghar-backend/docs/capture-sessions.md`.

## Flow

```text
/tours/create (optional ?property_id=<id>)
  → "Capture with the app" card
  → /tours/capture (?property_id=<id> when the id is valid)
  → QR code + "Open in the 360 Tours app" link
  → https://api.360ghar.com/tours/create/{propertyId|new}
  → the phone OS opens the 360 Tours app (or the backend fallback page)
```

The upload and AI paths stay on the same create page. In P0 they ignore
`property_id`.

## Routes

| Path | Screen |
|------|--------|
| `/tours/create` | Choose: "Capture with the app", upload, AI. Reads `?property_id=`. |
| `/tours/capture` | "Capture with the app" page (protected). Reads `?property_id=`. |
| `/tours/capture/:sessionId` | Legacy link of the removed web capture. Redirects to `/tours/capture` and drops the session id and the query. |

A signed-out user goes to `/login` first. The query string stays through
sign-in (`ProtectedRoute` passes `state.from`; `LoginPage` returns to
`pathname + search + hash`).

## Link contract

- **App link.** `https://api.360ghar.com/tours/create/{propertyId}`, or
  `https://api.360ghar.com/tours/create/new` when there is no property. This is
  a universal link: the phone OS opens the installed app, else the backend
  shows a fallback page. The host is a fixed constant
  (`TOURS_APP_CREATE_LINK_BASE` in `src/utils/appLinks.ts`). It does not come
  from `VITE_API_BASE_URL`.
- **No custom scheme on the web.** The page does not show
  `tours360://create/{id}`. A custom-scheme link gives a browser error when the
  app is not installed.
- **`property_id`.** Only a positive safe integer (digits only, no leading
  zero, after the parser trims surrounding whitespace, so `%207%20` gives 7) is
  a property id. Any other value (missing, `new`, `0`, `-1`, `4.2`,
  `abc`, `42abc`) gives `new`. The same rule applies on both routes
  (`parsePropertyId`).
- **Create page.** On `/tours/create?property_id=<id>`, the "Capture with the
  app" card goes to `/tours/capture?property_id=<id>`. With no valid id, it
  goes to `/tours/capture`. The Back button of `/tours/capture` goes to
  `/tours/create?property_id=<id>` (or `/tours/create`), so the id is kept.
- **Backend fallback page.** When the app is not installed, the backend
  fallback page links to
  `https://tours.360ghar.com/tours/create?property_id={id}` (`{id}` = `new`
  gives no property). That web route is `/tours/create` above.
- **Store buttons.** "Download on the App Store" and "Get it on Google Play"
  show only when `VITE_TOURS_APP_STORE_URL` or `VITE_TOURS_PLAY_STORE_URL` is
  an `https:` URL. An empty, missing or non-https value hides that button.
  Each button opens in a new tab.

The page text names no capture mode and no camera API. The page calls no API,
no camera and no browser storage.

## Code

| Path | Role |
|------|------|
| `src/pages/tours/GuidedCapturePage.tsx` | The "Capture with the app" page (QR code, link, store buttons, Back) |
| `src/pages/tours/TourCreatePage.tsx` | The "Capture with the app" card; forwards `property_id` |
| `src/utils/appLinks.ts` | `parsePropertyId`, `buildCreateTourAppLink`, `readToursStoreLinks`, `PROPERTY_ID_PARAM` |
| `src/utils/qrCode.ts` | `generateQRCodeDataURL` (240 px, margin 1) |
| `src/lib/router.tsx` | `/tours/capture` route and the `/tours/capture/:sessionId` redirect |

When the QR code cannot be made, the page shows an alert and the link stays
usable. On a narrow screen, the link button comes before the QR code, because
a phone user cannot scan the phone's own screen.

## Tests

- `src/test/pages/GuidedCapturePage.test.tsx`: link, QR call, `property_id`
  values, store buttons shown and hidden, QR failure, Back target, no
  `getUserMedia` call.
- `src/test/pages/TourCreatePage.test.tsx`: the card forwards a valid
  `property_id`.
- `src/test/utils/appLinks.test.ts`: the parser and the link builders.
- `src/test/lib/router.test.ts`: the legacy redirect.
- `e2e/capture-handoff.spec.ts` and `e2e/tour-create.spec.ts` (Playwright,
  Chromium).

## Non-goals (P0)

- Capture in the browser.
- The upload and AI paths of `/tours/create` do not use `property_id`.
  Property linking is an editor feature (tours v2 WS2).
