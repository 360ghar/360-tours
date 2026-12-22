package com.tours360.pano_capture

import android.content.Context
import android.hardware.SensorManager
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics as Keys
import android.hardware.camera2.CaptureRequest as Request
import android.hardware.camera2.CaptureResult as Values
import android.hardware.camera2.TotalCaptureResult
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Surface
import androidx.annotation.RequiresApi
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.AspectRatio
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import java.util.concurrent.Executor

@RequiresApi(30)
@androidx.annotation.OptIn(ExperimentalCamera2Interop::class)
internal class CameraSession(
    private val context: Context,
    private val lens: WideLens,
    private val writer: FrameWriter,
    private val main: Executor,
    private val worker: Executor,
    sendPose: (PoseMsg) -> Unit,
    private val lost: () -> Unit
) : LifecycleOwner {
    private val registry = LifecycleRegistry(this)
    override val lifecycle: Lifecycle get() = registry
    private val handler = Handler(Looper.getMainLooper())
    private val motion = PoseSource(checkNotNull(context.getSystemService(SensorManager::class.java)), sendPose)
    private val results = ShutterResults<TotalCaptureResult>()
    private var owner: ProcessCameraProvider? = null
    private var preview: Preview? = null
    private var still: ImageCapture? = null
    private var controls: ExposureLock? = null
    private var startReply: ((Result<IntrinsicsMsg>) -> Unit)? = null
    private var frameReply: ((Result<FrameMsg>) -> Unit)? = null
    private var host: Preview.SurfaceProvider? = null
    private var zoomed = false
    @Volatile private var stopped = false
    private val timeout = Runnable { fail(FlutterError("unsupported", "Camera startup timed out")) }

    fun start(surface: Preview.SurfaceProvider?, callback: (Result<IntrinsicsMsg>) -> Unit) {
        startReply = callback
        host = surface
        handler.postDelayed(timeout, 12_000)
        try {
            registry.currentState = Lifecycle.State.CREATED
            val provider = ProcessCameraProvider.getInstance(context)
            provider.addListener({
                if (!stopped) try {
                    bind(provider.get())
                } catch (error: Exception) {
                    fail(error)
                }
            }, main)
        } catch (error: Exception) {
            fail(error)
        }
    }

    fun attach(surface: Preview.SurfaceProvider?) {
        host = surface
        if (!stopped) preview?.setSurfaceProvider(main, surface ?: temporarySurface(main))
    }

    private fun bind(provider: ProcessCameraProvider) {
        val profile = lens.profile
        val selector = CameraSelector.Builder()
            .requireLensFacing(CameraSelector.LENS_FACING_BACK)
            .addCameraFilter { cameras ->
                cameras.filter { Camera2CameraInfo.from(it).cameraId == profile.id }
            }.build()
        val aspect = AspectRatioStrategy(AspectRatio.RATIO_4_3, AspectRatioStrategy.FALLBACK_RULE_NONE)
        val previewBuilder = Preview.Builder()
            .setTargetRotation(Surface.ROTATION_0)
            .setResolutionSelector(ResolutionSelector.Builder().setAspectRatioStrategy(aspect).build())
        val resolution = ResolutionSelector.Builder()
            .setAspectRatioStrategy(aspect)
            .setResolutionStrategy(ResolutionStrategy.HIGHEST_AVAILABLE_STRATEGY)
            .setAllowedResolutionMode(ResolutionSelector.PREFER_HIGHER_RESOLUTION_OVER_CAPTURE_RATE)
            .setResolutionFilter { sizes, _ ->
                sizes.filter { kotlin.math.abs(it.width * 3 - it.height * 4) <= 4 }
            }.build()
        val stillBuilder = ImageCapture.Builder()
            .setResolutionSelector(resolution)
            .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
            .setTargetRotation(if (profile.orientation == 90) Surface.ROTATION_90 else Surface.ROTATION_270)
            .setFlashMode(ImageCapture.FLASH_MODE_OFF)
        val stream = Camera2Interop.Extender(previewBuilder)
        val capture = Camera2Interop.Extender(stillBuilder)
        for (options in listOf(stream, capture)) {
            options.setSessionCaptureCallback(metadata)
            options.setCaptureRequestOption(Request.CONTROL_VIDEO_STABILIZATION_MODE,
                Request.CONTROL_VIDEO_STABILIZATION_MODE_OFF)
            if (profile.logical[Keys.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION]?.contains(
                    Request.LENS_OPTICAL_STABILIZATION_MODE_OFF) == true) {
                options.setCaptureRequestOption(Request.LENS_OPTICAL_STABILIZATION_MODE,
                    Request.LENS_OPTICAL_STABILIZATION_MODE_OFF)
            }
            if (profile.logical[Keys.DISTORTION_CORRECTION_AVAILABLE_MODES]?.contains(
                    Request.DISTORTION_CORRECTION_MODE_HIGH_QUALITY) == true) {
                options.setCaptureRequestOption(Request.DISTORTION_CORRECTION_MODE,
                    Request.DISTORTION_CORRECTION_MODE_HIGH_QUALITY)
            }
        }
        val video = previewBuilder.build()
        val photo = stillBuilder.build()
        owner = provider
        preview = video
        still = photo
        attach(host)
        val camera = provider.bindToLifecycle(this, selector, video, photo)
        controls = ExposureLock(camera, profile.logical, main)
        registry.currentState = Lifecycle.State.RESUMED
        motion.start()
        camera.cameraInfo.cameraState.observe(this) { state ->
            if (state.error != null) fail(FlutterError("capture_failed", "Camera disconnected"))
        }
        val minimum = camera.cameraInfo.zoomState.value?.minZoomRatio
        if (minimum == null || minimum >= 1 || kotlin.math.abs(minimum - profile.zoom) > 0.005f) {
            throw FlutterError("unsupported", "Ultra-wide zoom is unavailable")
        }
        val zoom = camera.cameraControl.setZoomRatio(minimum)
        zoom.addListener({
            if (!stopped) try {
                zoom.get()
                zoomed = true
            } catch (error: Exception) {
                fail(error)
            }
        }, main)
    }

    private val metadata = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(
            session: CameraCaptureSession, request: Request, result: TotalCaptureResult
        ) {
            if (stopped) return
            val ns = result[Values.SENSOR_TIMESTAMP] ?: return
            if (request[Request.CONTROL_CAPTURE_INTENT] == Request.CONTROL_CAPTURE_INTENT_STILL_CAPTURE) {
                results.put(ns, result)
            }
            main.execute {
                if (!stopped && zoomed && lens.matches(result)) {
                    controls?.observe(result)
                    if (startReply != null) ready(result)
                }
            }
        }
    }

    private val monitorMotion = object : Runnable {
        override fun run() {
            if (stopped) return
            if (!motion.receiving(SystemClock.elapsedRealtimeNanos())) {
                fail(FlutterError("capture_failed", "Motion stream stopped"))
            } else {
                handler.postDelayed(this, 1000)
            }
        }
    }

    private fun ready(result: TotalCaptureResult) {
        val now = SystemClock.elapsedRealtimeNanos()
        val ns = result[Values.SENSOR_TIMESTAMP] ?: return
        if (!motion.receiving(now) || now - ns !in 0L..1_000_000_000L) return
        val size = still?.resolutionInfo?.resolution ?: return
        val k = try {
            lens.intrinsicsOf(result, size.width, size.height)
        } catch (error: Exception) {
            fail(error)
            return
        }
        val callback = startReply ?: return
        startReply = null
        handler.removeCallbacks(timeout)
        handler.postDelayed(monitorMotion, 1000)
        callback(Result.success(k))
    }

    fun lock(config: LockConfigMsg, callback: (Result<LockResultMsg>) -> Unit) {
        val exposure = controls
        if (stopped || startReply != null || exposure == null) {
            callback(Result.failure(FlutterError("session_not_running")))
        } else {
            exposure.request(config, callback)
        }
    }

    fun capture(index: Long, previewSize: Long, callback: (Result<FrameMsg>) -> Unit) {
        val photo = still
        if (stopped || startReply != null || photo == null) {
            callback(Result.failure(FlutterError("session_not_running")))
            return
        }
        if (frameReply != null || index < 0 || previewSize !in 0L..4096L) {
            callback(Result.failure(FlutterError("capture_failed", "Invalid or overlapping shutter")))
            return
        }
        frameReply = callback
        try {
            photo.takePicture(worker, object : ImageCapture.OnImageCapturedCallback() {
                override fun onCaptureSuccess(image: ImageProxy) {
                    val frame = try {
                        Result.success(write(image, index, previewSize))
                    } catch (_: Exception) {
                        Result.failure(FlutterError("capture_failed", "Unverified or unreadable frame"))
                    } finally {
                        image.close()
                    }
                    main.execute { completeFrame(frame) }
                }

                override fun onError(exception: ImageCaptureException) {
                    main.execute { completeFrame(Result.failure(FlutterError("capture_failed", "Shutter failed"))) }
                }
            })
        } catch (_: Exception) {
            completeFrame(Result.failure(FlutterError("capture_failed", "Cannot start the shutter")))
        }
    }

    private fun write(image: ImageProxy, index: Long, previewSize: Long): FrameMsg {
        val ns = image.imageInfo.timestamp
        val values = checkNotNull(results.await(ns, 750))
        check(values[Values.SENSOR_TIMESTAMP] == ns && lens.matches(values))
        val pose = motion.at(ns)
        val k = lens.intrinsicsOf(values, image.width, image.height)
        val gains = values[Values.COLOR_CORRECTION_GAINS]?.let {
            rgbGains(it.red, it.greenEven, it.greenOdd, it.blue)
        }
        check(!stopped)
        val file = writer.write(image, index, previewSize)
        return FrameMsg(
            index, file.path, k, pose, values.durationSeconds, values.iso,
            values[Values.CONTROL_AE_LOCK] == true, gains, values[Values.CONTROL_AWB_LOCK] == true,
            file.preview, file.previewWidth, file.previewHeight
        )
    }

    private fun completeFrame(result: Result<FrameMsg>) {
        val callback = frameReply ?: return
        frameReply = null
        callback(result)
    }

    private fun fail(error: Exception) {
        if (stopped) return
        val starting = startReply != null
        close(error as? FlutterError ?: FlutterError("capture_failed", "Cannot initialize camera"))
        if (!starting) lost()
    }

    fun close(reason: FlutterError = FlutterError("session_not_running")) {
        if (stopped) return
        stopped = true
        handler.removeCallbacks(timeout)
        handler.removeCallbacks(monitorMotion)
        motion.stop()
        controls?.cancel("Session stopped")
        preview?.setSurfaceProvider(null)
        // Do not unbind another Flutter plugin's camera.
        val bound = listOfNotNull(preview, still)
        if (bound.isNotEmpty()) owner?.unbind(*bound.toTypedArray())
        registry.currentState = Lifecycle.State.DESTROYED
        val pending = startReply
        startReply = null
        pending?.invoke(Result.failure(reason))
        completeFrame(Result.failure(reason))
    }
}
