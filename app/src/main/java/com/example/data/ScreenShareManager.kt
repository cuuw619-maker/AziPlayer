package com.example.data

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.util.DisplayMetrics
import com.example.model.VoiceCallRecord
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.launch
import java.io.ByteArrayOutputStream
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Manages real Android MediaProjection capture and E2EE transmission of scaled
 * JPEG screen frames during active friend calls via `/calls/{callId}/videoFrames`.
 */
class ScreenShareManager(
    context: Context,
    private val chatRepository: ChatRepository,
    private val onStateChanged: (isSharing: Boolean, remoteFrameBytes: ByteArray?, remoteActive: Boolean) -> Unit
) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private var projectionManager: MediaProjectionManager? =
        appContext.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as? MediaProjectionManager
    private var mediaProjection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var captureThread: HandlerThread? = null
    private var captureHandler: Handler? = null

    private var activeMyUid: String? = null
    private var activePeerUid: String? = null
    private var activeCall: VoiceCallRecord? = null
    private var remoteObserveJob: Job? = null

    private val isSharing = AtomicBoolean(false)
    private val lastFrameSentAt = AtomicLong(0L)
    private val frameSeq = AtomicLong(0L)
    private val remoteActive = AtomicBoolean(false)

    @Volatile
    private var lastRemoteFrame: ByteArray? = null

    fun createCaptureIntent(): Intent? = projectionManager?.createScreenCaptureIntent()

    fun startSharing(
        resultCode: Int,
        resultData: Intent,
        myUid: String,
        peerUid: String,
        call: VoiceCallRecord
    ): Boolean {
        if (resultCode != Activity.RESULT_OK) return false
        val mgr = projectionManager ?: return false
        stopSharing()

        // Start foreground service before calling getMediaProjection on Android 14+.
        val svcIntent = Intent(appContext, ScreenShareService::class.java).apply {
            action = ScreenShareService.ACTION_START
        }
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                appContext.startForegroundService(svcIntent)
            } else {
                appContext.startService(svcIntent)
            }
        }

        val projection = runCatching { mgr.getMediaProjection(resultCode, resultData) }.getOrNull()
            ?: return false

        activeMyUid = myUid
        activePeerUid = peerUid
        activeCall = call
        mediaProjection = projection
        isSharing.set(true)
        frameSeq.set(0L)
        lastFrameSentAt.set(0L)

        val cb = object : MediaProjection.Callback() {
            override fun onStop() {
                if (isSharing.get()) {
                    stopSharing()
                }
            }
        }
        projectionCallback = cb
        projection.registerCallback(cb, null)

        val metrics: DisplayMetrics = appContext.resources.displayMetrics
        val captureW = 540
        val aspect = (metrics.heightPixels.toFloat() / metrics.widthPixels.coerceAtLeast(1).toFloat())
            .coerceIn(1.2f, 2.3f)
        val captureH = (captureW * aspect).toInt().coerceIn(540, 1200)
        val density = metrics.densityDpi.coerceAtLeast(160)

        val thread = HandlerThread("azi_screen_capture").apply { start() }
        captureThread = thread
        val handler = Handler(thread.looper)
        captureHandler = handler

        val reader = ImageReader.newInstance(captureW, captureH, PixelFormat.RGBA_8888, 2)
        imageReader = reader
        reader.setOnImageAvailableListener({ ir ->
            processAvailableImage(ir, captureW, captureH)
        }, handler)

        virtualDisplay = runCatching {
            projection.createVirtualDisplay(
                "AziScreenShare",
                captureW,
                captureH,
                density,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                reader.surface,
                null,
                handler
            )
        }.getOrNull()

        if (virtualDisplay == null) {
            stopSharing()
            return false
        }

        notifyUi()
        return true
    }

    private fun processAvailableImage(reader: ImageReader, width: Int, height: Int) {
        val image = runCatching { reader.acquireLatestImage() }.getOrNull() ?: return
        try {
            if (!isSharing.get()) return
            val now = System.currentTimeMillis()
            if (now - lastFrameSentAt.get() < FRAME_INTERVAL_MS) return
            lastFrameSentAt.set(now)

            val plane = image.planes.firstOrNull() ?: return
            val buffer = plane.buffer
            val pixelStride = plane.pixelStride
            val rowStride = plane.rowStride
            if (pixelStride <= 0 || rowStride <= 0) return
            buffer.rewind()
            val rowPadding = rowStride - pixelStride * width
            val bmpW = width + (rowPadding / pixelStride).coerceAtLeast(0)
            val rawBitmap = Bitmap.createBitmap(bmpW, height, Bitmap.Config.ARGB_8888)
            rawBitmap.copyPixelsFromBuffer(buffer)
            val cropped = if (bmpW != width) {
                Bitmap.createBitmap(rawBitmap, 0, 0, width, height).also { rawBitmap.recycle() }
            } else {
                rawBitmap
            }

            val out = ByteArrayOutputStream()
            cropped.compress(Bitmap.CompressFormat.JPEG, 46, out)
            cropped.recycle()
            val jpegBytes = out.toByteArray()
            if (jpegBytes.isEmpty() || jpegBytes.size > MAX_JPEG_BYTES) return

            val myUid = activeMyUid ?: return
            val peerUid = activePeerUid ?: return
            val call = activeCall ?: return
            val seq = frameSeq.incrementAndGet()

            scope.launch {
                chatRepository.sendEncryptedVideoFrame(
                    myUid = myUid,
                    peerUid = peerUid,
                    call = call,
                    seq = seq,
                    jpegBytes = jpegBytes
                )
            }
        } catch (_: Throwable) {
            // Skip malformed frame safely.
        } finally {
            runCatching { image.close() }
        }
    }

    fun observeRemoteFrames(myUid: String, peerUid: String, call: VoiceCallRecord) {
        remoteObserveJob?.cancel()
        remoteObserveJob = scope.launch {
            chatRepository.observeIncomingVideoFrames(myUid, peerUid, call)
                .catch { /* Ignore transient snapshot errors */ }
                .collect { bytes ->
                    if (bytes != null && bytes.isNotEmpty()) {
                        lastRemoteFrame = bytes
                        remoteActive.set(true)
                        notifyUi()
                    } else if (remoteActive.getAndSet(false)) {
                        lastRemoteFrame = null
                        notifyUi()
                    }
                }
        }
    }

    fun stopRemoteObserver() {
        remoteObserveJob?.cancel()
        remoteObserveJob = null
        lastRemoteFrame = null
        remoteActive.set(false)
        notifyUi()
    }

    fun stopSharing() {
        val wasSharing = isSharing.getAndSet(false)
        runCatching { imageReader?.setOnImageAvailableListener(null, null) }
        runCatching { virtualDisplay?.release() }
        runCatching { imageReader?.close() }
        val cb = projectionCallback
        projectionCallback = null
        if (cb != null) {
            runCatching { mediaProjection?.unregisterCallback(cb) }
        }
        runCatching { mediaProjection?.stop() }
        runCatching { captureThread?.quitSafely() }
        virtualDisplay = null
        imageReader = null
        mediaProjection = null
        captureThread = null
        captureHandler = null
        activeMyUid = null
        activePeerUid = null
        activeCall = null

        if (wasSharing) {
            runCatching {
                val stopIntent = Intent(appContext, ScreenShareService::class.java).apply {
                    action = ScreenShareService.ACTION_STOP
                }
                appContext.startService(stopIntent)
            }
        }
        notifyUi()
    }

    fun isSharingActive(): Boolean = isSharing.get()

    fun release() {
        stopSharing()
        stopRemoteObserver()
        scope.cancel()
    }

    private fun notifyUi() {
        onStateChanged(isSharing.get(), lastRemoteFrame, remoteActive.get())
    }

    companion object {
        private const val FRAME_INTERVAL_MS = 380L // ~2.6 FPS smooth Firestore-friendly preview
        private const val MAX_JPEG_BYTES = 115_000
    }
}
