package com.example.data

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

data class RecordedVoiceNote(
    val bytes: ByteArray,
    val mimeType: String,
    val durationMs: Long
)

class VoiceNoteRecorder(private val appContext: Context) {
    private var recorder: MediaRecorder? = null
    private var outputFile: File? = null
    private var startedAtMs: Long = 0L

    val isRecording: Boolean
        get() = recorder != null

    fun currentElapsedMs(): Long {
        if (recorder == null || startedAtMs <= 0L) return 0L
        return (System.currentTimeMillis() - startedAtMs).coerceAtLeast(0L)
    }

    fun startRecording(): Result<Unit> = runCatching {
        stopSilently()
        val dir = File(appContext.cacheDir, "voice_rec").apply { mkdirs() }
        val file = File(dir, "voice_${System.currentTimeMillis()}.m4a")
        val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(appContext)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }
        mr.apply {
            setAudioSource(MediaRecorder.AudioSource.MIC)
            setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            setAudioSamplingRate(24_000)
            setAudioEncodingBitRate(32_000)
            setMaxDuration(MAX_DURATION_MS)
            setOutputFile(file.absolutePath)
            prepare()
            start()
        }
        recorder = mr
        outputFile = file
        startedAtMs = System.currentTimeMillis()
    }.onFailure {
        stopSilently()
    }

    suspend fun stopAndCollect(): Result<RecordedVoiceNote> = withContext(Dispatchers.IO) {
        runCatching {
            val active = recorder ?: error("Запись голоса не запущена.")
            val file = outputFile ?: error("Файл голосовой записи не найден.")
            val elapsedMs = (System.currentTimeMillis() - startedAtMs).coerceIn(300L, MAX_DURATION_MS.toLong())
            recorder = null
            startedAtMs = 0L
            runCatching { active.stop() }
            runCatching { active.release() }
            if (!file.exists() || file.length() < 256L) {
                runCatching { file.delete() }
                error("Голосовое сообщение слишком короткое.")
            }
            if (file.length() > MAX_VOICE_BYTES) {
                runCatching { file.delete() }
                error("Голосовое сообщение превышает 260 КБ.")
            }
            val bytes = file.readBytes()
            runCatching { file.delete() }
            RecordedVoiceNote(
                bytes = bytes,
                mimeType = "audio/mp4",
                durationMs = elapsedMs
            )
        }
    }

    fun cancelRecording() {
        stopSilently()
    }

    private fun stopSilently() {
        val active = recorder
        recorder = null
        startedAtMs = 0L
        if (active != null) {
            runCatching { active.stop() }
            runCatching { active.release() }
        }
        val f = outputFile
        outputFile = null
        if (f != null) {
            runCatching { f.delete() }
        }
    }

    companion object {
        const val MAX_DURATION_MS = 45_000
        const val MAX_VOICE_BYTES = 260_000L
    }
}

class ChatAudioPlayer(private val appContext: Context) {
    private var mediaPlayer: MediaPlayer? = null
    private var tempFile: File? = null
    private var activeMessageId: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var tickerRunnable: Runnable? = null

    fun playBytes(
        messageId: String,
        bytes: ByteArray,
        onStateChanged: (playingId: String?, positionMs: Int, durationMs: Int, isPlaying: Boolean) -> Unit
    ) {
        if (activeMessageId == messageId && mediaPlayer != null) {
            val mp = mediaPlayer!!
            if (mp.isPlaying) {
                mp.pause()
                stopTicker()
                onStateChanged(messageId, mp.currentPosition, mp.duration.coerceAtLeast(0), false)
            } else {
                mp.start()
                startTicker(messageId, onStateChanged)
                onStateChanged(messageId, mp.currentPosition, mp.duration.coerceAtLeast(0), true)
            }
            return
        }

        stop(onStateChanged)
        val dir = File(appContext.cacheDir, "chat_voice_play").apply { mkdirs() }
        val file = File(dir, "play_${messageId.replace(Regex("[^a-zA-Z0-9_]"), "_")}.m4a")
        file.writeBytes(bytes)
        tempFile = file
        activeMessageId = messageId

        val mp = MediaPlayer().apply {
            setDataSource(file.absolutePath)
            prepare()
            setOnCompletionListener {
                stopTicker()
                val dur = runCatching { duration }.getOrDefault(0)
                activeMessageId = null
                runCatching { release() }
                mediaPlayer = null
                runCatching { tempFile?.delete() }
                tempFile = null
                onStateChanged(null, 0, dur, false)
            }
            start()
        }
        mediaPlayer = mp
        startTicker(messageId, onStateChanged)
        onStateChanged(messageId, 0, mp.duration.coerceAtLeast(0), true)
    }

    fun stop(
        onStateChanged: ((playingId: String?, positionMs: Int, durationMs: Int, isPlaying: Boolean) -> Unit)? = null
    ) {
        stopTicker()
        runCatching { mediaPlayer?.stop() }
        runCatching { mediaPlayer?.release() }
        mediaPlayer = null
        activeMessageId = null
        runCatching { tempFile?.delete() }
        tempFile = null
        onStateChanged?.invoke(null, 0, 0, false)
    }

    private fun startTicker(
        messageId: String,
        onStateChanged: (playingId: String?, positionMs: Int, durationMs: Int, isPlaying: Boolean) -> Unit
    ) {
        stopTicker()
        val r = object : Runnable {
            override fun run() {
                val mp = mediaPlayer ?: return
                if (activeMessageId != messageId || !mp.isPlaying) return
                onStateChanged(messageId, mp.currentPosition, mp.duration.coerceAtLeast(0), true)
                mainHandler.postDelayed(this, 100L)
            }
        }
        tickerRunnable = r
        mainHandler.postDelayed(r, 100L)
    }

    private fun stopTicker() {
        tickerRunnable?.let { mainHandler.removeCallbacks(it) }
        tickerRunnable = null
    }
}
