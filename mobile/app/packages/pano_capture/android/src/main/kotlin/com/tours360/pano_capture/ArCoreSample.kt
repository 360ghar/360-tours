package com.tours360.pano_capture

/** Test and recording share this in-session eligibility decision. */
internal data class ArCoreSample(val count: Int, val drift: Double, val seconds: Double, val angle: Double) {
    val passed: Boolean get() = count in 30..2000 && drift in 0.0..0.10 &&
        seconds in 3.0..12.0 && angle in 45.0..180.0

    fun summary(): Map<String, Any> = mapOf(
        "samples" to count, "drift" to drift, "seconds" to seconds, "angle" to angle
    )
}
