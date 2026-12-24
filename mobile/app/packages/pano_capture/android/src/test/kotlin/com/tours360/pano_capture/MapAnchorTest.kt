package com.tours360.pano_capture

import org.junit.Assert.*
import org.junit.Test

class MapAnchorTest {
    private val now = 1_250_000_000L
    private val upright = floatArrayOf(0.707107f, 0f, 0f, 0.707107f, 0.25f)

    @Test fun convertsVectorAccuracyAndUsesTheSensorClock() {
        val sample = northAttitude(upright, now, now + 15_000_000L, true)
        assertNotNull(sample)
        assertEquals(1.25, sample!!.attitudeTimestampS!!, 1e-9)
        assertEquals(0.707107, sample.qw!!, 1e-5)
        assertEquals(0.707107, sample.qx!!, 1e-5)
        assertEquals(HeadingFrameMsg.MAGNETIC_ENU, sample.headingFrame)
        assertEquals(Math.toDegrees(0.25), sample.headingAccuracyDeg!!, 1e-5)
        assertNull(sample.latitude)
        assertNull(sample.declinationDeg)
    }

    @Test fun handlesAThreeComponentSensorWithoutInventingAccuracy() {
        val sample = northAttitude(upright.copyOf(3), now, now, true)
        assertEquals(0.707107, sample!!.qw!!, 1e-5)
        assertNull(sample.headingAccuracyDeg)
    }

    @Test fun rejectsOldInvalidAndUnreliableReadings() {
        assertNull(northAttitude(upright, now - 800_000_000L, now, true))
        assertNull(northAttitude(upright, now + 1L, now, true))
        assertNull(northAttitude(upright, now, now, false))
        assertNull(northAttitude(floatArrayOf(), now, now, true))
        assertNull(northAttitude(floatArrayOf(0f, 0f, 0f, 0f), now, now, true))
        assertNull(northAttitude(floatArrayOf(Float.NaN, 0f, 0f), now, now, true))
        for (error in listOf(-1f, Float.NaN, 0.9f)) {
            assertNull(northAttitude(upright.clone().also { it[4] = error }, now, now, true))
        }
    }
}
