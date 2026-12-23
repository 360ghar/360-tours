package com.tours360.pano_capture

import android.content.Context
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.SystemClock
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Pose
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.max
import kotlin.math.sqrt

/** One short opt-in startup measurement. No frame or camera position leaves
 * the worker. Run on the same serial executor as CameraX setup. */
internal class ArCoreProbe {
    @Volatile var cancelled = false

    fun run(context: Context): Map<String, Any> {
        check(!cancelled)
        check(ArCoreApk.getInstance().checkAvailability(context) ==
            ArCoreApk.Availability.SUPPORTED_INSTALLED)
        val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(display != EGL14.EGL_NO_DISPLAY)
        val versions = IntArray(2)
        check(EGL14.eglInitialize(display, versions, 0, versions, 1))
        var gl = EGL14.EGL_NO_CONTEXT
        var surface = EGL14.EGL_NO_SURFACE
        try {
            val configs = arrayOfNulls<EGLConfig>(1)
            val attrs = intArrayOf(EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT, EGL14.EGL_NONE)
            check(EGL14.eglChooseConfig(display, attrs, 0, configs, 0, 1, IntArray(1), 0))
            val config = checkNotNull(configs[0])
            gl = EGL14.eglCreateContext(display, config, EGL14.EGL_NO_CONTEXT,
                intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0)
            surface = EGL14.eglCreatePbufferSurface(display, config,
                intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0)
            check(gl != EGL14.EGL_NO_CONTEXT && surface != EGL14.EGL_NO_SURFACE)
            check(EGL14.eglMakeCurrent(display, surface, surface, gl))
            val texture = IntArray(1)
            GLES20.glGenTextures(1, texture, 0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, texture[0])
            val session = Session(context)
            try {
                session.setCameraTextureName(texture[0])
                session.resume()
                try {
                    return measure(session)
                } finally {
                    session.pause()
                }
            } finally {
                session.close()
                GLES20.glDeleteTextures(1, texture, 0)
            }
        } finally {
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            if (surface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, surface)
            if (gl != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, gl)
            EGL14.eglTerminate(display)
        }
    }

    private fun measure(session: Session): Map<String, Any> {
        val deadline = SystemClock.elapsedRealtime() + 12000
        var origin: Pose? = null
        var start = 0L
        var previous = 0L
        var drift = 0.0
        var angle = 0.0
        var count = 0
        while (!cancelled && SystemClock.elapsedRealtime() < deadline) {
            val frame = session.update()
            if (frame.timestamp <= previous) continue
            previous = frame.timestamp
            val camera = frame.camera
            if (camera.trackingState != TrackingState.TRACKING) {
                check(origin == null) { "Tracking lost" }
                continue
            }
            val current = camera.pose
            if (origin == null) {
                origin = current
                start = previous
            }
            val delta = origin.inverse().compose(current)
            val distance = sqrt(delta.translation.sumOf { it.toDouble() * it })
            drift = max(drift, distance)
            angle = max(angle, Math.toDegrees(2 * acos(abs(delta.qw().toDouble()).coerceAtMost(1.0))))
            count++
            val seconds = (previous - start) / 1e9
            if (drift > 0.10 || (seconds >= 3 && angle >= 45 && count >= 30)) {
                return mapOf("samples" to count, "drift" to drift, "seconds" to seconds, "angle" to angle)
            }
        }
        error("Position check incomplete")
    }
}
