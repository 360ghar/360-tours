# Capture log v1

Contract between the 360 Tours mobile app (producer) and the backend capture-stitch code (consumer). Schema id: `tours360.capture-log/1`. Introduced by tours v2 WS1 M1.0 (`docs/design/2026-12-15-tours-v2-design.md`).

## Layout

A capture log is one directory, or a `.zip` of that directory:

```text
session.json
frames/0000.jpg
frames/0001.jpg
...
truth.json        # synthetic captures only (schema tours360.capture-truth/1)
```

The app exports the `.zip` through the share sheet (AirDrop to a Mac in M1.0). The backend reads both forms: `uv run python scripts/replay_capture.py <dir-or-zip> --out <dir>`.

## Rules

- Frame pixels are stored as the sensor delivers them (landscape, EXIF orientation 1). `resolution`, `intrinsics` and `pose` refer to that pixel grid.
- `intrinsics` are in pixels: `fx`, `fy`, `cx`, `cy`.
- `distortion` is reserved for a lens-distortion lookup table (M1.3). M1.0 writes `null`. Mode B uses the iOS distortion-corrected ultra-wide output.
- `pose.orientation_quat` is a unit quaternion `{w, x, y, z}` (tolerance 1e-3) of the camera-to-world rotation:
  - Camera axes (ARKit): +x right, +y up, the camera looks along −z.
  - World: gravity-aligned, +y up. The yaw origin is arbitrary (ARKit: heading at session start).
- `pose.position_m` is the camera position in metres in the same world, or `null` when the pose source has no position (CoreMotion).
- `tracking_quality` ∈ `good | limited | unavailable`. `tracking_backend` ∈ `arkit | coremotion | game_rotation_vector | synthetic`.
- `mode` ∈ `arkit_main | motion_ultrawide | tripod_reference | synthetic`.
- `target` is the planned capture target (`index`, `yaw_deg`, `pitch_deg`), or `null` for a frame captured off-plan.
- `timestamp_s` is seconds since the session started (monotonic clock).
- `exposure` and `white_balance` are `null` when the device does not report them.

Backend code converts poses to the OpenCV frame with `R_cv = C · R · C`, `C = diag(1, −1, −1)` (`360ghar-backend/app/services/capture_stitch/geometry.py`).

## Byte parity

`docs/capture-log-v1.example.json` is the golden example. Three byte-identical copies exist, and each side's tests check its own writer against it:

| Copy | Checked by |
|---|---|
| `360-tours/docs/capture-log-v1.example.json` | canonical |
| `360-tours/mobile/app/test/fixtures/capture_log_v1_example.json` | `mobile/app/test/capture_log_test.dart` |
| `360ghar-backend/tests/fixtures/capture_log/v1_example.json` | `tests/unit/services/capture_stitch/test_log_format.py` |

Change all three together. Key order is the order in the example. Numbers in the example avoid exponent notation, because Dart and Python print exponents differently.
