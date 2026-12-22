package com.tours360.pano_capture

import android.hardware.camera2.CameraCharacteristics as Keys
import android.hardware.camera2.CaptureRequest as Request
import android.hardware.camera2.CaptureResult as Values
import android.os.Handler
import android.os.Looper
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.SurfaceOrientedMeteringPointFactory
import java.util.concurrent.Executor

internal val Values.durationSeconds: Double?
    get() = this[Values.SENSOR_EXPOSURE_TIME]?.takeIf { it > 0 }?.div(1e9)
internal val Values.iso: Double?
    get() = this[Values.SENSOR_SENSITIVITY]?.takeIf { it > 0 }?.toDouble()

internal fun Keys.supports50Hz() = this[Keys.CONTROL_AE_AVAILABLE_ANTIBANDING_MODES]
    ?.contains(Request.CONTROL_AE_ANTIBANDING_MODE_50HZ) == true

/** Apply controls on the main thread and report only what the camera confirms. */
@androidx.annotation.OptIn(ExperimentalCamera2Interop::class)
internal class ExposureLock(
    private val camera: Camera,
    private val characteristics: Keys,
    private val main: Executor
) {
    private val handler = Handler(Looper.getMainLooper())
    private var pending: ((Result<LockResultMsg>) -> Unit)? = null
    private var checkResults = false
    private var focus = false
    private var hz = false
    private val ae = characteristics[Keys.CONTROL_AE_LOCK_AVAILABLE] == true
    private val awb = characteristics[Keys.CONTROL_AWB_LOCK_AVAILABLE] == true
    private var attempt = 0

    fun request(config: LockConfigMsg, callback: (Result<LockResultMsg>) -> Unit) {
        if (pending != null) {
            callback(Result.failure(FlutterError("capture_failed", "Lock already in progress")))
            return
        }
        val current = ++attempt
        pending = callback
        focus = false
        hz = config.antibanding50Hz && characteristics.supports50Hz()
        handler.postDelayed({
            if (attempt == current) cancel("Camera lock timed out")
        }, 6500)
        try {
            val point = SurfaceOrientedMeteringPointFactory(1f, 1f).createPoint(0.5f, 0.5f)
            val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF)
                .disableAutoCancel().build()
            if (!camera.cameraInfo.isFocusMeteringSupported(action)) {
                applyLocks(current)
                return
            }
            val result = camera.cameraControl.startFocusAndMetering(action)
            result.addListener({
                if (current == attempt && pending != null) {
                    focus = runCatching { result.get().isFocusSuccessful }.getOrDefault(false)
                    applyLocks(current)
                }
            }, main)
        } catch (_: Exception) {
            applyLocks(current)
        }
    }

    private fun applyLocks(current: Int) {
        try {
            val options = CaptureRequestOptions.Builder()
            if (ae) options.setCaptureRequestOption(Request.CONTROL_AE_LOCK, true)
            if (awb) options.setCaptureRequestOption(Request.CONTROL_AWB_LOCK, true)
            if (hz) options.setCaptureRequestOption(
                Request.CONTROL_AE_ANTIBANDING_MODE, Request.CONTROL_AE_ANTIBANDING_MODE_50HZ)
            val applied = Camera2CameraControl.from(camera.cameraControl)
                .addCaptureRequestOptions(options.build())
            applied.addListener({
                if (attempt == current && pending != null) {
                    try {
                        applied.get()
                        checkResults = true
                    } catch (_: Exception) {
                        cancel("Lock rejected")
                    }
                }
            }, main)
        } catch (_: Exception) {
            cancel("Lock unavailable")
        }
    }

    fun observe(result: Values) {
        if (!checkResults) return
        val actual = result[Values.CONTROL_AE_ANTIBANDING_MODE]
        finish(Result.success(LockResultMsg(
            exposureLocked = ae && result[Values.CONTROL_AE_LOCK] == true,
            whiteBalanceLocked = awb && result[Values.CONTROL_AWB_LOCK] == true,
            focusLocked = focus,
            antibanding50Hz = hz && actual == Request.CONTROL_AE_ANTIBANDING_MODE_50HZ,
            exposureDurationS = result.durationSeconds, iso = result.iso
        )))
    }

    fun cancel(reason: String) = finish(Result.failure(FlutterError("capture_failed", reason)))

    private fun finish(result: Result<LockResultMsg>) {
        val complete = pending ?: return
        pending = null
        checkResults = false
        handler.removeCallbacksAndMessages(null)
        complete(result)
    }
}
