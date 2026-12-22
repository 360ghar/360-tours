package com.tours360.pano_capture

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationManager
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import kotlin.math.sqrt

/** One foreground read on the main looper. Reserve the end of the budget
 * for a fresh attitude so a slow GPS receiver never ages the compass. */
internal class MapAnchorReader(private val context: Context) : SensorEventListener {
    private val handler = Handler(Looper.getMainLooper())
    private var callback: ((Result<MapAnchorMsg>) -> Unit)? = null
    private var signal: CancellationSignal? = null
    private var sensors: SensorManager? = null
    private var observing = false
    private var fix: Location? = null

    fun read(request: MapAnchorRequestMsg, reply: (Result<MapAnchorMsg>) -> Unit) {
        callback = reply
        val timeout = request.timeoutMs.coerceIn(1, 5000)
        handler.postDelayed({ finish(null) }, timeout)
        if (!request.wantLocation || timeout < 600) {
            sampleAttitude()
            return
        }
        val budget = timeout - 500
        handler.postDelayed({ sampleAttitude() }, budget)
        val manager = context.getSystemService(LocationManager::class.java)
        if (manager == null) {
            sampleAttitude()
            return
        }
        val gps = LocationManager.GPS_PROVIDER
        val network = LocationManager.NETWORK_PROVIDER
        fun enabled(provider: String) = runCatching { manager.isProviderEnabled(provider) }.getOrDefault(false)
        val useNetwork = enabled(network)
        val useGps = granted(Manifest.permission.ACCESS_FINE_LOCATION) && enabled(gps)
        if (useGps && useNetwork) {
            handler.postDelayed({ if (!observing && callback != null) locate(manager, network) },
                budget * 3 / 5)
        }
        when {
            useGps -> locate(manager, gps, if (useNetwork) network else null)
            useNetwork -> locate(manager, network)
            else -> sampleAttitude()
        }
    }

    private fun granted(permission: String) =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    private fun locate(manager: LocationManager, provider: String, fallback: String? = null) {
        signal?.cancel()
        val current = CancellationSignal()
        signal = current
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) !=
            PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) !=
            PackageManager.PERMISSION_GRANTED) {
            sampleAttitude()
            return
        }
        fun handle(location: Location?) {
            if (current !== signal || callback == null || observing) return
            if (location != null &&
                SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos in 0L..60_000_000_000L &&
                location.latitude in -90.0..90.0 && location.longitude in -180.0..180.0) {
                fix = location
            } else if (fallback != null) {
                locate(manager, fallback)
                return
            }
            sampleAttitude()
        }
        try {
            LocationManagerCompat.getCurrentLocation(manager, provider, current,
                ContextCompat.getMainExecutor(context)) { handle(it) }
        } catch (_: RuntimeException) {
            handle(null)
        }
    }

    private fun sampleAttitude() {
        if (callback == null || observing) return
        observing = true
        signal?.cancel()
        signal = null
        val registered = runCatching {
            val manager = context.getSystemService(SensorManager::class.java) ?: return@runCatching false
            sensors = manager
            val sensor = manager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) ?: return@runCatching false
            manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME, handler)
        }.getOrDefault(false)
        if (!registered) finish(null)
    }

    override fun onSensorChanged(event: SensorEvent) {
        val attitude = northAttitude(event.values, event.timestamp, SystemClock.elapsedRealtimeNanos(),
            event.accuracy >= SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM) ?: return
        finish(attitude)
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit

    fun cancel() {
        fix = null
        finish(null)
    }

    private fun finish(attitude: MapAnchorMsg?) {
        val reply = callback ?: return
        callback = null
        handler.removeCallbacksAndMessages(null)
        signal?.cancel()
        signal = null
        sensors?.unregisterListener(this)
        sensors = null
        val base = attitude ?: MapAnchorMsg()
        val location = fix
        fix = null
        if (location == null || (!granted(Manifest.permission.ACCESS_COARSE_LOCATION) &&
                !granted(Manifest.permission.ACCESS_FINE_LOCATION))) {
            reply(Result.success(base))
            return
        }
        val altitude = location.altitude.takeIf { location.hasAltitude() && it.isFinite() }
        val declination = runCatching {
            GeomagneticField(location.latitude.toFloat(), location.longitude.toFloat(),
                (altitude ?: 0.0).toFloat(), System.currentTimeMillis()).declination.toDouble()
        }.getOrNull()?.takeIf { it.isFinite() }
        reply(Result.success(base.copy(
            latitude = location.latitude,
            longitude = location.longitude,
            altitudeM = altitude,
            accuracyM = location.accuracy.toDouble().takeIf { location.hasAccuracy() && it.isFinite() && it >= 0 },
            declinationDeg = declination,
        )))
    }
}

/** Rotation vector components are x,y,z[,w[,estimated heading error in radians]]. */
internal fun northAttitude(values: FloatArray, timestampNs: Long, nowNs: Long, reliable: Boolean): MapAnchorMsg? {
    if (!reliable || values.size < 3 || timestampNs <= 0 || nowNs - timestampNs !in 0L..250_000_000L) return null
    val x = values[0].toDouble()
    val y = values[1].toDouble()
    val z = values[2].toDouble()
    val xyz = x * x + y * y + z * z
    val w = values.getOrNull(3)?.toDouble() ?: sqrt((1.0 - xyz).coerceAtLeast(0.0))
    if (xyz + w * w !in 0.99..1.01) return null
    val q = Rotation(w, x, y, z).normalized()
    val accuracy = values.getOrNull(4)?.let { Math.toDegrees(it.toDouble()) }
    if (accuracy != null && accuracy !in 0.0..30.0) return null
    return MapAnchorMsg(qw = q.w, qx = q.x, qy = q.y, qz = q.z,
        headingFrame = HeadingFrameMsg.MAGNETIC_ENU, headingAccuracyDeg = accuracy,
        attitudeTimestampS = timestampNs * 1e-9)
}
