# AI spatial navigation (Phase 5)

**Status: implemented.** Automatic Matterport-style navigation for published
tours, triggered after publish, strictly non-fatal. ExecPlan (completed):
[`phase-5-ai-spatial-navigation.md`](../exec-plans/completed/phase-5-ai-spatial-navigation.md).

## What it does

After a tour is published, the backend (Gemini vision + the deterministic
graph builder in `backend/app/services/tour_ai/spatial.py`) classifies each
room, detects doorways/openings in each panorama, builds a connected
bidirectional navigation graph, places navigation hotspots on the real
doorways, and produces a deterministic tour-quality score.

This client's role:

1. **Trigger** — At publish, the queue can enqueue a separate spatial job.
   `Env.spatialAiEnabled` defaults to false. Set `SPATIAL_AI_ENABLED=true`
   to enable it.
2. **Capture metrics** — The app keeps local measurements and frame counts
   on `ScanAsset`. The spatial endpoint uses the tour ID alone.
3. **Poll** — The queue persists the job ID and poll or retry deadline.
   A pump after restart restores any future alarm. The job allows 60
   pending responses before the next pending response marks it failed.
   A transport failure consumes a separate retry budget.
4. **Surface state** — asset detail shows "building AI navigation…" while
   running and "AI navigation could not be generated" with a Retry button
   on failure; the deterministic quality score is stored in
   `ScanAsset.spatialQualityScore`.

## Non-fatal guarantee (the contract)

- The published tour NEVER depends on the AI job: failure marks
  `spatialAiFailed` (never `AssetStatus.failed`) and `ScanAsset.canViewTour`
  stays true; manual navigation and the share link keep working.
- The AI job is independent of cloud refinement: it runs whether refinement
  succeeded, failed, or never ran (on the published panorama either way).
- Retry (`queue.retry` → "Retry AI navigation") after a definitive failure
  clears the stale `spatialJobId` and requests a fresh job; a crash mid-poll
  resumes polling the stored job.

## Backend contract

- `POST /ai/tours/{tour_id}/connect-spatial` takes no request body
  and returns `{"job": {...}}`. The client also accepts a bare job for compatibility. See `connect_tour_spatial` in
  `app/api/api_v1/endpoints/ai.py` in the backend repository.
- `GET /ai/jobs/{job_id}` supplies status. On completion the app saves
  `quality.overall_score` when supplied in the result or output data.

## Quality rules (enforced backend-side)

- Yaw ∈ [-180,180], pitch ∈ [-90,90]; NaN/Inf LLM coordinates rejected.
- Navigation edges never come solely from low-confidence detections
  (≥ 0.35 confidence; connectivity repair falls back to a neutral
  facing-direction puck).
- Near-duplicate detections collapse; duplicate (scene,target) edges dedupe.
- Regeneration deletes ONLY previously AI-created spatial hotspots
  (`custom_data.auto_generated && spatial`); manual navigation is never
  touched, and AI failure never deletes anything.
