package com.tours360.pano_capture

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ArCoreSampleTest {
    @Test fun rejectsExcessMotionAndInadequateOrInvalidTracking() {
        val minimum = ArCoreSample(30, 0.10, 3.0, 45.0)
        assertTrue(minimum.passed)
        assertFalse(minimum.copy(drift = 0.100001).passed)
        assertFalse(minimum.copy(drift = Double.NaN).passed)
        assertFalse(minimum.copy(angle = 44.9).passed)
        assertFalse(minimum.copy(seconds = 2.999).passed)
        assertFalse(minimum.copy(count = 29).passed)
    }
}
