package com.example.player

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.example.model.AudioTrack
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class PlaybackSnapshot(
    val currentTrackKey: String? = null,
    val isPlaying: Boolean = false,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val shuffleEnabled: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    val hasActiveQueue: Boolean = false
)

class PlaybackController(context: Context) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null
    private var positionJob: Job? = null
    private var queueJob: Job? = null
    private var pendingAction: ((MediaController) -> Unit)? = null

    private val _snapshot = MutableStateFlow(PlaybackSnapshot())
    val snapshot: StateFlow<PlaybackSnapshot> = _snapshot.asStateFlow()

    private val playerListener = object : Player.Listener {
        override fun onEvents(player: Player, events: Player.Events) {
            syncFromPlayer(player)
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            syncFromPlayer(controller ?: return)
            if (isPlaying) startPositionTicker() else stopPositionTicker()
        }
    }

    init {
        connect()
    }

    private fun connect() {
        val token = SessionToken(appContext, ComponentName(appContext, AziPlaybackService::class.java))
        val future = MediaController.Builder(appContext, token).buildAsync()
        controllerFuture = future
        future.addListener({
            runCatching { future.get() }.onSuccess { mediaController ->
                controller = mediaController
                mediaController.addListener(playerListener)
                syncFromPlayer(mediaController)
                if (mediaController.isPlaying) startPositionTicker()
                pendingAction?.invoke(mediaController)
                pendingAction = null
            }
        }, ContextCompat.getMainExecutor(appContext))
    }

    private fun withController(action: (MediaController) -> Unit) {
        val active = controller
        if (active != null) {
            action(active)
        } else {
            pendingAction = action
        }
    }

    fun playQueue(
        tracks: List<AudioTrack>,
        startIndex: Int,
        startPositionMs: Long = 0L,
        autoPlay: Boolean = true
    ) {
        if (tracks.isEmpty() || startIndex !in tracks.indices) return
        queueJob?.cancel()
        queueJob = scope.launch {
            val mediaItems = if (tracks.size > 60) {
                withContext(Dispatchers.Default) { buildMediaItems(tracks) }
            } else {
                buildMediaItems(tracks)
            }
            withController { player ->
                player.setMediaItems(mediaItems, startIndex, startPositionMs.coerceAtLeast(0L))
                player.prepare()
                player.playWhenReady = autoPlay
                syncFromPlayer(player)
            }
        }
    }

    private fun buildMediaItems(tracks: List<AudioTrack>): List<MediaItem> {
        return tracks.map { track ->
            val metadataBuilder = MediaMetadata.Builder()
                .setTitle(track.title)
                .setArtist(track.artist)
                .setAlbumTitle(track.album)
            track.albumArtUri?.let { art ->
                metadataBuilder.setArtworkUri(Uri.parse(art))
            }
            MediaItem.Builder()
                .setMediaId(track.trackKey)
                .setUri(Uri.parse(track.contentUri))
                .setMediaMetadata(metadataBuilder.build())
                .build()
        }
    }

    fun togglePlayPause() {
        withController { player ->
            if (player.isPlaying) {
                player.pause()
            } else {
                if (player.playbackState == Player.STATE_IDLE && player.mediaItemCount > 0) {
                    player.prepare()
                }
                player.play()
            }
        }
    }

    fun seekTo(positionMs: Long) {
        withController { player ->
            val safe = positionMs.coerceIn(0L, player.duration.coerceAtLeast(0L))
            player.seekTo(safe)
            _snapshot.update { it.copy(positionMs = safe) }
        }
    }

    fun skipNext() {
        withController { player ->
            if (player.hasNextMediaItem()) {
                player.seekToNextMediaItem()
            } else if (player.mediaItemCount > 0) {
                player.seekTo(0, 0L)
            }
            if (!player.isPlaying) player.play()
        }
    }

    fun skipPrevious(forcePreviousTrack: Boolean = false) {
        withController { player ->
            if (!forcePreviousTrack && player.currentPosition > 3500L) {
                player.seekTo(0L)
            } else if (player.hasPreviousMediaItem()) {
                player.seekToPreviousMediaItem()
                if (!player.isPlaying) player.play()
            } else if (forcePreviousTrack && player.mediaItemCount > 1) {
                player.seekTo(player.mediaItemCount - 1, 0L)
                if (!player.isPlaying) player.play()
            } else {
                player.seekTo(0L)
            }
        }
    }

    fun toggleShuffle() {
        withController { player ->
            player.shuffleModeEnabled = !player.shuffleModeEnabled
        }
    }

    fun cycleRepeatMode() {
        withController { player ->
            player.repeatMode = when (player.repeatMode) {
                Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
                Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
                else -> Player.REPEAT_MODE_OFF
            }
        }
    }

    private fun syncFromPlayer(player: Player) {
        val currentId = player.currentMediaItem?.mediaId
        val duration = player.duration.takeIf { it > 0L } ?: 0L
        val pos = player.currentPosition.coerceAtLeast(0L)
        _snapshot.update { prev ->
            if (prev.currentTrackKey == currentId &&
                prev.isPlaying == player.isPlaying &&
                prev.positionMs == pos &&
                prev.durationMs == duration &&
                prev.shuffleEnabled == player.shuffleModeEnabled &&
                prev.repeatMode == player.repeatMode &&
                prev.hasActiveQueue == (player.mediaItemCount > 0)
            ) {
                prev
            } else {
                prev.copy(
                    currentTrackKey = currentId,
                    isPlaying = player.isPlaying,
                    positionMs = pos,
                    durationMs = duration,
                    shuffleEnabled = player.shuffleModeEnabled,
                    repeatMode = player.repeatMode,
                    hasActiveQueue = player.mediaItemCount > 0
                )
            }
        }
    }

    private fun startPositionTicker() {
        if (positionJob?.isActive == true) return
        positionJob = scope.launch {
            while (isActive) {
                controller?.let { player ->
                    if (player.isPlaying) {
                        val pos = player.currentPosition.coerceAtLeast(0L)
                        val duration = player.duration.takeIf { it > 0L } ?: _snapshot.value.durationMs
                        _snapshot.update { prev ->
                            if (prev.positionMs == pos && prev.durationMs == duration) {
                                prev
                            } else {
                                prev.copy(positionMs = pos, durationMs = duration)
                            }
                        }
                    }
                }
                delay(180L)
            }
        }
    }

    private fun stopPositionTicker() {
        positionJob?.cancel()
        positionJob = null
    }

    fun release() {
        queueJob?.cancel()
        stopPositionTicker()
        controller?.removeListener(playerListener)
        controllerFuture?.let { MediaController.releaseFuture(it) }
        controller = null
        controllerFuture = null
        scope.cancel()
    }
}
