package com.tours360.pano_capture

import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.sin
import kotlin.math.sqrt

/** Coordinates are relative to the active pixel grid of the physical lens. */
internal data class Crop(val x: Int, val y: Int, val width: Int, val height: Int) {
    fun fourThirds(): Crop {
        val w = minOf(width, height * 4 / 3)
        val h = minOf(height, width * 3 / 4)
        return Crop(x + (width - w) / 2, y + (height - h) / 2, w, h)
    }
}

internal data class Pinhole(val fx: Double, val fy: Double, val cx: Double, val cy: Double)

internal fun intrinsics(
    crop: Crop,
    width: Int,
    height: Int,
    calibrated: Pinhole?,
    focalMm: Double,
    sensorWidthMm: Double,
    pixelWidth: Int
): Pinhole {
    require(width > 0 && height > 0 && crop.width > 0 && crop.height > 0)
    val sx = width.toDouble() / crop.width
    val sy = height.toDouble() / crop.height
    val k = if (calibrated != null) {
        Pinhole(calibrated.fx * sx, calibrated.fy * sy,
            (calibrated.cx - crop.x) * sx, (calibrated.cy - crop.y) * sy)
    } else {
        require(focalMm > 0 && sensorWidthMm > 0 && pixelWidth > 0)
        val f = focalMm * pixelWidth / sensorWidthMm
        Pinhole(f * sx, f * sy, width / 2.0, height / 2.0)
    }
    require(k.fx.isFinite() && k.fx > 0 && k.fy.isFinite() && k.fy > 0)
    require(k.cx in 0.0..width.toDouble() && k.cy in 0.0..height.toDouble())
    return k
}

internal fun rgbGains(red: Float, even: Float, odd: Float, blue: Float) =
    listOf(red.toDouble(), (even.toDouble() + odd) / 2, blue.toDouble())

internal fun matchesUltraWide(expected: String, active: String?, minimum: Float, zoom: Float?) =
    active == expected && minimum > 0 && minimum < 1 &&
        zoom != null && zoom < 1 && abs(minimum - zoom) <= 0.005f

internal fun sensorNativeJpeg(width: Int, height: Int, expectedW: Int, expectedH: Int, exif: Int) =
    width == expectedW && height == expectedH && height > 0 &&
        width >= height && abs(width * 3L - height * 4L) <= 4 &&
        (exif == 0 || exif == 1)

internal data class Rotation(val w: Double, val x: Double, val y: Double, val z: Double) {
    fun normalized(): Rotation {
        val n = sqrt(w * w + x * x + y * y + z * z)
        require(n.isFinite() && n > 1e-8)
        return Rotation(w / n, x / n, y / n, z / n)
    }

    fun slerp(other: Rotation, t: Double): Rotation {
        val dot = w * other.w + x * other.x + y * other.y + z * other.z
        // q and -q represent the same attitude. Use the shorter arc.
        val theta = acos(abs(dot).coerceAtMost(1.0))
        fun coefficient(fraction: Double): Double =
            if (theta < 0.001) fraction else sin(fraction * theta) / sin(theta)
        val a = coefficient(1 - t)
        val b = if (dot < 0) -coefficient(t) else coefficient(t)
        return Rotation(a * w + b * other.w, a * x + b * other.x,
            a * y + b * other.y, a * z + b * other.z).normalized()
    }
}

internal data class Reading(val ns: Long, val q: Rotation, val limited: Boolean)

/** Elapsed realtime, like SENSOR_TIMESTAMP for a verified REALTIME camera. */
internal class PoseBuffer {
    private val samples = ArrayDeque<Reading>()

    @Synchronized fun add(sample: Reading) {
        if (sample.ns <= (samples.lastOrNull()?.ns ?: 0)) return
        samples.addLast(sample)
        while (sample.ns - samples.first().ns > 3_000_000_000L || samples.size > 1024) {
            samples.removeFirst()
        }
    }

    @Synchronized fun at(ns: Long): Reading? {
        val i = samples.indexOfFirst { it.ns >= ns }
        if (i < 0) return null
        val end = samples[i]
        if (end.ns == ns) return end
        if (i == 0) return null
        val start = samples[i - 1]
        val gap = end.ns - start.ns
        // SENSOR_DELAY_GAME typically gives 20 ms. Fail closed on lost samples.
        if (gap > 60_000_000L) return null
        return Reading(ns, start.q.slerp(end.q, (ns - start.ns).toDouble() / gap),
            start.limited || end.limited)
    }
}

/** A still's image and its Camera2 result can arrive in either order. */
internal class ShutterResults<T : Any> {
    private val lock = ReentrantLock()
    private val changed = lock.newCondition()
    private val results = linkedMapOf<Long, T>()

    fun put(timestamp: Long, result: T) = lock.withLock {
        results[timestamp] = result
        if (results.size > 32) results.remove(results.keys.first())
        changed.signalAll()
    }

    // Only on the JPEG worker. Never wait on the UI or Camera2 callback thread.
    fun await(timestamp: Long, timeoutMs: Long): T? = lock.withLock {
        val deadline = System.nanoTime() + timeoutMs * 1_000_000
        while (!results.containsKey(timestamp)) {
            val left = deadline - System.nanoTime()
            if (left <= 0) return null
            changed.awaitNanos(left)
        }
        results.remove(timestamp)
    }
}
