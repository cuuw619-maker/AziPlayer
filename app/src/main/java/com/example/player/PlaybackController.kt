package com.example.player

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import androidx.core.content.ContextCompat
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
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
    val disqualifiedBySkip: Boolean = false,
    val playbackSpeed: Float = 1.0f,
    val playbackPitch: Float = 1.0f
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
    private var lastReportedTrackKey: String? = null
    private var desiredSpeed: Float = 1.0f
    private var desiredPitch: Float = 1.0f

    private val _snapshot = MutableStateFlow(PlaybackSnapshot())
    val snapshot: StateFlow<PlaybackSnapshot> = _snapshot.asStateFlow()

    private val _fullListenCompleted = MutableSharedFlow<String>(extraBufferCapacity = 8)
    val fullListenCompleted: SharedFlow<String> = _fullListenCompleted.asSharedFlow()

    var onTrackStarted: ((String) -> Unit)? = null
    var onTrackTransitionForSleep: (() -> Boolean)? = null
    var crossfadeSec: Int = 0
        set(value) {
            val safe = value.coerceIn(0, 12)
            field = safe
            AziPlaybackService.applyCrossfadeSec(safe)
        }

    private val playerListener = object : Player.Listener {
        override fun onEvents(player: Player, events: Player.Events) {
            syncFromPlayer(player)
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            syncFromPlayer(controller ?: return)
            if (isPlaying) startPositionTicker() else stopPositionTicker()
        }

        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            val newId = mediaItem?.mediaId
            if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) {
                val stoppedForSleep = onTrackTransitionForSleep?.invoke() == true
                if (stoppedForSleep) {
                    AziPlaybackService.cancelActiveCrossfade(restoreVolume = true)
                    controller?.pause()
                    return
                }
            }
            if (!newId.isNullOrBlank() && newId != lastReportedTrackKey) {
                lastReportedTrackKey = newId
                onTrackStarted?.invoke(newId)
            }
        }
    }

    init {
        AziPlaybackService.onShouldBlockCrossfadeForSleep = {
            val shouldStop = onTrackTransitionForSleep?.invoke() == true
            shouldStop
        }
        AziPlaybackService.onCrossfadeCompleted = { newMediaId ->
            scope.launch {
                if (newMediaId.isNotBlank() && newMediaId != lastReportedTrackKey) {
                    lastReportedTrackKey = newMediaId
                    onTrackStarted?.invoke(newMediaId)
                }
                controller?.let { syncFromPlayer(it) }
            }
        }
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
                if (desiredSpeed != 1.0f || desiredPitch != 1.0f) {
                    mediaController.playbackParameters = PlaybackParameters(desiredSpeed, desiredPitch)
                }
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
                AziPlaybackService.cancelActiveCrossfade(restoreVolume = true)
                val startKey = tracks[startIndex].trackKey
                listenTracker = ListenAttemptTracker(
                    trackKey = startKey,
                    durationMs = tracks[startIndex].durationMs,
                    lastPositionMs = startPositionMs.coerceAtLeast(0L),
                    disqualifiedByForwardSeek = startPositionMs > 2500L
                )
                player.setMediaItems(mediaItems, startIndex, startPositionMs.coerceAtLeast(0L))
                player.volume = 1.0f
                player.playbackParameters = PlaybackParameters(desiredSpeed, desiredPitch)
                player.prepare()
                player.playWhenReady = autoPlay
                if (autoPlay) {
                    lastReportedTrackKey = startKey
                    onTrackStarted?.invoke(startKey)
                }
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
                player.volume = 1.0f
                if (player.playbackState == Player.STATE_IDLE && player.mediaItemCount > 0) {
                    player.prepare()
                }
                player.play()
            }
        }
    }

    fun pausePlayback() {
        AziPlaybackService.cancelActiveCrossfade(restoreVolume = true)
        withController { player ->
            player.pause()
        }
    }

    fun setFadeVolume(volume: Float) {
        withController { player ->
            player.volume = volume.coerceIn(0.0f, 1.0f)
        }
    }

    fun setPlaybackSpeed(speed: Float) {
        val safe = speed.coerceIn(0.5f, 2.0f)
        desiredSpeed = safe
        AziPlaybackService.applyPlaybackParams(desiredSpeed, desiredPitch)
        withController { player ->
            player.playbackParameters = PlaybackParameters(desiredSpeed, desiredPitch)
            syncFromPlayer(player)
        }
        _snapshot.update { it.copy(playbackSpeed = safe) }
    }

    fun setPlaybackPitch(pitch: Float) {
        val safe = pitch.coerceIn(0.5f, 2.0f)
        desiredPitch = safe
        AziPlaybackService.applyPlaybackParams(desiredSpeed, desiredPitch)
        withController { player ->
            player.playbackParameters = PlaybackParameters(desiredSpeed, desiredPitch)
            syncFromPlayer(player)
        }
        _snapshot.update { it.copy(playbackPitch = safe) }
    }

    fun seekTo(positionMs: Long) {
        AziPlaybackService.cancelActiveCrossfade(restoreVolume = true)
        withController { player ->
            val currentPos = player.currentPosition.coerceAtLeast(0L)
            val safe = positionMs.coerceIn(0L, player.duration.coerceAtLeast(0L))
            val tracker = listenTracker
            if (tracker != null && safe > currentPos + 2000L) {
                tracker.disqualifiedByForwardSeek = true
            } else if (tracker != null && safe <= 1500L && tracker.disqualifiedByForwardSeek) {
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
        AziPlaybackService.cancelActiveCrossfade(restoreVolume = true)
        withController { player ->
            player.volume = 1.0f
            if (player.hasNextMediaItem()) {
                player.seekToNextMediaItem()
            } else if (player.mediaItemCount > 0) {
                player.seekTo(0, 0L)
            }
            if (!player.isPlaying) player.play()
        }
    }

    fun skipPrevious(forcePreviousTrack: Boolean = false) {
        AziPlaybackService.cancelActiveCrossfade(restoreVolume = true)
        withController { player ->
            player.volume = 1.0f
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
        val params = player.playbackParameters

        _snapshot.update { prev ->
            if (prev.currentTrackKey == currentId &&
                prev.isPlaying == player.isPlaying &&
                prev.positionMs == pos &&
                prev.durationMs == duration &&
                prev.shuffleEnabled == player.shuffleModeEnabled &&
                prev.repeatMode == player.repeatMode &&
                prev.hasActiveQueue == (player.mediaItemCount > 0) &&
                prev.disqualifiedBySkip == disq &&
                prev.playbackSpeed == params.speed &&
                prev.playbackPitch == params.pitch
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
                    disqualifiedBySkip = disq,
                    playbackSpeed = params.speed,
                    playbackPitch = params.pitch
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
                delay(75L)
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
        AziPlaybackService.onShouldBlockCrossfadeForSleep = null
        AziPlaybackService.onCrossfadeCompleted = null
        controller?.removeListener(playerListener)
        controllerFuture?.let { MediaController.releaseFuture(it) }
        controller = null
        controllerFuture = null
        scope.cancel()
    }
}
