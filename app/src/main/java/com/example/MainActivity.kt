package com.example

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import com.example.bridge.AziFlutterBridge
import com.example.util.CrashShield
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    private var bridge: AziFlutterBridge? = null
    private var pendingMediaTarget: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        CrashShield.install(this)
        super.onCreate(savedInstanceState)
        configureHighRefreshRate()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge?.release()
        bridge = AziFlutterBridge(
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
            textureRegistry = flutterEngine.renderer,
            onLaunchMediaPicker = ::launchSystemMediaPicker,
            onLaunchScreenCapture = ::launchScreenCaptureIntent
        )
        intent?.data?.let { uri ->
            bridge?.onSpotifyRedirectUri(uri)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.data?.let { uri ->
            bridge?.onSpotifyRedirectUri(uri)
        }
    }

    private fun launchScreenCaptureIntent(captureIntent: Intent) {
        runCatching {
            @Suppress("DEPRECATION")
            startActivityForResult(captureIntent, REQ_SCREEN_CAPTURE)
        }.onFailure {
            bridge?.onScreenCaptureResult(RESULT_CANCELED, null)
        }
    }

    private fun launchSystemMediaPicker(target: String, allowVideo: Boolean) {
        pendingMediaTarget = target
        val intent = when {
            target == "custom_emoji" -> {
                // Allow static photos, animated GIFs, and short clips via Photo Picker / Document Picker
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("image/gif", "image/webp", "image/png", "image/jpeg", "video/mp4", "video/*")
                    )
                }
            }
            target == "chat_video" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                        type = "video/*"
                    }
                } else {
                    Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "video/*"
                    }
                }
            }
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU -> {
                Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                    if (!allowVideo) {
                        type = "image/*"
                    }
                }
            }
            else -> {
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = if (allowVideo) "*/*" else "image/*"
                    if (allowVideo) {
                        putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "video/*"))
                    }
                }
            }
        }
        runCatching {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_PICK_PROFILE_MEDIA)
        }.onFailure {
            pendingMediaTarget = null
            bridge?.onProfileMediaPicked(target, null)
        }
    }

    @Deprecated("Required by FlutterActivity for zero-dependency system media picker results")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_PROFILE_MEDIA) {
            val target = pendingMediaTarget
            pendingMediaTarget = null
            val uri: Uri? = if (resultCode == RESULT_OK) data?.data else null
            if (target != null) {
                bridge?.onProfileMediaPicked(target, uri)
            }
        } else if (requestCode == REQ_SCREEN_CAPTURE) {
            bridge?.onScreenCaptureResult(resultCode, data)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            AziFlutterBridge.REQ_AUDIO_PERMISSION -> {
                val audioPerm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    Manifest.permission.READ_MEDIA_AUDIO
                } else {
                    Manifest.permission.READ_EXTERNAL_STORAGE
                }
                val idx = permissions.indexOf(audioPerm)
                val granted = idx >= 0 && grantResults.getOrNull(idx) == PackageManager.PERMISSION_GRANTED
                bridge?.onAudioPermissionResult(granted)
            }
            AziFlutterBridge.REQ_RECORD_AUDIO_PERMISSION -> {
                val idx = permissions.indexOf(Manifest.permission.RECORD_AUDIO)
                val granted = idx >= 0 && grantResults.getOrNull(idx) == PackageManager.PERMISSION_GRANTED
                bridge?.onRecordAudioPermissionResult(granted)
            }
        }
    }

    override fun onDestroy() {
        bridge?.release()
        bridge = null
        super.onDestroy()
    }

    private fun configureHighRefreshRate() {
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay
        } ?: return

        val currentMode = display.mode
        val bestMode = display.supportedModes
            .filter {
                it.physicalWidth == currentMode.physicalWidth &&
                    it.physicalHeight == currentMode.physicalHeight
            }
            .maxByOrNull { it.refreshRate }

        val params = window.attributes
        if (bestMode != null) {
            params.preferredDisplayModeId = bestMode.modeId
            params.preferredRefreshRate = bestMode.refreshRate
        }
        window.attributes = params
    }

    companion object {
        private const val REQ_PICK_PROFILE_MEDIA = 4092
        private const val REQ_SCREEN_CAPTURE = 4094
    }
}
