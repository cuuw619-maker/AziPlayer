package com.example.bridge

import android.content.Context
import android.net.Uri
import android.view.Surface
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import io.flutter.view.TextureRegistry
import java.io.File

class VideoBannerTextureManager(
    private val appContext: Context,
    private val textureRegistry: TextureRegistry
) {
    private data class ActiveBanner(
        val entry: TextureRegistry.SurfaceTextureEntry,
        val surface: Surface,
        val player: ExoPlayer,
        val file: File
    )

    private val active = HashMap<Long, ActiveBanner>()

    fun createOrReplaceVideoBanner(
        cacheKey: String,
        videoBytes: ByteArray,
        muted: Boolean = true,
        looping: Boolean = true
    ): Long {
        if (videoBytes.isEmpty()) return -1L
        val safeKey = cacheKey.replace(Regex("[^a-zA-Z0-9_\\-]"), "_").take(64)
        val outDir = File(appContext.cacheDir, "video_banners").apply { mkdirs() }
        val file = File(outDir, "banner_${safeKey}_${System.currentTimeMillis()}.mp4")
        file.writeBytes(videoBytes)

        val entry = textureRegistry.createSurfaceTexture()
        val surfaceTexture = entry.surfaceTexture()
        surfaceTexture.setDefaultBufferSize(720, if (looping) 304 else 720)
        val surface = Surface(surfaceTexture)

        val player = ExoPlayer.Builder(appContext).build().apply {
            setVideoSurface(surface)
            volume = if (muted) 0f else 1f
            repeatMode = if (looping) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
            setMediaItem(MediaItem.fromUri(Uri.fromFile(file)))
            prepare()
            playWhenReady = true
        }

        val id = entry.id()
        active[id] = ActiveBanner(
            entry = entry,
            surface = surface,
            player = player,
            file = file
        )
        return id
    }

    fun releaseTexture(textureId: Long) {
        val item = active.remove(textureId) ?: return
        runCatching {
            item.player.stop()
            item.player.clearVideoSurface(item.surface)
            item.player.release()
        }
        runCatching { item.surface.release() }
        runCatching { item.entry.release() }
        runCatching { item.file.delete() }
    }

    fun releaseAll() {
        val ids = active.keys.toList()
        ids.forEach(::releaseTexture)
    }
}
