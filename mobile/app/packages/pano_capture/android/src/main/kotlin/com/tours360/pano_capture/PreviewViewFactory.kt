package com.tours360.pano_capture

import android.content.Context
import android.graphics.ImageFormat
import android.media.ImageReader
import android.os.Handler
import android.os.Looper
import android.view.View
import androidx.camera.core.Preview
import androidx.camera.view.PreviewView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.Executor

/** Only the newest host may detach its preview. */
internal class PreviewViewFactory(
    private val changed: (Preview.SurfaceProvider?) -> Unit
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    private var current: PreviewView? = null
    val provider get() = current?.surfaceProvider

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = PreviewView(context).apply {
            // TextureView lets Flutter compose the target overlay above the preview.
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }
        current = view
        changed(view.surfaceProvider)
        return object : PlatformView {
            override fun getView(): View = view
            override fun dispose() {
                if (current === view) {
                    current = null
                    changed(null)
                }
            }
        }
    }
}

/** Start needs a repeating result before Flutter can draw the live preview.
 * Supply and drain a temporary surface until the host appears. The capture
 * lab and a re-shoot may also have no preview widget attached.
 */
internal fun temporarySurface(main: Executor) = Preview.SurfaceProvider { request ->
    val size = request.resolution
    val reader = ImageReader.newInstance(size.width, size.height, ImageFormat.PRIVATE, 2)
    reader.setOnImageAvailableListener({ it.acquireLatestImage()?.close() }, Handler(Looper.getMainLooper()))
    request.provideSurface(reader.surface, main) { reader.close() }
}
