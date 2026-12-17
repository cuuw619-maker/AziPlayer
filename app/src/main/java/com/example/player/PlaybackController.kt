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
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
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
    val hasActiveQueue: Boolean = false,
    val disqualifiedBySkip: Boolean = false
)

private data class ListenAttemptTracker(
    val trackKey: String,
    var durationMs: Long,
    var lastPositionMs: Long,
    var continuousPlayMs: Long = 0L,
    var disqualifiedByForwardSeek: Boolean = false,
    var completedSubmitted: Boolean = false
)

class PlaybackController(context: Context) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var controllerFuture: ListenableFuture<MediaController>? = null
    private var controller: MediaController? = null
    private var positionJob: Job? = null
    private var queueJob: Job? = null
    private var pendingAction: ((MediaController) -> Unit)? = null
    private var listenTracker: ListenAttemptTracker? = null

    private val _snapshot = MutableStateFlow(PlaybackSnapshot())
    val snapshot: StateFlow<PlaybackSnapshot> = _snapshot.asStateFlow()

    private val _fullListenCompleted = MutableSharedFlow<String>(extraBufferCapacity = 8)
    val fullListenCompleted: SharedFlow<String> = _fullListenCompleted.asSharedFlow()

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
                val startKey = tracks[startIndex].trackKey
                listenTracker = ListenAttemptTracker(
                    trackKey = startKey,
                    durationMs = tracks[startIndex].durationMs,
                    lastPositionMs = startPositionMs.coerceAtLeast(0L),
                    disqualifiedByForwardSeek = startPositionMs > 2500L
                )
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
            val currentPos = player.currentPosition.coerceAtLeast(0L)
            val safe = positionMs.coerceIn(0L, player.duration.coerceAtLeast(0L))
            val tracker = listenTracker
            if (tracker != null && safe > currentPos + 2000L) {
                tracker.disqualifiedByForwardSeek = true
            } else if (tracker != null && safe <= 1500L && tracker.disqualifiedByForwardSeek) {
                // Restarting the track cleanly resets the listen attempt
                tracker.disqualifiedByForwardSeek = false
                tracker.continuousPlayMs = 0L
                tracker.completedSubmitted = false
            }
            if (tracker != null) {
                tracker.lastPositionMs = safe
            }
            player.seekTo(safe)
            _snapshot.update {
                it.copy(
                    positionMs = safe,
                    disqualifiedBySkip = tracker?.disqualifiedByForwardSeek == true
                )
            }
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
                seekTo(0L)
            } else if (player.hasPreviousMediaItem()) {
                player.seekToPreviousMediaItem()
                if (!player.isPlaying) player.play()
            } else if (forcePreviousTrack && player.mediaItemCount > 1) {
                player.seekTo(player.mediaItemCount - 1, 0L)
                if (!player.isPlaying) player.play()
            } else {
                seekTo(0L)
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

    private fun evaluateListenProgress(trackKey: String?, pos: Long, duration: Long, isPlaying: Boolean) {
        if (trackKey.isNullOrBlank()) return
        var tracker = listenTracker
        if (tracker == null || tracker.trackKey != trackKey) {
            tracker = ListenAttemptTracker(
                trackKey = trackKey,
                durationMs = duration,
                lastPositionMs = pos,
                disqualifiedByForwardSeek = pos > 3000L
            )
            listenTracker = tracker
            return
        }
        if (duration > 0L) {
            tracker.durationMs = duration
        }
        val activeDuration = tracker.durationMs
        // Handle genuine Repeat-One loop back to start
        if (activeDuration > 5000L && pos < 2000L && tracker.lastPositionMs > (activeDuration * 0.80)) {
            tracker.continuousPlayMs = 0L
            tracker.disqualifiedByForwardSeek = false
            tracker.completedSubmitted = false
            tracker.lastPositionMs = pos
            return
        }

        val delta = pos - tracker.lastPositionMs
        if (isPlaying) {
            if (delta in 1L..2500L && !tracker.disqualifiedByForwardSeek) {
                tracker.continuousPlayMs += delta
            } else if (delta > 2500L) {
                // Catch external seeks (e.g. lock screen / notification scrubber forward)
                tracker.disqualifiedByForwardSeek = true
            }
        }
        tracker.lastPositionMs = pos

        if (activeDuration >= 5000L &&
            !tracker.disqualifiedByForwardSeek &&
            !tracker.completedSubmitted
        ) {
            val reachedThresholdPos = pos >= (activeDuration * 0.95).toLong()
            val accumulatedEnough = tracker.continuousPlayMs >= (activeDuration * 0.90).toLong()
            if (reachedThresholdPos && accumulatedEnough) {
                tracker.completedSubmitted = true
                _fullListenCompleted.tryEmit(trackKey)
            }
        }
    }

    private fun syncFromPlayer(player: Player) {
        val currentId = player.currentMediaItem?.mediaId
        val duration = player.duration.takeIf { it > 0L } ?: 0L
        val pos = player.currentPosition.coerceAtLeast(0L)
        evaluateListenProgress(currentId, pos, duration, player.isPlaying)
        val disq = listenTracker?.disqualifiedByForwardSeek == true

        _snapshot.update { prev ->
            if (prev.currentTrackKey == currentId &&
                prev.isPlaying == player.isPlaying &&
                prev.positionMs == pos &&
                prev.durationMs == duration &&
                prev.shuffleEnabled == player.shuffleModeEnabled &&
                prev.repeatMode == player.repeatMode &&
                prev.hasActiveQueue == (player.mediaItemCount > 0) &&
                prev.disqualifiedBySkip == disq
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
                    hasActiveQueue = player.mediaItemCount > 0,
                    disqualifiedBySkip = disq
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
                        val currentId = player.currentMediaItem?.mediaId
                        val pos = player.currentPosition.coerceAtLeast(0L)
                        val duration = player.duration.takeIf { it > 0L } ?: _snapshot.value.durationMs
                        evaluateListenProgress(currentId, pos, duration, true)
                        val disq = listenTracker?.disqualifiedByForwardSeek == true
                        _snapshot.update { prev ->
                            if (prev.positionMs == pos &&
                                prev.durationMs == duration &&
                                prev.disqualifiedBySkip == disq
                            ) {
                                prev
                            } else {
                                prev.copy(
                                    positionMs = pos,
                                    durationMs = duration,
                                    disqualifiedBySkip = disq
                                )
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
