package com.example.data

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.NoiseSuppressor
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.abs

/**
 * Full-duplex voice call engine with hardware AEC/NS, G.711 mu-law companding (2:1 compression),
 * AudioManager communication routing, and thread-safe remote playback queue.
 */
class FriendCallManager(appContext: Context) {

    private val audioManager = appContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var engineScope: CoroutineScope? = null
    private var captureJob: Job? = null
    private var playbackJob: Job? = null

    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null
    private var aec: AcousticEchoCanceler? = null
    private var ns: NoiseSuppressor? = null

    private val isRunningFlag = AtomicBoolean(false)
    private val isMutedFlag = AtomicBoolean(false)
    private val isSpeakerFlag = AtomicBoolean(false)
    private val txSeq = AtomicLong(0L)
    private val lastPlayedSeq = AtomicLong(-1L)
    private val playbackQueue = LinkedBlockingQueue<ByteArray>(24)

    private var savedAudioMode: Int = AudioManager.MODE_NORMAL
    private var savedSpeakerOn: Boolean = false
    private var audioStateSaved: Boolean = false
    private var activeCallId: String? = null

    val isRunning: Boolean get() = isRunningFlag.get()
    val isMuted: Boolean get() = isMutedFlag.get()
    val isSpeakerOn: Boolean get() = isSpeakerFlag.get()

    @SuppressLint("MissingPermission")
    fun start(
        callId: String,
        initialMuted: Boolean = false,
        initialSpeaker: Boolean = false,
        onCapturedMuLawFrame: suspend (seq: Long, muLawBytes: ByteArray) -> Unit
    ): Boolean {
        if (isRunningFlag.get() && activeCallId == callId) {
            return true
        }
        stop()

        activeCallId = callId
        isMutedFlag.set(initialMuted)
        isSpeakerFlag.set(initialSpeaker)
        txSeq.set(0L)
        lastPlayedSeq.set(-1L)
        playbackQueue.clear()

        savedAudioMode = audioManager.mode
        @Suppress("DEPRECATION")
        savedSpeakerOn = audioManager.isSpeakerphoneOn
        audioStateSaved = true

        runCatching {
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = initialSpeaker
        }

        val minRecBuf = AudioRecord.getMinBufferSize(
            SAMPLE_RATE_HZ,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(FRAME_SAMPLES * 2 * 2)

        val minPlayBuf = AudioTrack.getMinBufferSize(
            SAMPLE_RATE_HZ,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(FRAME_SAMPLES * 2 * 2)

        val recorder = runCatching {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                SAMPLE_RATE_HZ,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                minRecBuf * 2
            )
        }.getOrNull()

        if (recorder == null || recorder.state != AudioRecord.STATE_INITIALIZED) {
            runCatching { recorder?.release() }
            restoreAudioMode()
            return false
        }

        if (AcousticEchoCanceler.isAvailable()) {
            aec = runCatching {
                AcousticEchoCanceler.create(recorder.audioSessionId)?.apply { enabled = true }
            }.getOrNull()
        }
        if (NoiseSuppressor.isAvailable()) {
            ns = runCatching {
                NoiseSuppressor.create(recorder.audioSessionId)?.apply { enabled = true }
            }.getOrNull()
        }

        val track = runCatching {
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(SAMPLE_RATE_HZ)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                )
                .setBufferSizeInBytes(minPlayBuf * 2)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        }.getOrNull()

        if (track == null || track.state != AudioTrack.STATE_INITIALIZED) {
            runCatching { track?.release() }
            runCatching { recorder.release() }
            releaseEffects()
            restoreAudioMode()
            return false
        }

        audioRecord = recorder
        audioTrack = track
        isRunningFlag.set(true)

        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        engineScope = scope

        runCatching {
            recorder.startRecording()
            track.play()
        }.onFailure { err ->
            Log.e(TAG, "Failed to start voice call audio streams", err)
            stop()
            return false
        }

        playbackJob = scope.launch {
            while (isActive && isRunningFlag.get()) {
                val pcmChunk = runCatching { playbackQueue.take() }.getOrNull() ?: break
                if (!isRunningFlag.get()) break
                runCatching {
                    track.write(pcmChunk, 0, pcmChunk.size)
                }
            }
        }

        captureJob = scope.launch {
            val pcmSamples = ShortArray(FRAME_SAMPLES)
            while (isActive && isRunningFlag.get()) {
                var filled = 0
                while (filled < FRAME_SAMPLES && isActive && isRunningFlag.get()) {
                    val read = recorder.read(pcmSamples, filled, FRAME_SAMPLES - filled)
                    if (read > 0) {
                        filled += read
                    } else {
                        break
                    }
                }
                if (filled <= 0 || !isRunningFlag.get()) break
                if (isMutedFlag.get()) continue

                // Skip dead digital silence to avoid flooding Firestore when nobody speaks
                var peak = 0
                for (i in 0 until filled) {
                    val a = abs(pcmSamples[i].toInt())
                    if (a > peak) peak = a
                }
                if (peak < 160) continue

                val encoded = pcm16ToMuLaw(pcmSamples, filled)
                val seq = txSeq.getAndIncrement()
                runCatching {
                    onCapturedMuLawFrame(seq, encoded)
                }.onFailure { err ->
                    Log.w(TAG, "Failed to dispatch encrypted voice frame", err)
                }
            }
        }

        return true
    }

    fun enqueueRemoteMuLawFrame(seq: Long, muLawBytes: ByteArray) {
        if (!isRunningFlag.get() || muLawBytes.isEmpty()) return
        val prev = lastPlayedSeq.get()
        if (seq <= prev) return
        lastPlayedSeq.set(seq)
        val pcmBytes = muLawToPcm16Bytes(muLawBytes)
        while (playbackQueue.size >= 16) {
            playbackQueue.poll()
        }
        playbackQueue.offer(pcmBytes)
    }

    fun setMuted(muted: Boolean) {
        isMutedFlag.set(muted)
    }

    fun setSpeakerOn(speakerOn: Boolean) {
        isSpeakerFlag.set(speakerOn)
        if (isRunningFlag.get()) {
            runCatching {
                @Suppress("DEPRECATION")
                audioManager.isSpeakerphoneOn = speakerOn
            }
        }
    }

    fun stop() {
        val wasRunning = isRunningFlag.getAndSet(false)
        activeCallId = null
        captureJob?.cancel()
        playbackJob?.cancel()
        engineScope?.cancel()
        captureJob = null
        playbackJob = null
        engineScope = null
        playbackQueue.clear()
        // Offer empty sentinel not needed because playbackJob is cancelled
        releaseEffects()
        runCatching { audioRecord?.stop() }
        runCatching { audioRecord?.release() }
        audioRecord = null
        runCatching { audioTrack?.pause() }
        runCatching { audioTrack?.flush() }
        runCatching { audioTrack?.stop() }
        runCatching { audioTrack?.release() }
        audioTrack = null
        if (wasRunning || audioStateSaved) {
            restoreAudioMode()
        }
    }

    private fun releaseEffects() {
        runCatching { aec?.release() }
        runCatching { ns?.release() }
        aec = null
        ns = null
    }

    private fun restoreAudioMode() {
        if (!audioStateSaved) return
        audioStateSaved = false
        runCatching {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = savedSpeakerOn
            audioManager.mode = savedAudioMode
        }
    }

    companion object {
        private const val TAG = "FriendCallManager"
        private const val SAMPLE_RATE_HZ = 16_000
        private const val FRAME_MS = 240
        private const val FRAME_SAMPLES = (SAMPLE_RATE_HZ * FRAME_MS) / 1000 // 3840 samples
        private const val MULAW_BIAS = 0x84
        private const val MULAW_CLIP = 32635

        private fun pcm16ToMuLaw(samples: ShortArray, count: Int): ByteArray {
            val out = ByteArray(count)
            for (i in 0 until count) {
                var sample = samples[i].toInt()
                val sign = (sample shr 8) and 0x80
                if (sign != 0) sample = -sample
                if (sample > MULAW_CLIP) sample = MULAW_CLIP
                sample += MULAW_BIAS

                var exponent = 7
                var mask = 0x4000
                while (exponent > 0 && (sample and mask) == 0) {
                    exponent--
                    mask = mask shr 1
                }
                val mantissa = (sample shr (exponent + 3)) and 0x0F
                out[i] = (sign or (exponent shl 4) or mantissa).inv().toByte()
            }
            return out
        }

        private fun muLawToPcm16Bytes(muLaw: ByteArray): ByteArray {
            val out = ByteArray(muLaw.size * 2)
            for (i in muLaw.indices) {
                val uVal = (muLaw[i].toInt().inv()) and 0xFF
                val sign = uVal and 0x80
                val exponent = (uVal shr 4) and 0x07
                val mantissa = uVal and 0x0F
                var sample = ((mantissa shl 3) + MULAW_BIAS) shl exponent
                sample -= MULAW_BIAS
                val s = (if (sign != 0) -sample else sample).coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                out[i * 2] = (s and 0xFF).toByte()
                out[i * 2 + 1] = ((s shr 8) and 0xFF).toByte()
            }
            return out
        }
    }
}
