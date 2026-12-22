package com.tours360.pano_capture

import kotlin.math.sqrt
import org.junit.Assert.*
import org.junit.Test

class CameraMathTest {
    private val sensor = Crop(0, 0, 4000, 3000)
    private val identity = Rotation(1.0, 0.0, 0.0, 0.0)
    private val halfTurn = Rotation(0.0, 0.0, 0.0, 1.0)

    @Test fun physicalSensorFallbackRescalesFocalLength() {
        val k = intrinsics(sensor, 2000, 1500, null, 2.0, 5.0, 4000)
        assertEquals(Pinhole(800.0, 800.0, 1000.0, 750.0), k)
        assertThrows(IllegalArgumentException::class.java) {
            intrinsics(sensor, 2000, 1500, null, 2.0, 0.0, 4000)
        }
    }

    @Test fun activeCalibrationAccountsForCropAndScale() {
        val calibrated = Pinhole(2100.0, 2080.0, 2030.0, 1470.0)
        val crop = Crop(400, 300, 3200, 2400)
        val k = intrinsics(crop, 1600, 1200, calibrated, 0.0, 0.0, 0)
        assertEquals(Pinhole(1050.0, 1040.0, 815.0, 585.0), k)
        assertEquals(Crop(400, 0, 3200, 2400), Crop(0, 0, 4000, 2400).fourThirds())
        assertEquals(Crop(4, 110, 4000, 3000), Crop(4, 10, 4000, 3200).fourThirds())
    }

    @Test fun rotationUsesShortArcAndNormalizedWeights() {
        val q = identity.slerp(halfTurn, 0.5)
        assertEquals(sqrt(0.5), q.w, 1e-6)
        assertEquals(sqrt(0.5), q.z, 1e-6)
        assertEquals(identity, identity.slerp(Rotation(-1.0, 0.0, 0.0, 0.0), 0.25))
    }

    @Test fun shutterRequiresBracketingSamplesInABoundedWindow() {
        val ring = PoseBuffer()
        ring.add(Reading(10_000_000L, identity, false))
        ring.add(Reading(30_000_000L, halfTurn, true))
        val atShutter = ring.at(20_000_000L)!!
        assertEquals(sqrt(0.5), atShutter.q.z, 1e-6)
        assertTrue(atShutter.limited)
        assertNull(ring.at(9_000_000L))
        assertNull(ring.at(31_000_000L))
        ring.add(Reading(300_000_000L, identity, false))
        assertNull(ring.at(120_000_000L))
        ring.add(Reading(2_000_000_000L, halfTurn, false))
        assertNotNull(ring.at(20_000_000L))
        ring.add(Reading(5_000_000_000L, identity, false))
        assertNull(ring.at(20_000_000L))
    }

    @Test fun stillMatchesOnlyItsOwnTimestampEvenWhenImageArrivesFirst() {
        val results = ShutterResults<String>()
        results.put(1, "older")
        assertNull(results.await(2, 1))
        val writer = Thread { results.put(2, "still") }
        writer.start()
        assertEquals("still", results.await(2, 1000))
        writer.join()
        assertNull(results.await(2, 1))
    }

    @Test fun lensSwitchAndUnverifiedZoomAreRejected() {
        assertTrue(matchesUltraWide("2", "2", 0.5f, 0.5f))
        assertFalse(matchesUltraWide("2", "1", 0.5f, 0.5f))
        assertFalse(matchesUltraWide("2", null, 0.5f, 0.5f))
        assertFalse(matchesUltraWide("2", "2", 0.5f, null))
        assertFalse(matchesUltraWide("2", "2", 0.5f, 1f))
    }

    @Test fun sensorNativeJpegMustBeLandscapeAndNotMirroredOrRotated() {
        assertTrue(sensorNativeJpeg(4032, 3024, 4032, 3024, 1))
        assertTrue(sensorNativeJpeg(4032, 3024, 4032, 3024, 0))
        assertFalse(sensorNativeJpeg(3024, 4032, 4032, 3024, 1))
        assertFalse(sensorNativeJpeg(4032, 3024, 4032, 3024, 3))
        assertFalse(sensorNativeJpeg(4032, 3024, 4032, 3024, 6))
        assertFalse(sensorNativeJpeg(1920, 1080, 1920, 1080, 1))
    }

    @Test fun whiteBalanceAveragesGreens() {
        assertEquals(listOf(1.5, 1.125, 1.75), rgbGains(1.5f, 1f, 1.25f, 1.75f))
    }
}
