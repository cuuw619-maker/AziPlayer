package com.example.player

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes as SysAudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.example.MainActivity
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Background playback service with a true dual-deck ExoPlayer engine.
 * Two concurrent decks overlap during equal-power (cos/sin) crossfades so
 * the outgoing track smoothly fades out while the incoming track rises in
 * parallel with zero gap.
 */
class AziPlaybackService : MediaSessionService() {

    private var mediaSession: MediaSession? = null
    private var deckA: ExoPlayer? = null
    private var deckB: ExoPlayer? = null
    private var activeDeck: ExoPlayer? = null
    private var standbyDeck: ExoPlayer? = null

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var monitorJob: Job? = null
    private var crossfadeJob: Job? = null
    private var fadeSwapArmedForMediaId: String? = null

    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null
    private var hasAudioFocus: Boolean = false
    private var resumeOnFocusGain: Boolean = false
    @Volatile
    private var duckMultiplier: Float = 1.0f

    private val focusChangeListener = AudioManager.OnAudioFocusChangeListener { change ->
        serviceScope.launch {
            when (change) {
                AudioManager.AUDIOFOCUS_GAIN -> {
                    hasAudioFocus = true
                    duckMultiplier = 1.0f
                    if (!isCrossfading) {
                        activeDeck?.volume = 1.0f
                    }
                    if (resumeOnFocusGain) {
                        resumeOnFocusGain = false
                        activeDeck?.play()
                    }
                }
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                    duckMultiplier = 0.28f
                    if (!isCrossfading) {
                        activeDeck?.volume = duckMultiplier
                    }
                }
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                    hasAudioFocus = false
                    resumeOnFocusGain = activeDeck?.isPlaying == true || isCrossfading
                    pauseAllDecks()
                }
                AudioManager.AUDIOFOCUS_LOSS -> {
                    hasAudioFocus = false
                    resumeOnFocusGain = false
                    cancelCrossfadeInternal(restoreActiveVolume = true)
                    pauseAllDecks()
                }
            }
        }
    }

    private val activeDeckListener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            if (isPlaying) {
                requestAudioFocusIfNeeded()
                startMonitorLoop()
            } else if (!isCrossfading) {
                stopMonitorLoop()
            }
        }

        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            fadeSwapArmedForMediaId = null
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_ENDED && !isCrossfading) {
                fadeSwapArmedForMediaId = null
            }
        }
    }

    @OptIn(UnstableApi::class)
    private fun buildDeck(audioAttributes: AudioAttributes): ExoPlayer {
        // Manage focus centrally at the service level so deck B never steals focus from deck A.
        return ExoPlayer.Builder(this)
            .setAudioAttributes(audioAttributes, /* handleAudioFocus = */ false)
            .setHandleAudioBecomingNoisy(true)
            .build()
    }

    @OptIn(UnstableApi::class)
    override fun onCreate() {
        super.onCreate()
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()

        val pA = buildDeck(audioAttributes).apply {
            skipSilenceEnabled = configuredSkipSilence
            volume = 1.0f
        }
        val pB = buildDeck(audioAttributes).apply {
            skipSilenceEnabled = configuredSkipSilence
            volume = 1.0f
        }

        deckA = pA
        deckB = pB
        activeDeck = pA
        standbyDeck = pB
        pA.addListener(activeDeckListener)

        serviceInstance = this
        currentAudioSessionId = pA.audioSessionId

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val sessionActivity = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        mediaSession = MediaSession.Builder(this, pA)
            .setSessionActivity(sessionActivity)
            .build()
    }

    private fun requestAudioFocusIfNeeded() {
        if (hasAudioFocus) return
        val am = audioManager ?: return
        val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val req = focusRequest ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(
                    SysAudioAttributes.Builder()
                        .setUsage(SysAudioAttributes.USAGE_MEDIA)
                        .setContentType(SysAudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAcceptsDelayedFocusGain(true)
                .setOnAudioFocusChangeListener(focusChangeListener)
                .build()
                .also { focusRequest = it }
            am.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        } else {
            @Suppress("DEPRECATION")
            am.requestAudioFocus(
                focusChangeListener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN
            ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
        hasAudioFocus = granted
    }

    private fun abandonAudioFocus() {
        val am = audioManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            focusRequest?.let { am.abandonAudioFocusRequest(it) }
        } else {
            @Suppress("DEPRECATION")
            am.abandonAudioFocus(focusChangeListener)
        }
        hasAudioFocus = false
    }

    private fun pauseAllDecks() {
        cancelCrossfadeInternal(restoreActiveVolume = true)
        activeDeck?.pause()
        standbyDeck?.pause()
    }

    private fun startMonitorLoop() {
        if (monitorJob?.isActive == true) return
        monitorJob = serviceScope.launch {
            while (isActive) {
                val active = activeDeck
                val sec = configuredCrossfadeSec
                if (active != null && active.isPlaying && sec > 0 && !isCrossfading) {
                    val durationMs = active.duration
                    val posMs = active.currentPosition
                    val currentId = active.currentMediaItem?.mediaId
                    val crossfadeMs = (sec.coerceIn(1, 12) * 1000L)
                    if (durationMs > crossfadeMs + 3500L &&
                        posMs >= 0L &&
                        currentId != null &&
                        currentId != fadeSwapArmedForMediaId
                    ) {
                        val remainingMs = durationMs - posMs
                        if (remainingMs in 350L..crossfadeMs) {
                            val nextIdx = resolveNextWindowIndex(active)
                            if (nextIdx != C.INDEX_UNSET && nextIdx in 0 until active.mediaItemCount) {
                                // Respect sleep timer "end of track" gate before overlapping.
                                val stopForSleep = onShouldBlockCrossfadeForSleep?.invoke() == true
                                if (!stopForSleep) {
                                    fadeSwapArmedForMediaId = currentId
                                    beginParallelCrossfade(active, nextIdx, remainingMs.coerceAtMost(crossfadeMs))
                                } else {
                                    fadeSwapArmedForMediaId = currentId
                                }
                            }
                        }
                    }
                }
                delay(120L)
            }
        }
    }

    private fun stopMonitorLoop() {
        monitorJob?.cancel()
        monitorJob = null
    }

    private fun resolveNextWindowIndex(player: Player): Int {
        val timeline = player.currentTimeline
        if (timeline.isEmpty) return C.INDEX_UNSET
        if (player.repeatMode == Player.REPEAT_MODE_ONE) {
            return player.currentMediaItemIndex
        }
        return timeline.getNextWindowIndex(
            player.currentMediaItemIndex,
            player.repeatMode,
            player.shuffleModeEnabled
        )
    }

    @OptIn(UnstableApi::class)
    private fun beginParallelCrossfade(
        outgoing: ExoPlayer,
        nextIndex: Int,
        requestedFadeMs: Long
    ) {
        val incoming = standbyDeck ?: return
        if (incoming === outgoing) return
        crossfadeJob?.cancel()

        val count = outgoing.mediaItemCount
        if (count == 0 || nextIndex !in 0 until count) return

        val items = ArrayList<MediaItem>(count)
        for (i in 0 until count) {
            items.add(outgoing.getMediaItemAt(i))
        }
        val nextMediaId = items[nextIndex].mediaId

        isCrossfading = true
        crossfadeProgress = 0f

        crossfadeJob = serviceScope.launch {
            try {
                // Prepare incoming deck with the full queue so it can cleanly own MediaSession.
                incoming.stop()
                incoming.clearMediaItems()
                incoming.setMediaItems(items, nextIndex, 0L)
                incoming.shuffleModeEnabled = outgoing.shuffleModeEnabled
                incoming.repeatMode = outgoing.repeatMode
                incoming.skipSilenceEnabled = configuredSkipSilence
                incoming.playbackParameters = outgoing.playbackParameters
                incoming.volume = 0.0f
                incoming.prepare()
                incoming.playWhenReady = true

                // Wait briefly for the incoming stream/file to buffer so fade-in starts with real audio.
                val waitStart = SystemClock.elapsedRealtime()
                while (isActive &&
                    incoming.playbackState == Player.STATE_BUFFERING &&
                    SystemClock.elapsedRealtime() - waitStart < 1800L
                ) {
                    if (!outgoing.isPlaying) {
                        cancelCrossfadeInternal(restoreActiveVolume = true)
                        return@launch
                    }
                    delay(24L)
                }

                // Abort safely if incoming failed to load so outgoing finishes uninterrupted.
                if (incoming.playerError != null) {
                    cancelCrossfadeInternal(restoreActiveVolume = true)
                    return@launch
                }

                val outRemaining = (outgoing.duration - outgoing.currentPosition)
                    .takeIf { outgoing.duration > 0L }
                    ?: requestedFadeMs
                val actualFadeMs = min(requestedFadeMs, max(450L, outRemaining))
                val fadeStart = SystemClock.elapsedRealtime()

                while (isActive) {
                    if (!outgoing.playWhenReady) {
                        cancelCrossfadeInternal(restoreActiveVolume = true)
                        return@launch
                    }
                    val elapsed = SystemClock.elapsedRealtime() - fadeStart
                    val progress = (elapsed.toFloat() / actualFadeMs.toFloat()).coerceIn(0f, 1f)
                    val angle = progress * Math.PI * 0.5
                    val outGain = cos(angle).toFloat().coerceIn(0f, 1f) * duckMultiplier
                    val inGain = sin(angle).toFloat().coerceIn(0f, 1f) * duckMultiplier

                    outgoing.volume = outGain
                    incoming.volume = inGain
                    crossfadeProgress = progress

                    if (progress >= 1f) break
                    delay(16L)
                }

                // Complete seamless deck handoff.
                incoming.volume = duckMultiplier
                outgoing.removeListener(activeDeckListener)
                incoming.addListener(activeDeckListener)

                activeDeck = incoming
                standbyDeck = outgoing
                fadeSwapArmedForMediaId = null

                currentAudioSessionId = incoming.audioSessionId
                onActiveSessionChanged?.invoke(currentAudioSessionId)

                mediaSession?.player = incoming

                outgoing.pause()
                outgoing.stop()
                outgoing.clearMediaItems()
                outgoing.volume = 1.0f

                isCrossfading = false
                crossfadeProgress = 0f

                if (nextMediaId.isNotBlank()) {
                    onCrossfadeCompleted?.invoke(nextMediaId)
                }
            } catch (_: Throwable) {
                cancelCrossfadeInternal(restoreActiveVolume = true)
            }
        }
    }

    private fun cancelCrossfadeInternal(restoreActiveVolume: Boolean) {
        val hadFade = isCrossfading || crossfadeJob != null
        crossfadeJob?.cancel()
        crossfadeJob = null
        isCrossfading = false
        crossfadeProgress = 0f
        if (hadFade) {
            standbyDeck?.let { standby ->
                standby.pause()
                standby.stop()
                standby.clearMediaItems()
                standby.volume = 1.0f
            }
        }
        if (restoreActiveVolume) {
            activeDeck?.volume = duckMultiplier
        }
    }

    @OptIn(UnstableApi::class)
    private fun applySkipSilenceInternal(enabled: Boolean) {
        runCatching { deckA?.skipSilenceEnabled = enabled }
        runCatching { deckB?.skipSilenceEnabled = enabled }
    }

    private fun applyPlaybackParamsInternal(speed: Float, pitch: Float) {
        val params = PlaybackParameters(speed.coerceIn(0.5f, 2.0f), pitch.coerceIn(0.5f, 2.0f))
        runCatching { activeDeck?.playbackParameters = params }
        runCatching { standbyDeck?.playbackParameters = params }
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? {
        return mediaSession
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = activeDeck ?: mediaSession?.player
        if (player == null || !player.playWhenReady || player.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        stopMonitorLoop()
        cancelCrossfadeInternal(restoreActiveVolume = false)
        abandonAudioFocus()
        currentAudioSessionId = 0
        serviceInstance = null
        mediaSession?.release()
        mediaSession = null
        deckA?.removeListener(activeDeckListener)
        deckB?.removeListener(activeDeckListener)
        deckA?.release()
        deckB?.release()
        deckA = null
        deckB = null
        activeDeck = null
        standbyDeck = null
        serviceScope.cancel()
        super.onDestroy()
    }

    companion object {
        @Volatile
        var currentAudioSessionId: Int = 0

        @Volatile
        var configuredCrossfadeSec: Int = 0

        @Volatile
        var configuredSkipSilence: Boolean = false

        @Volatile
        var isCrossfading: Boolean = false

        @Volatile
        var crossfadeProgress: Float = 0f

        @Volatile
        private var serviceInstance: AziPlaybackService? = null

        @Volatile
        var onActiveSessionChanged: ((Int) -> Unit)? = null

        @Volatile
        var onCrossfadeCompleted: ((String) -> Unit)? = null

        @Volatile
        var onShouldBlockCrossfadeForSleep: (() -> Boolean)? = null

        fun applySkipSilence(enabled: Boolean) {
            configuredSkipSilence = enabled
            serviceInstance?.applySkipSilenceInternal(enabled)
        }

        fun applyCrossfadeSec(sec: Int) {
            val safe = sec.coerceIn(0, 12)
            configuredCrossfadeSec = safe
            if (safe == 0) {
                serviceInstance?.cancelCrossfadeInternal(restoreActiveVolume = true)
            }
        }

        fun applyPlaybackParams(speed: Float, pitch: Float) {
            serviceInstance?.applyPlaybackParamsInternal(speed, pitch)
        }

        fun cancelActiveCrossfade(restoreVolume: Boolean = true) {
            serviceInstance?.cancelCrossfadeInternal(restoreActiveVolume = restoreVolume)
        }
    }
}
