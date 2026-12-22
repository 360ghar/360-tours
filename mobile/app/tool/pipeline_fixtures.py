"""P1 contract samples. Called by api_fixtures.py with backend schemas on the path."""

from app.schemas.capture import (
    CaptureFrameCreate,
    CaptureFrameResponse,
    CaptureSessionComplete,
    CaptureSessionCreate,
    CaptureSessionDetail,
    CaptureSessionResponse,
)
from app.schemas.tour import (
    AIJobResponse,
    AIJobStatusResponse,
    Scene,
    SceneFromUpload,
    TourAssembleRequest,
    TourUpdate,
)
from app.schemas.tour_intake import SceneBatchDeriveResponse, SceneBatchFromUpload
from app.schemas.tour_pipeline import (
    PanoDeriveResult,
    PanoPreprocessResult,
    PanoStitchV3Result,
    ScenePreprocessOptions,
)
from app.schemas.tour_uploads import (
    TourUploadAbort,
    TourUploadComplete,
    TourUploadCreate,
    TourUploadRefresh,
    TourUploadResult,
    TourUploadTicket,
)


def request_schemas():
    return {
        cls.__name__: cls.model_json_schema()
        for cls in (
            CaptureSessionCreate, CaptureFrameCreate, CaptureSessionComplete,
            TourUploadCreate, TourUploadRefresh, TourUploadComplete, TourUploadAbort,
            SceneBatchFromUpload, SceneFromUpload, TourAssembleRequest, ScenePreprocessOptions, TourUpdate,
        )
    }


def request(cls, **data):
    return cls.model_validate(data).model_dump(mode="json", exclude_unset=True)


def fixtures(dump, scene, job, tour_id, scene_id, now):
    key = "t/demo/frames/first.jpg"
    pano = "t/demo/originals/pano.jpg"
    transfer = {"kind": "capture_frame", "content_type": "image/jpeg", "size_bytes": 12}
    session = {
        "id": "session", "title": "Bedroom", "user_id": 7, "status": "draft",
        "progress": 0, "tour_id": tour_id, "created_tour": True, "created_at": now,
        "updated_at": now,
        "capture_meta": {"capture_mode": "arkit_main", "lens": "wide", "pose_source": "arkit"},
    }
    frame = request(
        CaptureFrameCreate,
        room_id="room", room_label="Bedroom", waypoint_id="w0", waypoint_index=0,
        frame_index=0, r2_key=key,
        metadata={
            "timestamp_s": 1.25,
            "pose": {
                "orientation_quat": {"w": 1, "x": 0, "y": 0, "z": 0},
                "position_m": {"x": 1, "y": 2, "z": 3},
                "tracking_backend": "arkit", "tracking_quality": "good",
            },
            "camera": {
                "intrinsics": {"fx": 800, "fy": 810, "cx": 400, "cy": 300},
                "resolution": [800, 600],
            },
            "exposure": {"duration_s": 0.01, "iso": 100, "locked": True},
            "white_balance": {"gains_rgb": [2, 1, 3], "locked": False},
            "target": {"index": 0, "pitch_deg": 0, "yaw_deg": 0},
            "compass_heading_deg": 42,
        },
    )
    registered = dump(
        CaptureFrameResponse, dict(frame, id="frame", session_id="session", created_at=now)
    )
    item = {
        "room_id": "room", "waypoint_id": "w0", "scene_id": scene_id,
        "job_id": "stitch", "status": "completed", "frame_count": 2,
        "replaced": True, "next_job_id": "privacy",
    }
    stitch = dump(PanoStitchV3Result, {
        "scene_id": scene_id, "passed": True, "original_key": pano,
        "quality": {
            "width": 8192, "height": 4096, "frames": 2, "frames_used": 2,
            "main_component_fraction": 1, "coverage": 1, "passed": True,
        },
        "next_job_id": "privacy", "next_job_type": "pano_preprocess",
    })
    derive = dump(PanoDeriveResult, {
        "scene_id": scene_id, "width": 8192, "height": 4096,
        "web_url": "https://cdn.test/web", "thumbnail_url": "https://cdn.test/thumb",
        "vr_url": "https://cdn.test/vr",
    })
    processed = dump(PanoPreprocessResult, {
        "scene_id": scene_id, "kind": "full", "derive": derive,
        "privacy": {
            "detector": "cpu", "faces": {"status": "blurred", "count": 2},
            "plates": {"status": "none_found"},
        },
    })
    pending = scene(scene_id, 0, image_url="", is_processed=False, assets={"original": {"key": pano}})
    image_job = job("pending", id="privacy", job_type="pano_preprocess")

    def completed(job_id, kind, result):
        return dump(AIJobStatusResponse, {
            "job": job("completed", id=job_id, job_type=kind, progress=100),
            "result": result,
        })

    return {
        "create": request(
            CaptureSessionCreate, title="Bedroom", capture_meta=session["capture_meta"],
            device_info={"platform": "ios", "model": "Test"},
            location={"latitude": 28.45, "longitude": 77.05, "heading_deg": 42},
        ),
        "created": dump(CaptureSessionResponse, session),
        "frame": frame, "registered": registered,
        "detail": dump(CaptureSessionDetail, dict(session, frames=[registered], frame_count=1)),
        "replace": request(
            CaptureSessionComplete,
            replace=[{"room_id": "room", "waypoint_id": "w0", "scene_id": scene_id}],
        ),
        "completed": dump(CaptureSessionResponse, dict(
            session, status="ready",
            processing={"started_at": now, "items": [item], "skipped": []},
        )),
        "ticket_request": request(TourUploadCreate, filename="first.jpg", **transfer),
        "single": dump(TourUploadTicket, {
            "key": key, "kind": "capture_frame", "multipart": False,
            "url": "https://storage.test/put?signature=placeholder",
            "headers": {"Content-Type": "image/jpeg", "Content-Length": "12"},
            "expires_at": "2032-01-01T09:00:00Z",
        }),
        "multi": dump(TourUploadTicket, {
            "key": pano, "kind": "pano_original", "multipart": True, "part_size": 7,
            "multipart_upload_id": "multipart",
            "parts": [
                {"part_number": n, "url": f"https://storage.test/{n}?signature=placeholder"}
                for n in (1, 2)
            ],
            "expires_at": "2032-01-01T09:00:00Z",
        }),
        "stored": dump(TourUploadResult, dict(transfer, key=key)),
        "batch": request(SceneBatchFromUpload, items=[
            {"original_key": pano, "filename": "Dining.jpg"}, {"original_key": "wrong"},
        ]),
        "batch_response": dump(SceneBatchDeriveResponse, {"items": [
            {"index": 0, "original_key": pano, "scene": pending, "job": image_job},
            {"index": 1, "original_key": "wrong", "error": {
                "code": "NOT_A_PANORAMA", "message": "Choose a 360 photo",
            }},
        ]}),
        "failed_scene": dump(Scene, dict(pending, processing_error="PRIVACY_UNAVAILABLE", assets=None)),
        "assemble": request(TourAssembleRequest),
        "assembly": dump(AIJobResponse, {"job": job("pending", job_type="generate_tour", scene_id=None)}),
        "retry": dump(AIJobResponse, {"job": image_job}),
        "stitch": completed("stitch", "pano_stitch_v3", stitch),
        "preprocess": completed("privacy", "pano_preprocess", processed),
        "derive": completed("delivery", "pano_derive", derive),
    }
