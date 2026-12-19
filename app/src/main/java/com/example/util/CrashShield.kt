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
        val raw = ctx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_PERSISTED_PLUGINS, null)
            ?.takeIf { it.isNotBlank() }
            ?: return "[]"
        return runCatching {
            val arr = JSONArray(raw)
            val filtered = JSONArray()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (!obj.optBoolean("builtIn", false)) {
                    filtered.put(obj)
                }
            }
            filtered.toString()
        }.getOrDefault("[]")
    }

    fun defaultFallbackPluginsJson(): String = "[]"
}
