package com.tours360.pano_capture

import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager

/** The game rotation vector intentionally ignores magnetic north. */
internal class PoseSource(
    private val sensors: SensorManager,
    private val send: (PoseMsg) -> Unit
) : SensorEventListener {
    private val samples = PoseBuffer()
    private var lastSent = 0L
    private var running = false

    fun start() {
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
            ?: throw FlutterError("unsupported", "Game rotation vector unavailable")
        running = sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
        if (!running) throw FlutterError("unsupported", "Cannot subscribe to device motion")
    }

    fun stop() {
        running = false
        sensors.unregisterListener(this)
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (!running || event.values.size < 3) return
        val q = FloatArray(4)
        SensorManager.getQuaternionFromVector(q, event.values)
        val rotation = runCatching {
            Rotation(q[0].toDouble(), q[1].toDouble(), q[2].toDouble(), q[3].toDouble()).normalized()
        }.getOrNull() ?: return
        val sample = Reading(event.timestamp, rotation,
            event.accuracy <= SensorManager.SENSOR_STATUS_ACCURACY_LOW)
        samples.add(sample)
        if (sample.ns - lastSent >= 33_333_334L) {
            lastSent = sample.ns
            send(sample.message())
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    fun receiving(nowNs: Long) = lastSent > 0 && nowNs - lastSent in 0L..1_000_000_000L

    fun at(shutterNs: Long): PoseMsg {
        val sample = samples.at(shutterNs)
            ?: throw FlutterError("capture_failed", "Motion samples do not bracket the exposure")
        return sample.message()
    }

    private fun Reading.message() = PoseMsg(
        q.w, q.x, q.y, q.z, frame = PoseFrameMsg.ANDROID_DEVICE,
        trackingQuality = if (limited) "limited" else "good",
        timestampS = ns / 1e9
    )
}
