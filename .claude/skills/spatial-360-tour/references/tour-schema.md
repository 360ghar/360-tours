# tour.json schema reference

This is the local draft format that `web/src/pages/LocalTourPage.tsx` reads. It follows the
API types in `web/src/types/index.ts` (`Tour`, `Scene`, `Hotspot`, `SceneMetadata`), with the
differences below. The draft is not a request body: the API rejects a key that it does not
know with HTTP 422 (`WriteModel` in `360ghar-backend/app/schemas/base.py`), so convert a draft
before you send it.

- `image_url`: locally a path relative to the seed property folder
  (`../360ghar-backend/seed_data/hardcoded/properties/<id>/`), for example
  `equirectangular_images/foo.webp`; in production a CDN URL.
- `metadata`: the API `Scene` field is `scene_metadata`. `LocalTourPage` maps `metadata` to
  `scene_metadata`. For the API, rename the key.
- `caption` and `narration_script`: top-level keys in the draft. The API `Scene` has no such
  top-level keys; the API `SceneMetadata` has them (`caption` up to 500 characters,
  `narration_script` up to 5000). For the API, move both into `scene_metadata`. The local
  viewer ignores them.

Paths in this file are relative to the `360-tours` repo root.

## Table of contents
- [Top-level tour object](#top-level-tour-object)
- [Scene object](#scene-object)
  - [Tours v2 scene fields](#tours-v2-scene-fields)
- [Hotspot object](#hotspot-object)
- [Hotspot content by type](#hotspot-content-by-type)
- [Coordinate math](#coordinate-math)
- [Edge cases](#edge-cases)

## Top-level tour object

```jsonc
{
  "title": "The Aurelia Sky Residence",   // string, required
  "generator": "spatial-ai-v1",            // string, optional provenance tag
  "initial_scene_id": "entrance",          // string, must equal one scene id
  "scenes": [ /* Scene[] */ ]              // required, order doesn't matter (order_index does)
}
```

## Scene object

```jsonc
{
  "id": "living_room",                     // string, stable & unique within the tour
  "title": "Luxury High-Rise Living Room", // string
  "description": "2–4 sentences…",         // string
  "caption": "Sea-view sunken lounge",     // string, ≤8 words (authoring field, viewer ignores)
  "narration_script": "As you step in…",   // string, one spoken paragraph (authoring field)
  "image_url": "equirectangular_images/living_room_panorama.webp",  // relative to the seed property folder
  "order_index": 1,                        // number, walk order
  "provenance": "ai_generated",            // required; see "Tours v2 scene fields"
  "metadata": {                            // local key; the API key is scene_metadata
    "initial_view": { "yaw": 0, "pitch": 0, "zoom": 0 }
  },
  "hotspots": [ /* Hotspot[] */ ]
}
```

In the draft, keep `caption` and `narration_script` top-level: the evals and the seed tours
read them there, and `LocalTourPage` ignores them. The API stores them in `SceneMetadata`
(`scene_metadata.caption`, `scene_metadata.narration_script`), not on the top-level `Scene`,
so a conversion for the API moves them there (see the differences at the top of this file).

`SceneMetadata` may also carry `camera` (`{fov, min_fov, max_fov}`), `gps`
(`{latitude, longitude}`), and `exif` — omit unless you have real values. Default
`initial_view` is `{yaw:0, pitch:0, zoom:0}` (zoom 0 = wide view).

### Tours v2 scene fields

Tours v2 adds three top-level scene keys (not `metadata` keys). Always write `provenance`.
Omit `position_m` and `heading_deg` unless they are known.

```jsonc
{
  "position_m": { "x": 3.2, "y": 0, "z": -1.5, "estimated": true }, // metres; agent always writes estimated: true
  "heading_deg": 90,                       // number, degrees
  "provenance": "ai_generated"             // required; seed panoramas: ai_generated. One of camera_360 | phone_stitch | rendered_from_plan | video_keyframe | ai_edited | ai_generated
}
```

- `position_m` `{x, y, z, estimated}`: metres, +y up, origin at the first scene (backend
  `ScenePosition`; `estimated` defaults to `true`).
  Every `position_m` that the agent writes has `"estimated": true`. The skill never writes
  `"estimated": false`, because a person confirms a position in the editor.
- `heading_deg`: degrees.
- `provenance`: one of `camera_360`, `phone_stitch`, `rendered_from_plan`,
  `video_keyframe`, `ai_edited`, `ai_generated`. AI output must carry it, so that tours v2
  can show its label ("AI visualisation — artist's impression"). Seed panoramas are AI
  output: each seed `property.json` holds the image-generation data (`style_guide`,
  `master_grid.prompt`). Write `ai_generated` for them. For another source, ask the user.
  Never omit `provenance`.

## Hotspot object

```jsonc
{
  "id": "living_room->kitchen",            // string, convention "<src>-><dst>"
  "type": "navigation",                    // navigation | info | audio | video | link | custom
  "target_scene_id": "kitchen",            // string|null — required for navigation, null otherwise
  "title": "Luxury Open-Plan Kitchen",     // string — for nav, use the target scene's title
  "position": { "yaw": -88, "pitch": -30 },// degrees; pitch < 0 = toward floor
  "order_index": 1,                        // number, optional
  "custom_data": {                         // free-form; used for provenance
    "auto_generated": true,
    "opening_type": "passage"              // passage|door|open_archway|glass_sliding_door
  }
}
```

Optional presentation fields (rarely needed for auto-tours): `icon`, `icon_name`,
`icon_color`, `icon_size`, `description`, `content`, `is_active`. Navigation pucks are styled
by the viewer automatically, so leave them unset.

## Hotspot content by type

For auto-generated property tours you almost always emit `navigation` only. The other types
exist in the schema; their `content` shapes (set `content` to the matching object):

| type | content shape |
|------|---------------|
| `navigation` | no `content`; uses `target_scene_id` |
| `info` | `{ "kind": "info", "text": "…", "image_url"?: "…", "html"?: "…" }` |
| `audio` | `{ "kind": "audio", "audio_url": "https://…/clip.mp3", "autoplay"?: true }` |
| `video` | `{ "kind": "video", "video_url"?: "…", "youtube_id"?: "…", "autoplay"?: false, "poster"?: "…" }` |
| `link` | `{ "kind": "link", "url": "https://…", "target": "_blank" }` |
| `custom` | `{ "kind": "custom", "html": "<div>…</div>" }` |

(Audio narration as actual playback would be an `audio` hotspot with autoplay — out of scope
here since this skill emits narration *text* only.)

## Coordinate math

```
image W×H, equirectangular (W:H == 2:1)

pixel → angle:   yaw = (x / W) * 360 − 180        pitch = 90 − (y / H) * 180
angle → pixel:   x = ((yaw + 180) mod 360)/360 * W    y = (90 − pitch)/180 * H

yaw   ∈ [−180, 180]   0 = image center, + = right, − = left
pitch ∈ [−90, 90]     0 = horizon, + = up, − = down
```

Navigation pucks: `yaw` = doorway center, `pitch` on the floor just inside the opening —
roughly −25..−40 for a normal doorway, as shallow as −15..−22 for one across a large open
room, steeper (−40..−45) for one right beside you. Anything shallower than ≈−10 is drifting
toward the horizon. No offset between stored degrees and viewer radians — `degreesToRadians`
is the only transform (`web/src/utils/coordinates.ts`).

## Edge cases

- **Scrambled filenames** (00101) — classify from pixels, never the name.
- **Missing entrance pano** — start scene falls back to `living_room`, then most-connected.
- **Two of the same room** (e.g. two bedrooms / two balconies) — keep as distinct scenes
  (`bedroom`, `bedroom_2`); don't merge. Match through-door detail to disambiguate links.
- **AI-generated panoramas** aren't always globally consistent room-to-room; bidirectional
  matching + connectivity repair compensates.
- **Low-resolution source** (~1774×887) → a few-degree yaw error is normal; pucks still land
  in the doorway. Fine-tune borderline ones with the overlay. The harness `?calibrate=1`
  mode can also read angles, but only for a folder that has a seed `tour.json`.
