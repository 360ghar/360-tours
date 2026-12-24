# Social Sharing & Analytics

This document defines sharing behavior and how shares are tracked.

Related docs:
- Analytics events: `analytics.md`
- Canonical event names: `../00-conventions.md`

## MVP scope

- Provide a share link for published public/unlisted tours.
- Copy link, native share sheet, and social platform sharing.
- QR code generation and download.
- Record a `share` analytics event.

## Share link requirements

- Public tours MUST have a stable, canonical URL.
- Unlisted tours MUST not be indexable and SHOULD use unguessable IDs.

## Rich previews (MVP)

For public/unlisted tours, share URLs SHOULD resolve to a server-rendered HTML route that renders metadata for link unfurling and then redirects humans to the viewer:

`GET /share/tours/{tour_id}?redirect=<viewer_url>`

- Open Graph: `og:title`, `og:description`, `og:image`, `og:url`
- Twitter cards: `twitter:card`, `twitter:title`, `twitter:description`, `twitter:image`

The preview image SHOULD be either:
- `tour.thumbnail_url`, or
- the first scene thumbnail as a fallback.

## Share modal

The ShareModal component provides multiple sharing methods:

1. **Copy link** — Copies the public tour URL to clipboard.
2. **Embed code** — Generates iframe embed code with customizable options (see `player-embed.md`).
3. **QR code** — Generates a QR code for the tour URL, displayed inline with a download button (saves as PNG).
4. **Social sharing** — Direct share links for Facebook, Twitter/X, LinkedIn, Email, and WhatsApp.

## QR code generation

- QR codes are generated client-side from the tour's public URL.
- Users can download the QR code as a PNG image.
- The QR code encodes the canonical share URL.

## Tracking shares

When the user triggers a share action, emit:

- `event_type`: `share`
- `event_data.platform`: `copy_link | native_share | whatsapp | facebook | twitter | linkedin | email | other`

## Post-MVP scope

- Platform-specific engagement metrics (requires platform APIs and permissions).
- Custom branded QR codes with logo overlay.
- Short URL generation.

**Document Links**:
- [Analytics](analytics.md) ← Previous
- [Features Index](README.md) → Back

## Recipient links and reels

Owners can create, inspect and revoke WhatsApp links in Share. A recipient must allow the opening to be counted. Forwarding may attribute someone else’s open to the same link. A browser privacy opt-out suppresses the prompt. Standard links remain available.

On browsers with MP4 MediaRecorder and canvas capture, **Make MP4 reel** creates a vertical video from the first ten available public rooms, with room titles and any available provenance labels. Rooms without a special label show `360° tour`. Keep the tab visible. Images must be readable through CORS. Downloaded copies remain accessible to their holders after unpublishing.

Linked listings support authenticated callback, visit and stay requests with the originating tour ID. Owners can choose the featured tour in the recipient-link panel.

## Optional Street View publication

Configure a browser OAuth client ID in `VITE_GOOGLE_STREET_VIEW_CLIENT_ID` only when the Street View integration is available. The owner preview offers export solely for an approved, published, public tour and a released scene with server-verified capture. It stays unavailable while trusted capture evidence cannot be issued. No script loads before the owner explicitly agrees to share the panorama, location and capture time publicly. Google authorisation uses the Street View Publish scope. The client sends the temporary access token to the export endpoint once and never saves it. If confirmation fails, check Google before retrying. Unpublishing in 360 Tours cannot remove a Google copy.

## Lead a remote live tour

On the owner preview of a published tour, choose **Lead a live tour** and **Start live tour**. Copy the private invitation and send it only to intended participants. A recipient must choose **Join live tour** before connecting. Use the room selector or owner preview navigation to guide viewers. The session shares room changes without camera angles, audio or video.

The invite expires after 30 minutes and is bound to the tour. The viewer removes it from the URL before landing analytics and keeps it only in memory. Leaving disconnects immediately. Dismiss the invitation to remove it from the current page. End the session or close the owner panel to disconnect everyone. If the network drops or the tour is republished, start a new session and send a new invitation.
