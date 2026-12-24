package com.tours360.pano_capture

import android.content.Context
import android.graphics.Rect
import android.hardware.Sensor
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics as Keys
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureResult as Values
import android.hardware.camera2.TotalCaptureResult
import android.os.Build
import androidx.annotation.RequiresApi

/** Query CameraManager on the worker. Camera2 can hide physical calibration
 * before the camera permission prompt, so resolve it again on start.
 */
internal fun capability(context: Context): CapabilityMsg {
    val info = context.packageManager.getPackageInfo(context.packageName, 0)
    @Suppress("DEPRECATION")
    val build = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
    val device = DeviceMsg("android", Build.MODEL, Build.VERSION.RELEASE,
        "${info.versionName}+$build")
    val motion = context.getSystemService(SensorManager::class.java)
        ?.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR) != null
    val profile = if (Build.VERSION.SDK_INT >= 30) findCamera(context) else null
    return CapabilityMsg(
        arkitHighRes = false, ultraWideAvailable = profile != null, motionAvailable = motion,
        device = device, sensorOrientationDeg = profile?.orientation?.toLong(),
        minZoomRatio = profile?.zoom?.toDouble()
    )
}

@RequiresApi(30)
internal fun findCamera(context: Context): CameraProfile? {
    val manager = context.getSystemService(CameraManager::class.java) ?: return null
    for (id in manager.cameraIdList) {
        val c = runCatching { manager.getCameraCharacteristics(id) }.getOrNull() ?: continue
        if (c[Keys.LENS_FACING] != Keys.LENS_FACING_BACK) continue
        val orientation = c[Keys.SENSOR_ORIENTATION] ?: continue
        val zoom = c[Keys.CONTROL_ZOOM_RATIO_RANGE]?.lower ?: continue
        if (orientation != 90 && orientation != 270 || zoom <= 0 || zoom >= 1) continue
        if (!c.realtime() || c.physicalCameraIds.isEmpty()) continue
        if (Values.LOGICAL_MULTI_CAMERA_ACTIVE_PHYSICAL_ID !in c.availableCaptureResultKeys ||
            Values.CONTROL_ZOOM_RATIO !in c.availableCaptureResultKeys) continue
        return CameraProfile(id, orientation, zoom, c)
    }
    return null
}

private fun Keys.realtime() =
    this[Keys.SENSOR_INFO_TIMESTAMP_SOURCE] == Keys.SENSOR_INFO_TIMESTAMP_SOURCE_REALTIME

internal data class CameraProfile(
    val id: String,
    val orientation: Int,
    val zoom: Float,
    val logical: Keys
) {
    @RequiresApi(30)
    fun wideLens(context: Context): WideLens {
        val manager = requireNotNull(context.getSystemService(CameraManager::class.java))
        val cameras = logical.physicalCameraIds.mapNotNull { physicalId ->
            val c = runCatching { manager.getCameraCharacteristics(physicalId) }.getOrNull()
                ?: return@mapNotNull null
            val width = c[Keys.SENSOR_INFO_PHYSICAL_SIZE]?.width ?: return@mapNotNull null
            val focal = c[Keys.LENS_INFO_AVAILABLE_FOCAL_LENGTHS]?.minOrNull() ?: return@mapNotNull null
            if (width <= 0f || focal <= 0f) return@mapNotNull null
            Triple(physicalId, c, focal / width)
        }
        val wide = cameras.minByOrNull { it.third }
            ?: throw FlutterError("unsupported", "No physical camera metadata")
        // A logical zoom ratio alone does not prove that the lens switched.
        if (cameras.none { it.third > wide.third * 1.1f } || !wide.second.realtime() ||
            wide.second[Keys.SENSOR_ORIENTATION] != orientation) {
            throw FlutterError("unsupported", "Cannot verify the ultra-wide sensor and clock")
        }
        return WideLens(this, wide.first, wide.second)
    }
}

@RequiresApi(30)
internal class WideLens(val profile: CameraProfile, private val id: String, private val sensor: Keys) {
    fun matches(result: TotalCaptureResult) = matchesUltraWide(
        id, result[Values.LOGICAL_MULTI_CAMERA_ACTIVE_PHYSICAL_ID],
        profile.zoom, result[Values.CONTROL_ZOOM_RATIO]
    )

    fun intrinsicsOf(result: TotalCaptureResult, w: Int, h: Int): IntrinsicsMsg {
        require(matches(result))
        // A logical SCALER_CROP_REGION describes the virtual camera, not
        // this lens. Use only a physical crop, else the full active array
        // at the smallest zoom. Convert calibration to active coordinates.
        @Suppress("DEPRECATION")
        val physical = result.physicalCameraResults[id]
        val active = requireNotNull(sensor[Keys.SENSOR_INFO_ACTIVE_ARRAY_SIZE])
        val pre = sensor[Keys.SENSOR_INFO_PRE_CORRECTION_ACTIVE_ARRAY_SIZE] ?: active
        val region = physical?.get(Values.SCALER_CROP_REGION) ?: Rect(0, 0, active.width(), active.height())
        val crop = Crop(region.left, region.top, region.width(), region.height()).fourThirds()
        val params = physical?.get(Values.LENS_INTRINSIC_CALIBRATION)
            ?: sensor[Keys.LENS_INTRINSIC_CALIBRATION]
        val calibrated = params?.takeIf { it.size >= 4 && it[0] > 0 && it[1] > 0 }?.let {
            Pinhole(it[0].toDouble(), it[1].toDouble(),
                it[2].toDouble() + pre.left - active.left, it[3].toDouble() + pre.top - active.top)
        }
        val mm = physical?.get(Values.LENS_FOCAL_LENGTH)
            ?: sensor[Keys.LENS_INFO_AVAILABLE_FOCAL_LENGTHS]?.minOrNull()
        val k = intrinsics(
            crop, w, h, calibrated, mm?.toDouble() ?: 0.0,
            sensor[Keys.SENSOR_INFO_PHYSICAL_SIZE]?.width?.toDouble() ?: 0.0,
            sensor[Keys.SENSOR_INFO_PIXEL_ARRAY_SIZE]?.width ?: 0
        )
        return IntrinsicsMsg(k.fx, k.fy, k.cx, k.cy, w.toLong(), h.toLong(), profile.orientation.toLong())
    }
}
