# 360 Viewer Docs

For Phase 1, start with [tour creation](features/tour-creation.md), [AI assembly](ai-features/automatic-tour-creation.md), [private storage](technical/storage-strategy.md) and [room positions](features/floor-plan-integration.md).

This is the web app's doc tree (`web/docs/`), one half of the `360-tours` monorepo. The mobile client (Flutter) has its own doc tree at `../../mobile/docs/`.

This documentation is now organized around core delivery quality:

1. AI tour generation quality
2. Tour editing reliability
3. Public viewing performance
4. Share/embed simplicity

## Read This First

- `roadmap/mvp.md`
- `features/tour-creation.md`
- `features/player-embed.md`
- `ai-features/automatic-tour-creation.md`

## Core Docs

### Product and Scope
- `roadmap/mvp.md`
- `02-product-overview.md`

### Features
- `features/tour-creation.md`
- `features/hotspots-interactivity.md`
- `features/player-embed.md`
- `features/tour-likes.md`
- `features/tour-duplication.md`
- `features/custom-hotspot-icons.md`
- `features/media-library.md`
- `features/profile-management.md`
- `features/dashboard.md`
- `features/social-sharing-analytics.md`
- `features/analytics.md`
- `features/floor-plan-integration.md`
- `features/branding-whitelabel.md`
- `features/guided-capture.md` ("Capture with the app": the handoff to the phone app)

### Plans
- `plans/` holds the ExecPlans of this app (format: `../../mobile/docs/PLANS.md`).
  - `plans/2026-12-16-tours-v2-p0-web.md`: tours v2 P0 (capture handoff, Enter VR link, E4 housekeeping).

### AI
- `ai-features/README.md`
- `ai-features/automatic-tour-creation.md`
- `ai-features/scene-detection.md`
- `ai-features/auto-hotspot-placement.md`

### Technical Contracts
- `00-conventions.md`
- `technical/api-specification.md`
- `technical/database-schema.md`

## De-prioritized (Non-core for current focus)

These docs are kept for reference but are not the current implementation priority:
- `features/analytics.md`
- `features/floor-plan-integration.md`
- `features/branding-whitelabel.md`
- `features/video-integration.md`
- `features/vr-webxr-support.md`
- `03-market-analysis.md`
- `04-business-model.md`
- `05-key-differentiators.md`

## Maintenance Rules

- Keep docs aligned with real app behavior.
- If a route, API contract, or workflow changes, update related docs in the same PR.
- Prefer concrete current-state guidance over long-term speculative requirements.
