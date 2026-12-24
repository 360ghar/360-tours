package com.tours360.pano_capture

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import androidx.camera.core.ImageProxy
import androidx.exifinterface.media.ExifInterface
import java.io.File
import java.util.Locale
import kotlin.math.roundToInt

internal data class WrittenFrame(
    val path: String,
    val preview: String? = null,
    val previewWidth: Long? = null,
    val previewHeight: Long? = null
)

/** Worker only. Preserve the native JPEG grid and subsample before scaling. */
internal class FrameWriter(private val root: File) {
    private fun output(folder: String, index: Long): File {
        val dir = File(root, folder)
        require(dir.canonicalFile.parentFile == root.canonicalFile &&
            (dir.isDirectory || dir.mkdirs()))
        val out = File(dir, String.format(Locale.ROOT, "%04d.jpg", index))
        require(out.canonicalFile == out.absoluteFile)
        return out
    }

    fun write(image: ImageProxy, index: Long, previewLongSide: Long): WrittenFrame {
        require(image.format == ImageFormat.JPEG && image.imageInfo.rotationDegrees == 0)
        val buffer = image.planes.single().buffer
        val bytes = ByteArray(buffer.remaining()).also { buffer.get(it) }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val orientation = ExifInterface(bytes.inputStream()).getAttributeInt(
            ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_UNDEFINED)
        require(sensorNativeJpeg(bounds.outWidth, bounds.outHeight, image.width, image.height, orientation))
        val file = output("frames", index)
        val preview = if (previewLongSide > 0) output("preview", index) else null
        return writeFrameFiles(file, preview) {
            file.writeBytes(bytes)
            ExifInterface(file).apply {
                setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL.toString())
                // Location comes only from the separately authorized map anchor.
                latLong?.let {
                    setAttribute(ExifInterface.TAG_GPS_LATITUDE, null)
                    setAttribute(ExifInterface.TAG_GPS_LONGITUDE, null)
                    setAttribute(ExifInterface.TAG_GPS_ALTITUDE, null)
                }
                saveAttributes()
            }
            if (preview == null) return@writeFrameFiles WrittenFrame(file.path)
            val w = minOf(image.width.toLong(), previewLongSide).toInt()
            val h = (image.height * w.toDouble() / image.width).roundToInt().coerceAtLeast(1)
            val options = BitmapFactory.Options().apply {
                inSampleSize = Integer.highestOneBit(image.width / w)
            }
            val source = checkNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options))
            try {
                val resized = Bitmap.createScaledBitmap(source, w, h, true)
                try {
                    preview.outputStream().use { check(resized.compress(Bitmap.CompressFormat.JPEG, 85, it)) }
                } finally {
                    if (source !== resized) resized.recycle()
                }
            } finally {
                source.recycle()
            }
            WrittenFrame(file.path, preview.path, w.toLong(), h.toLong())
        }
    }
}
