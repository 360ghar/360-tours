package com.tours360.pano_capture

import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import com.google.ar.core.Pose
import java.io.File

/** Only the camera image is encoded. Never send an ARCore dataset, audio,
 * inertial streams or device identifiers to the upload queue. */
internal class ArWalkWriter(private val target: File) {
    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var track = -1
    private val info = MediaCodec.BufferInfo()
    private val poses = ArrayList<Map<String, Double>>()
    private var moved = false
    val canFinish: Boolean get() = moved && poses.size >= 3 && lastUs >= 2_000_000
    private var startNs = -1L
    private var lastUs = -100000L

    private fun begin(width: Int, height: Int) {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height)
        format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
        format.setInteger(MediaFormat.KEY_BIT_RATE, 4_000_000)
        format.setInteger(MediaFormat.KEY_FRAME_RATE, 15)
        format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        muxer = MediaMuxer(target.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        codec = encoder
        encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        encoder.start()
    }

    fun append(image: Image, pose: Pose, timestamp: Long) {
        if (codec == null) begin(image.width, image.height)
        val timeUs = if (startNs < 0) 0L else (timestamp - startNs) / 1000
        if (timeUs - lastUs < 66_666) return
        val encoder = checkNotNull(codec)
        drain(encoder, false)
        val index = encoder.dequeueInputBuffer(10_000)
        if (index < 0) return
        val output = checkNotNull(encoder.getInputImage(index))
        for (i in 0..2) {
            val src = image.planes[i]
            val dst = output.planes[i]
            val from = src.buffer
            val to = dst.buffer
            val width = image.width / if (i == 0) 1 else 2
            val height = image.height / if (i == 0) 1 else 2
            for (y in 0 until height) {
                val a = from.position() + y * src.rowStride
                val b = to.position() + y * dst.rowStride
                for (x in 0 until width) {
                    to.put(b + x * dst.pixelStride, from.get(a + x * src.pixelStride))
                }
            }
        }
        encoder.queueInputBuffer(index, 0, image.width * image.height * 3 / 2, timeUs, 0)
        if (startNs < 0) startNs = timestamp
        poses.add(mapOf("time_s" to timeUs / 1e6, "x" to pose.tx().toDouble(),
            "y" to pose.ty().toDouble(), "z" to pose.tz().toDouble(),
            "qx" to pose.qx().toDouble(), "qy" to pose.qy().toDouble(),
            "qz" to pose.qz().toDouble(), "qw" to pose.qw().toDouble()))
        val first = poses.first()
        moved = moved || listOf("x", "y", "z").sumOf { axis ->
            val d = poses.last().getValue(axis) - first.getValue(axis)
            d * d
        } >= 0.01
        lastUs = timeUs
    }

    private fun drain(encoder: MediaCodec, end: Boolean) {
        val file = checkNotNull(muxer)
        var attempts = 0
        while (true) {
            val index = encoder.dequeueOutputBuffer(info, if (end) 10_000L else 0L)
            when {
                index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    track = file.addTrack(encoder.outputFormat)
                    file.start()
                }
                index >= 0 -> {
                    if (info.size > 0 && (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                        file.writeSampleData(track, checkNotNull(encoder.getOutputBuffer(index)), info)
                    }
                    encoder.releaseOutputBuffer(index, false)
                    if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) return
                }
                !end -> return
                else -> check(++attempts < 200)
            }
        }
    }

    fun finish(): Map<String, Any> {
        check(canFinish)
        val encoder = checkNotNull(codec)
        drain(encoder, false)
        val index = encoder.dequeueInputBuffer(500_000)
        check(index >= 0)
        encoder.queueInputBuffer(index, 0, 0, lastUs + 1, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
        drain(encoder, true)
        checkNotNull(muxer).stop()
        return mapOf("path" to target.absolutePath, "poses" to poses, "duration_s" to lastUs / 1e6)
    }

    fun close(keep: Boolean) {
        runCatching { codec?.release() }
        runCatching { muxer?.release() }
        if (!keep) target.delete()
    }
}
