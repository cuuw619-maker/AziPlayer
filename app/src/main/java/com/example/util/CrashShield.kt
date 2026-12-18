package com.example.util

import android.content.Context
import android.util.Log
import com.example.rust.AziNativeCore
import kotlinx.coroutines.CoroutineExceptionHandler
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter

/**
 * Intercepts uncaught Android & Coroutine exceptions, persists the last crash report
 * to app-private storage, forwards it to the Rust Crash Shield ring buffer when loaded,
 * and allows the Flutter recovery overlay to display diagnostics and enter Safe Mode.
 */
object CrashShield {
    private const val TAG = "CrashShield"
    private const val CRASH_FILE = "last_crash.json"
    private const val PREFS_NAME = "azi_crash_shield_prefs"
    private const val KEY_SAFE_MODE = "safe_mode_enabled"
    private const val KEY_PERSISTED_PLUGINS = "persisted_plugins_json"

    @Volatile
    private var installed = false

    @Volatile
    private var appContext: Context? = null

    @Volatile
    private var previousHandler: Thread.UncaughtExceptionHandler? = null

    val coroutineExceptionHandler: CoroutineExceptionHandler =
        CoroutineExceptionHandler { _, throwable ->
            recordCrash(
                source = "android.coroutine",
                throwable = throwable,
                fatal = false
            )
        }

    fun install(context: Context) {
        val ctx = context.applicationContext
        appContext = ctx
        if (installed) return
        installed = true

        // Restore safe mode flag into Rust core if loaded.
        val safeMode = isSafeModeEnabled()
        AziNativeCore.setSafeMode(safeMode)

        // Restore user plugins from SharedPreferences if Rust core is loaded.
        val savedPlugins = ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_PERSISTED_PLUGINS, null)
        if (!savedPlugins.isNullOrBlank() && AziNativeCore.isLoaded && !safeMode) {
            runCatching { AziNativeCore.importPluginsJson(savedPlugins) }
        }

        previousHandler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            runCatching {
                recordCrash(
                    source = "android.thread.${thread.name}",
                    throwable = throwable,
                    fatal = true
                )
            }
            // Keep process stable if possible on non-fatal background threads;
            // delegate only main-thread fatal crashes after saving snapshot.
            if (thread.name == "main") {
                previousHandler?.uncaughtException(thread, throwable)
            } else {
                Log.e(TAG, "Captured background thread crash on ${thread.name}", throwable)
            }
        }
    }

    fun recordCrash(source: String, throwable: Throwable, fatal: Boolean): Map<String, Any?> {
        val sw = StringWriter()
        throwable.printStackTrace(PrintWriter(sw))
        val stack = sw.toString().take(8000)
        val msg = throwable.message ?: throwable::class.java.simpleName
        return recordCrashRaw(source, msg, stack, fatal)
    }

    fun recordCrashRaw(
        source: String,
        message: String,
        stackTrace: String,
        fatal: Boolean
    ): Map<String, Any?> {
        val now = System.currentTimeMillis()
        val obj = JSONObject().apply {
            put("timestampMs", now)
            put("source", source.take(80))
            put("message", message.take(2000))
            put("stackTrace", stackTrace.take(8000))
            put("fatal", fatal)
        }
        Log.e(TAG, "[$source] $message")

        appContext?.let { ctx ->
            runCatching {
                File(ctx.filesDir, CRASH_FILE).writeText(obj.toString())
            }
        }
        AziNativeCore.recordCrash(source, message, stackTrace, fatal)

        return mapOf(
            "timestampMs" to now,
            "source" to source.take(80),
            "message" to message.take(2000),
            "stackTrace" to stackTrace.take(8000),
            "fatal" to fatal
        )
    }

    fun getLastCrashMap(): Map<String, Any?>? {
        val ctx = appContext ?: return null
        val file = File(ctx.filesDir, CRASH_FILE)
        if (!file.exists()) return null
        return runCatching {
            val obj = JSONObject(file.readText())
            mapOf(
                "timestampMs" to obj.optLong("timestampMs", 0L),
                "source" to obj.optString("source", "android"),
                "message" to obj.optString("message", "Неизвестный сбой"),
                "stackTrace" to obj.optString("stackTrace", ""),
                "fatal" to obj.optBoolean("fatal", false)
            )
        }.getOrNull()
    }

    fun clearLastCrash() {
        appContext?.let { ctx ->
            runCatching {
                val file = File(ctx.filesDir, CRASH_FILE)
                if (file.exists()) file.delete()
            }
        }
        AziNativeCore.clearCrashLogs()
    }

    fun isSafeModeEnabled(): Boolean {
        val ctx = appContext ?: return false
        return ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_SAFE_MODE, false)
    }

    fun setSafeModeEnabled(enabled: Boolean) {
        appContext?.let { ctx ->
            ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_SAFE_MODE, enabled)
                .apply()
        }
        AziNativeCore.setSafeMode(enabled)
    }

    fun persistPluginsSnapshot(json: String) {
        if (json.isBlank()) return
        appContext?.let { ctx ->
            ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_PERSISTED_PLUGINS, json)
                .apply()
        }
    }

    fun loadPersistedPluginsJson(): String {
        val ctx = appContext ?: return "[]"
        return ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_PERSISTED_PLUGINS, null)
            ?.takeIf { it.isNotBlank() }
            ?: defaultFallbackPluginsJson()
    }

    fun defaultFallbackPluginsJson(): String {
        val arr = JSONArray()
        arr.put(
            JSONObject().apply {
                put("id", "studio_glow_warm")
                put("name", "Тёплый студийный свет")
                put("version", "1.0.0")
                put("author", "Azi Studio")
                put("category", "shader")
                put("enabled", true)
                put("description", "Мягко усиливает янтарное свечение обложки и сглаживает скорость движения GLSL-облаков.")
                put("configJson", """{"glowIntensity":0.82,"speedMultiplier":0.88,"warmthShift":0.16,"vignetteStrength":0.56,"saturationBoost":1.10}""")
                put("builtIn", true)
            }
        )
        arr.put(
            JSONObject().apply {
                put("id", "karaoke_offset_clean")
                put("name", "SyncLRC: чистый текст")
                put("version", "1.0.0")
                put("author", "Azi Studio")
                put("category", "lyrics")
                put("enabled", true)
                put("description", "Убирает служебные метки [Verse], (Official), [Припев] и позволяет задать сдвиг тайминга караоке.")
                put("configJson", """{"timingOffsetMs":0,"stripBrackets":true,"stripParensTags":true,"uppercaseActive":false,"fadeInactiveAlpha":0.34}""")
                put("builtIn", true)
            }
        )
        arr.put(
            JSONObject().apply {
                put("id", "bass_focus_eq")
                put("name", "Студийный бас-контур")
                put("version", "1.0.0")
                put("author", "Azi Studio")
                put("category", "audio")
                put("enabled", false)
                put("description", "Мягкий подъём низких частот (+2.5 дБ) и лёгкая разборчивость вокала для наушников.")
                put("configJson", """{"bassGainDb":2.5,"midGainDb":0.6,"trebleGainDb":1.0,"preampDb":-0.5}""")
                put("builtIn", true)
            }
        )
        arr.put(
            JSONObject().apply {
                put("id", "short_tracks_filter")
                put("name", "Без коротких джинглов")
                put("version", "1.0.0")
                put("author", "Azi Studio")
                put("category", "filter")
                put("enabled", false)
                put("description", "Скрывает аудиофайлы короче 35 секунд из списка песен.")
                put("configJson", """{"minDurationSec":35,"maxDurationSec":0,"excludeKeywords":["ringtone","voice note","alarm"]}""")
                put("builtIn", true)
            }
        )
        return arr.toString()
    }
}
