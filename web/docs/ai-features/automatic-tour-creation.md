# Automatic Tour Creation (AI)

Status: **Core (active focus)**

## Purpose

Create a high-quality draft tour from raw 360 panorama images with minimal manual setup.

The generated draft should include:
- Scene ordering
- Scene labels/descriptions
- Navigation hotspot suggestions

## Build with AI

1. Select photos or a folder. Confirm photo rights, privacy processing and possible publication of EXIF location.
2. Enter draft details. Select titles, descriptions, hotspots, positions and plan options.
3. The wizard creates a private draft. It transfers the originals with signed PUT requests and checks the scene jobs. Retry a failed upload or processing step before assembly. A ready world can open on its own.
4. Review the 10-credit assembly request. A retry uses the same key and options after an interrupted reply. Review the rooms, skipped photos, link sources and plan status in the result. Check estimates in the editor before publishing.

## Interruptions

**Keep working** leaves the dialog open. **Stop and close** stops uploads and requests cancellation. The draft and its attached rooms remain. The wizard stores the request and any cancellation intent for this account and browser tab. If the server accepted a request but its job ID never arrived, check the jobs on that draft. Select the matching job to stop it. Closing does not submit another paid request to look up an ID.

## API calls

- `POST /tours/{tour_id}/scenes/from-uploads`
- `POST /scenes/{scene_id}/preprocess`
- `POST /ai/tours/{tour_id}/assemble`

- `POST /ai/tours/{tour_id}/connect-spatial` (re-run doorway linking on an existing tour)
- `POST /tours/{tour_id}/floor-plans/generate` (schematic plan from the tour's rooms + links)
- `GET /ai/jobs/{job_id}`
- `POST /ai/jobs/{job_id}/cancel`

Apply/finalization still uses standard CRUD tour endpoints to preserve a consistent audit trail.
