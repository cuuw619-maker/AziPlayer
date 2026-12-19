package com.example.player

import android.content.Context
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import org.json.JSONArray
import org.json.JSONObject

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
 * Manages real Android AudioFX (5-band Equalizer + BassBoost), shader mode preference,
 * and per-track playback statistics for Smart Collections (Recent / Rare).
 */
class AziAudioEffectsManager(context: Context) {

    private val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private var boundSessionId: Int = 0
    private var equalizer: Equalizer? = null
    private var bassBoost: BassBoost? = null

    var eqEnabled: Boolean = prefs.getBoolean(KEY_EQ_ENABLED, false)
        private set
    var eqPresetId: String = prefs.getString(KEY_EQ_PRESET, "flat") ?: "flat"
        private set
    var eqBandsDb: List<Double> = loadBands()
        private set
    var bassBoostStrength: Int = prefs.getInt(KEY_BASS_BOOST, 0).coerceIn(0, 1000)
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
            applyBandsToHardware()
            audioFxSupported = true
        }.onFailure {
            audioFxSupported = false
            releaseEffects()
        }
    }

    private fun applyBandsToHardware() {
        val eq = equalizer ?: return
        runCatching {
            eq.enabled = eqEnabled
            val numBands = eq.numberOfBands.toInt().coerceAtLeast(1)
            val range = eq.bandLevelRange
            val minMb = range[0].toInt()
            val maxMb = range[1].toInt()
            for (b in 0 until numBands) {
                val mappedIdx = ((b.toFloat() / numBands) * eqBandsDb.size).toInt()
                    .coerceIn(0, eqBandsDb.lastIndex)
                val targetMb = (eqBandsDb[mappedIdx] * 100.0).toInt().coerceIn(minMb, maxMb)
                eq.setBandLevel(b.toShort(), targetMb.toShort())
            }
        }
        bassBoost?.let { bb ->
            runCatching {
                bb.enabled = eqEnabled && bassBoostStrength > 0
                if (bb.strengthSupported) {
                    bb.setStrength(bassBoostStrength.coerceIn(0, 1000).toShort())
                }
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
        eqEnabled = preset.id != "flat" || preset.bassBoost > 0 || eqEnabled
        persistEq()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setBand(bandIndex: Int, gainDb: Double) {
        if (bandIndex !in 0..4) return
        val mutable = eqBandsDb.toMutableList()
        mutable[bandIndex] = gainDb.coerceIn(-12.0, 12.0)
        eqBandsDb = mutable
        eqPresetId = "custom"
        eqEnabled = true
        persistEq()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
    }

    fun setBassBoost(strength: Int) {
        bassBoostStrength = strength.coerceIn(0, 1000)
        if (bassBoostStrength > 0) eqEnabled = true
        persistEq()
        attachSessionIfNeeded(AziPlaybackService.currentAudioSessionId)
        applyBandsToHardware()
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
        // Cap stored entries to 400 most recent to keep prefs compact.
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
        equalizer = null
        bassBoost = null
        boundSessionId = 0
    }

    companion object {
        private const val PREFS_NAME = "azi_audio_effects_prefs"
        private const val KEY_EQ_ENABLED = "eq_enabled"
        private const val KEY_EQ_PRESET = "eq_preset"
        private const val KEY_EQ_BANDS = "eq_bands_db"
        private const val KEY_BASS_BOOST = "bass_boost"
        private const val KEY_SHADER_MODE = "shader_mode"
        private const val KEY_TRACK_STATS = "track_stats_json"

        val PRESETS = listOf(
            AziEqPreset("flat", "Ровный", listOf(0.0, 0.0, 0.0, 0.0, 0.0), 0),
            AziEqPreset("bass", "Бас", listOf(5.5, 3.0, 0.0, -0.5, 0.5), 650),
            AziEqPreset("vocal", "Вокал", listOf(-1.5, 1.0, 4.0, 3.0, 0.5), 120),
            AziEqPreset("electronic", "Электро", listOf(4.5, 2.0, -1.0, 2.5, 4.0), 480),
            AziEqPreset("acoustic", "Акустика", listOf(2.0, 1.5, 1.0, 2.5, 3.0), 180),
            AziEqPreset("rock", "Рок", listOf(4.0, 1.5, -1.0, 2.5, 3.5), 350)
        )
    }
}
