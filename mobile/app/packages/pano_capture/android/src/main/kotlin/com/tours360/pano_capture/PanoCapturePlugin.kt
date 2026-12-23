package com.tours360.pano_capture

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executor
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** One camera per engine. Host replies and event delivery use the main looper. */
class PanoCapturePlugin : FlutterPlugin, ActivityAware, PanoCaptureHostApi {
    private lateinit var context: Context
    private lateinit var main: Executor
    private lateinit var worker: ExecutorService
    private val stream = MotionEvents()
    private val views = PreviewViewFactory { surface ->
        if (Build.VERSION.SDK_INT >= 30) camera?.attach(surface)
    }
    private var camera: CameraSession? = null
    private var anchor: MapAnchorReader? = null
    private var attached = false
    private var generation = 0
    private var probe: ArCoreProbe? = null
    private lateinit var probeChannel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        main = ContextCompat.getMainExecutor(context)
        worker = Executors.newSingleThreadExecutor()
        probeChannel = MethodChannel(binding.binaryMessenger, "tours360/arcore")
        probeChannel.setMethodCallHandler { call, reply ->
            val device = "${Build.MANUFACTURER}:${Build.MODEL}".lowercase()
            when (call.method) {
                "device" -> reply.success(device)
                "cancel" -> {
                    probe?.cancelled = true
                    reply.success(null)
                }
                "finish" -> {
                    probe?.finish = true
                    reply.success(null)
                }
                "record", "measure" -> {
                    if (!attached || probe != null || camera != null || anchor != null ||
                        call.arguments != device ||
                        ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) !=
                        PackageManager.PERMISSION_GRANTED) {
                        reply.error("unavailable", "Camera unavailable", null)
                    } else {
                        val run = ArCoreProbe()
                        probe = run
                        worker.execute {
                            val sample = runCatching {
                                run.run(context, call.method == "record") { preview, ready ->
                                    main.execute {
                                        if (attached && probe === run && !run.cancelled) {
                                            probeChannel.invokeMethod("recording", mapOf(
                                                "bytes" to preview, "ready" to ready))
                                        }
                                    }
                                }
                            }.getOrNull()
                            main.execute {
                                if (probe === run) probe = null
                                if (!attached || run.cancelled) {
                                    (sample?.get("path") as? String)?.let { java.io.File(it).delete() }
                                    reply.success(null)
                                } else {
                                    reply.success(sample)
                                }
                            }
                        }
                    }
                }
                else -> reply.notImplemented()
            }
        }
        PanoCaptureHostApi.setUp(binding.binaryMessenger, this)
        PoseUpdatesStreamHandler.register(binding.binaryMessenger, stream)
        binding.platformViewRegistry.registerViewFactory("pano_capture/preview", views)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        attached = false
        endSession()
        probeChannel.setMethodCallHandler(null)
        PanoCaptureHostApi.setUp(binding.binaryMessenger, null)
        EventChannel(binding.binaryMessenger,
            "dev.flutter.pigeon.pano_capture.PanoCaptureEventApi.poseUpdates").setStreamHandler(null)
        stream.sink = null
        worker.shutdown()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        attached = true
    }

    override fun onDetachedFromActivity() {
        attached = false
        if (camera != null) stream.fail()
        endSession()
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    private fun endSession() {
        probe?.cancelled = true
        anchor?.cancel()
        anchor = null
        generation++
        val old = camera
        camera = null
        if (Build.VERSION.SDK_INT >= 30) old?.close()
    }

    override fun readMapAnchor(request: MapAnchorRequestMsg, callback: (Result<MapAnchorMsg>) -> Unit) {
        anchor?.cancel()
        if (!attached || camera != null) {
            callback(Result.success(MapAnchorMsg()))
            return
        }
        val reader = MapAnchorReader(context)
        anchor = reader
        reader.read(request) {
            if (reader === anchor) anchor = null
            callback(it)
        }
    }

    override fun checkCapability(callback: (Result<CapabilityMsg>) -> Unit) {
        worker.execute {
            val result = runCatching { capability(context) }
                .recoverCatching { throw FlutterError("unsupported", "Cannot read camera capabilities") }
            main.execute { callback(result) }
        }
    }

    override fun startSession(config: SessionConfigMsg, callback: (Result<IntrinsicsMsg>) -> Unit) {
        if (Build.VERSION.SDK_INT < 30 || config.poseSource != PoseSourceMsg.GAME_ROTATION_VECTOR ||
            config.lens != LensMsg.ULTRA_WIDE) {
            callback(Result.failure(FlutterError("unsupported", "Mode unavailable")))
            return
        }
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) !=
            PackageManager.PERMISSION_GRANTED) {
            callback(Result.failure(FlutterError("permission_denied", "Camera permission required")))
            return
        }
        endSession()
        val current = generation
        worker.execute {
            val setup = runCatching {
                val profile = findCamera(context) ?: throw FlutterError("unsupported", "No ultra-wide lens")
                val dir = File(config.outputDir)
                val docs = context.getDir("flutter", Context.MODE_PRIVATE).canonicalFile
                require(dir.isAbsolute && dir == dir.canonicalFile && dir.isDirectory)
                require(dir.parentFile?.parentFile == docs &&
                    dir.parentFile?.name in setOf("captures", "capture_lab"))
                profile.wideLens(context) to FrameWriter(dir)
            }
            main.execute start@{
                if (!attached || current != generation) {
                    callback(Result.failure(FlutterError("session_not_running")))
                    return@start
                }
                val (lens, writer) = setup.getOrElse {
                    callback(Result.failure(it as? FlutterError ?: FlutterError("capture_failed", "Invalid camera setup")))
                    return@start
                }
                val session = CameraSession(context, lens, writer, main, worker,
                    sendPose = { if (current == generation) stream.sink?.success(it) },
                    lost = {
                        if (current == generation) {
                            camera = null
                            stream.fail()
                        }
                    })
                camera = session
                session.start(views.provider) { result ->
                    if (result.isFailure && camera === session) camera = null
                    callback(result)
                }
            }
        }
    }

    override fun lockExposureAndWhiteBalance(config: LockConfigMsg, callback: (Result<LockResultMsg>) -> Unit) {
        val session = camera
        if (Build.VERSION.SDK_INT >= 30 && session != null) session.lock(config, callback)
        else callback(Result.failure(FlutterError("session_not_running")))
    }

    override fun captureFrame(index: Long, previewLongSide: Long, callback: (Result<FrameMsg>) -> Unit) {
        val session = camera
        if (Build.VERSION.SDK_INT >= 30 && session != null) session.capture(index, previewLongSide, callback)
        else callback(Result.failure(FlutterError("session_not_running")))
    }

    override fun stopSession(callback: (Result<Unit>) -> Unit) {
        endSession()
        callback(Result.success(Unit))
    }

    private class MotionEvents : PoseUpdatesStreamHandler() {
        var sink: PigeonEventSink<PoseMsg>? = null
        override fun onListen(p0: Any?, sink: PigeonEventSink<PoseMsg>) {
            this.sink = sink
        }
        override fun onCancel(p0: Any?) {
            sink = null
        }
        fun fail() {
            sink?.error("capture_failed", "Camera disconnected", null)
        }
    }
}
