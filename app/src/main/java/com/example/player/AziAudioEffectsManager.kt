package com.example.player

import android.content.Context
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.LoudnessEnhancer
import android.media.audiofx.PresetReverb
import android.media.audiofx.Virtualizer
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.log10

data class AziEqPreset(
    val id: String,
    val label: String,
    val bandsDb: List<Double>,
    val bassBoost: Int
)

data class TrackPlayStat(
    val lastPlayedMs: Long,
    val playCount: Int
)

/**
 * Manages real Android AudioFX (5-band Equalizer, BassBoost, LoudnessEnhancer,
 * Virtualizer stereo width, PresetReverb), lab feature toggles (skip silence,
 * crossfade, sleep fade, live visualizer, reactive cover, lyrics offset/font scale),
 * and per-track playback statistics for Smart Collections.
 */
class AziAudioEffectsManager(context: Context) {

    private val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private var boundSessionId: Int = 0
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var virtualizer: Virtualizer? = null
    private var presetReverb: PresetReverb? = null

    var eqEnabled: Boolean = prefs.getBoolean(KEY_EQ_ENABLED, false)
        private set
    var eqPresetId: String = prefs.getString(KEY_EQ_PRESET, "flat") ?: "flat"
        private set
    var eqBandsDb: List<Double> = loadBands()
        private set
    var bassBoostStrength: Int = prefs.getInt(KEY_BASS_BOOST, 0).coerceIn(0, 1000)
        private set
    var loudnessNormEnabled: Boolean = prefs.getBoolean(KEY_LOUDNESS_NORM, false)
        private set
    var skipSilenceEnabled: Boolean = prefs.getBoolean(KEY_SKIP_SILENCE, false)
        private set
    var crossfadeSec: Int = prefs.getInt(KEY_CROSSFADE_SEC, 0).coerceIn(0, 12)
        private set
    var virtualizerStrength: Int = prefs.getInt(KEY_VIRTUALIZER, 0).coerceIn(0, 1000)
        private set
    var reverbPreset: Int = prefs.getInt(KEY_REVERB_PRESET, 0).coerceIn(0, 6)
        private set
    var sleepFadeSec: Int = prefs.getInt(KEY_SLEEP_FADE_SEC, 10).coerceIn(5, 30)
        private set
    var visualizerEnabled: Boolean = prefs.getBoolean(KEY_VISUALIZER_ENABLED, true)
        private set
    var reactiveCoverEnabled: Boolean = prefs.getBoolean(KEY_REACTIVE_COVER_ENABLED, true)
        private set
    var lyricsOffsetMs: Int = prefs.getInt(KEY_LYRICS_OFFSET_MS, 0).coerceIn(-5000, 5000)
        private set
    var lyricsFontScale: Float = prefs.getFloat(KEY_LYRICS_FONT_SCALE, 1.0f).coerceIn(0.8f, 1.35f)
        private set
    var shaderMode: String = prefs.getString(KEY_SHADER_MODE, "auto") ?: "auto"
        private set
    var audioFxSupported: Boolean = true
        private set

    private val trackStats = HashMap<String, TrackPlayStat>().apply {
        val raw = prefs.getString(KEY_TRACK_STATS, null)
        if (!raw.isNullOrBlank()) {
            runCatching {
                val obj = JSONObject(raw)
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    val item = obj.optJSONObject(key) ?: continue
                    put(
                        key,
                        TrackPlayStat(
                            lastPlayedMs = item.optLong("lastPlayedMs", 0L),
                            playCount = item.optInt("playCount", 0)
                        )
                    )
                }
            }
        }
    }

    private fun loadBands(): List<Double> {
        val raw = prefs.getString(KEY_EQ_BANDS, null)
        if (!raw.isNullOrBlank()) {
            runCatching {
                val arr = JSONArray(raw)
                if (arr.length() == 5) {
                    return List(5) { idx -> arr.optDouble(idx, 0.0).coerceIn(-12.0, 12.0) }
                }
            }
        }
        return listOf(0.0, 0.0, 0.0, 0.0, 0.0)
    }

    fun attachSessionIfNeeded(sessionId: Int) {
        if (sessionId <= 0 || sessionId == boundSessionId) return
        releaseEffects()
        boundSessionId = sessionId
        runCatching {
            equalizer = Equalizer(0, sessionId).apply {
                enabled = eqEnabled
            }
            bassBoost = BassBoost(0, sessionId).apply {
                enabled = eqEnabled && bassBoostStrength > 0
                if (strengthSupported) {
                    setStrength(bassBoostStrength.toShort())
                }
            }
            loudnessEnhancer = runCatching {
                LoudnessEnhancer(sessionId).apply {
                    setTargetGain(if (loudnessNormEnabled) LOUDNESS_TARGET_MB else 0)
                    enabled = loudnessNormEnabled
                }
            }.getOrNull()
            virtualizer = runCatching {
                Virtualizer(0, sessionId).apply {
                    enabled = virtualizerStrength > 0
                    if (strengthSupported) {
                        setStrength(virtualizerStrength.toShort())
                    }
                }
            }.getOrNull()
            presetReverb = runCatching {
                PresetReverb(0, sessionId).apply {
                    preset = reverbPreset.toShort()
                    enabled = reverbPreset > 0
                }
            }.getOrNull()
            applyBandsToHardware()
            audioFxSupported = true
        }.onFailure {
            audioFxSupported = false
            releaseEffects()
        }
    }

    private fun interpolateGainDb(centerFreqHz: Double): Double {
        val logF = log10(centerFreqHz.coerceIn(CANONICAL_CENTERS_HZ.first(), CANONICAL_CENTERS_HZ.last()))
        if (logF <= LOG_CENTERS.first()) return eqBandsDb.first()
        if (logF >= LOG_CENTERS.last()) return eqBandsDb.last()
        for (i in 0 until LOG_CENTERS.lastIndex) {
            val l0 = LOG_CENTERS[i]
            val l1 = LOG_CENTERS[i + 1]
            if (logF in l0..l1) {
                val t = if (l1 > l0) (logF - l0) / (l1 - l0) else 0.0
                return eqBandsDb[i] + (eqBandsDb[i + 1] - eqBandsDb[i]) * t
            }
        }
        return 0.0
    }

    private fun applyBandsToHardware() {
        equalizer?.let { eq ->
            runCatching {
                eq.enabled = eqEnabled
                val numBands = eq.numberOfBands.toInt().coerceAtLeast(1)
                val range = eq.bandLevelRange
                val minMb = range[0].toInt()
                val maxMb = range[1].toInt()
                for (b in 0 until numBands) {
                    val gainDb = if (!eqEnabled) {
                        0.0
                    } else {
                        val centerMhz = runCatching { eq.getCenterFreq(b.toShort()) }.getOrDefault(0)
                        if (centerMhz > 0) {
                            interpolateGainDb(centerMhz / 1000.0)
                        } else {
                            val mappedIdx = ((b.toFloat() / numBands) * eqBandsDb.size).toInt()
                                .coerceIn(0, eqBandsDb.lastIndex)
                            eqBandsDb[mappedIdx]
                        }
                    }
                    val targetMb = (gainDb * 100.0).toInt().coerceIn(minMb, maxMb)
                    eq.setBandLevel(b.toShort(), targetMb.toShort())
                }
            }
        }
        bassBoost?.let { bb ->
            runCatching {
                bb.enabled = eqEnabled && bassBoostStrength > 0
                if (bb.strengthSupported) {
                    bb.setStrength(if (eqEnabled) bassBoostStrength.coerceIn(0, 1000).toShort() else 0)
                }
            }
        }
        loudnessEnhancer?.let { le ->
            runCatching {
                le.setTargetGain(if (loudnessNormEnabled) LOUDNESS_TARGET_MB else 0)
                le.enabled = loudnessNormEnabled
            }
        }
        virtualizer?.let { vz ->
            runCatching {
                vz.enabled = virtualizerStrength > 0
                if (vz.strengthSupported) {
                    vz.setStrength(virtualizerStrength.coerceIn(0, 1000).toShort())
                }
            }
        }
        presetReverb?.let { rv ->
            runCatching {
                rv.preset = reverbPreset.coerceIn(0, 6).toShort()
                rv.enabled = reverbPreset > 0
            }
        }
    }

    fun setEqEnabled(enabled: Boolean) {
        eqEnabled = enabled
        prefs.edit().putBoolean(KEY_EQ_ENABLED, enabled).apply()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setPreset(presetId: String) {
        val preset = PRESETS.firstOrNull { it.id == presetId } ?: PRESETS.first()
        eqPresetId = preset.id
        eqBandsDb = preset.bandsDb
        bassBoostStrength = preset.bassBoost
        eqEnabled = preset.id != "flat" || preset.bassBoost > 0
        persistEq()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setBand(bandIndex: Int, gainDb: Double) {
        if (bandIndex !in 0..4) return
        val mutable = eqBandsDb.toMutableList()
        mutable[bandIndex] = gainDb.coerceIn(-12.0, 12.0)
        eqBandsDb = mutable
        val matched = PRESETS.firstOrNull { preset ->
            preset.bassBoost == bassBoostStrength &&
                preset.bandsDb.indices.all { kotlin.math.abs(preset.bandsDb[it] - mutable[it]) < 0.05 }
        }
        eqPresetId = matched?.id ?: "custom"
        eqEnabled = true
        persistEq()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setBassBoost(strength: Int) {
        bassBoostStrength = strength.coerceIn(0, 1000)
        val matched = PRESETS.firstOrNull { preset ->
            preset.bassBoost == bassBoostStrength &&
                preset.bandsDb.indices.all { kotlin.math.abs(preset.bandsDb[it] - eqBandsDb[it]) < 0.05 }
        }
        eqPresetId = matched?.id ?: "custom"
        eqEnabled = bassBoostStrength > 0 || eqBandsDb.any { kotlin.math.abs(it) > 0.05 }
        persistEq()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setLoudnessNormEnabled(enabled: Boolean) {
        loudnessNormEnabled = enabled
        prefs.edit().putBoolean(KEY_LOUDNESS_NORM, enabled).apply()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setSkipSilenceEnabled(enabled: Boolean) {
        skipSilenceEnabled = enabled
        prefs.edit().putBoolean(KEY_SKIP_SILENCE, enabled).apply()
        AziPlaybackService.applySkipSilence(enabled)
    }

    fun setCrossfadeSec(sec: Int) {
        crossfadeSec = sec.coerceIn(0, 12)
        prefs.edit().putInt(KEY_CROSSFADE_SEC, crossfadeSec).apply()
    }

    fun setVirtualizerStrength(strength: Int) {
        virtualizerStrength = strength.coerceIn(0, 1000)
        prefs.edit().putInt(KEY_VIRTUALIZER, virtualizerStrength).apply()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setReverbPreset(preset: Int) {
        reverbPreset = preset.coerceIn(0, 6)
        prefs.edit().putInt(KEY_REVERB_PRESET, reverbPreset).apply()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setSleepFadeSec(sec: Int) {
        sleepFadeSec = sec.coerceIn(5, 30)
        prefs.edit().putInt(KEY_SLEEP_FADE_SEC, sleepFadeSec).apply()
    }

    fun setVisualizerEnabled(enabled: Boolean) {
        visualizerEnabled = enabled
        prefs.edit().putBoolean(KEY_VISUALIZER_ENABLED, enabled).apply()
    }

    fun setReactiveCoverEnabled(enabled: Boolean) {
        reactiveCoverEnabled = enabled
        prefs.edit().putBoolean(KEY_REACTIVE_COVER_ENABLED, enabled).apply()
    }

    fun setLyricsOffsetMs(offsetMs: Int) {
        lyricsOffsetMs = offsetMs.coerceIn(-5000, 5000)
        prefs.edit().putInt(KEY_LYRICS_OFFSET_MS, lyricsOffsetMs).apply()
    }

    fun setLyricsFontScale(scale: Float) {
        lyricsFontScale = scale.coerceIn(0.8f, 1.35f)
        prefs.edit().putFloat(KEY_LYRICS_FONT_SCALE, lyricsFontScale).apply()
    }

    fun setShaderMode(mode: String) {
        val normalized = when (mode.trim().lowercase()) {
            "wgsl", "impeller", "minimal" -> mode.trim().lowercase()
            else -> "auto"
        }
        shaderMode = normalized
        prefs.edit().putString(KEY_SHADER_MODE, normalized).apply()
    }

    fun recordTrackStarted(trackKey: String) {
        if (trackKey.isBlank()) return
        val prev = trackStats[trackKey]
        trackStats[trackKey] = TrackPlayStat(
            lastPlayedMs = System.currentTimeMillis(),
            playCount = (prev?.playCount ?: 0) + 1
        )
        persistStats()
    }

    fun trackStatsToBridgeMap(): Map<String, Map<String, Any>> {
        val out = HashMap<String, Map<String, Any>>(trackStats.size)
        for ((key, stat) in trackStats) {
            out[key] = mapOf(
                "lastPlayedMs" to stat.lastPlayedMs,
                "playCount" to stat.playCount
            )
        }
        return out
    }

    private fun persistEq() {
        val arr = JSONArray()
        eqBandsDb.forEach { arr.put(it) }
        prefs.edit()
            .putBoolean(KEY_EQ_ENABLED, eqEnabled)
            .putString(KEY_EQ_PRESET, eqPresetId)
            .putString(KEY_EQ_BANDS, arr.toString())
            .putInt(KEY_BASS_BOOST, bassBoostStrength)
            .apply()
    }

    private fun persistStats() {
        val obj = JSONObject()
        val entries = trackStats.entries
            .sortedByDescending { it.value.lastPlayedMs }
            .take(400)
        for ((k, v) in entries) {
            obj.put(
                k,
                JSONObject().apply {
                    put("lastPlayedMs", v.lastPlayedMs)
                    put("playCount", v.playCount)
                }
            )
        }
        prefs.edit().putString(KEY_TRACK_STATS, obj.toString()).apply()
    }

    fun releaseEffects() {
        runCatching { equalizer?.release() }
        runCatching { bassBoost?.release() }
        runCatching { loudnessEnhancer?.release() }
        runCatching { virtualizer?.release() }
        runCatching { presetReverb?.release() }
        equalizer = null
        bassBoost = null
        loudnessEnhancer = null
        virtualizer = null
        presetReverb = null
        boundSessionId = 0
    }

    companion object {
        private const val PREFS_NAME = "azi_audio_effects_prefs"
        private const val KEY_EQ_ENABLED = "eq_enabled"
        private const val KEY_EQ_PRESET = "eq_preset"
        private const val KEY_EQ_BANDS = "eq_bands_db"
        private const val KEY_BASS_BOOST = "bass_boost"
        private const val KEY_LOUDNESS_NORM = "loudness_norm"
        private const val KEY_SKIP_SILENCE = "skip_silence"
        private const val KEY_CROSSFADE_SEC = "crossfade_sec"
        private const val KEY_VIRTUALIZER = "virtualizer_strength"
        private const val KEY_REVERB_PRESET = "reverb_preset"
        private const val KEY_SLEEP_FADE_SEC = "sleep_fade_sec"
        private const val KEY_VISUALIZER_ENABLED = "visualizer_enabled"
        private const val KEY_REACTIVE_COVER_ENABLED = "reactive_cover_enabled"
        private const val KEY_LYRICS_OFFSET_MS = "lyrics_offset_ms"
        private const val KEY_LYRICS_FONT_SCALE = "lyrics_font_scale"
        private const val KEY_SHADER_MODE = "shader_mode"
        private const val KEY_TRACK_STATS = "track_stats_json"
        private const val LOUDNESS_TARGET_MB = 220

        private val CANONICAL_CENTERS_HZ = doubleArrayOf(60.0, 230.0, 910.0, 3600.0, 14000.0)
        private val LOG_CENTERS = DoubleArray(CANONICAL_CENTERS_HZ.size) { i ->
            log10(CANONICAL_CENTERS_HZ[i])
        }

        val PRESETS = listOf(
            AziEqPreset("flat", "Ровный", listOf(0.0, 0.0, 0.0, 0.0, 0.0), 0),
            AziEqPreset("bass", "Бас", listOf(6.0, 3.5, 0.0, -0.5, 0.5), 650),
            AziEqPreset("vocal", "Вокал", listOf(-1.5, 1.0, 4.5, 3.0, 0.5), 100),
            AziEqPreset("electronic", "Электро", listOf(5.0, 2.0, -1.5, 2.5, 4.5), 500),
            AziEqPreset("rock", "Рок", listOf(4.5, 1.5, -1.0, 2.5, 4.0), 320),
            AziEqPreset("acoustic", "Акустика", listOf(2.0, 1.5, 1.0, 2.5, 3.5), 160),
            AziEqPreset("pop", "Поп", listOf(1.5, 3.0, 2.0, 1.5, 3.5), 220),
            AziEqPreset("night", "Ночь", listOf(3.5, 1.5, -0.5, -1.5, -2.5), 280)
        )
    }
}
