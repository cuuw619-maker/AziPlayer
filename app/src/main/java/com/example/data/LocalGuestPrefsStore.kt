package com.example.data

import android.content.Context
import com.example.model.UserPrefs
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow

class LocalGuestPrefsStore(context: Context) : PrefsStore {
    private val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val state = MutableStateFlow(readPrefs())

    private fun readPrefs(): UserPrefs {
        val darkTheme = prefs.getBoolean(KEY_DARK_THEME, true)
        val accentPalette = UserPrefs.normalizePalette(
            prefs.getString(KEY_ACCENT_PALETTE, UserPrefs.DEFAULT_ACCENT_PALETTE)
        )
        val favorites = prefs.getStringSet(KEY_FAVORITES, emptySet())
            ?.toList()
            ?.sorted()
            ?: emptyList()
        val lastTrackKey = prefs.getString(KEY_LAST_TRACK, null)
        val lastPosMs = prefs.getLong(KEY_LAST_POS, 0L).coerceAtLeast(0L)
        return UserPrefs(
            id = "guest",
            userId = "guest",
            darkTheme = darkTheme,
            accentPalette = accentPalette,
            favoriteTrackKeys = favorites,
            lastTrackKey = lastTrackKey,
            lastPositionMs = lastPosMs
        )
    }

    override fun observePrefs(): Flow<UserPrefs> = state.asStateFlow()

    override suspend fun ensureInitialized(email: String?): Result<Unit> = Result.success(Unit)

    override suspend fun setDarkTheme(darkTheme: Boolean): Result<Unit> {
        prefs.edit().putBoolean(KEY_DARK_THEME, darkTheme).apply()
        state.value = readPrefs()
        return Result.success(Unit)
    }

    override suspend fun setAccentPalette(accentPalette: String): Result<Unit> {
        val normalized = UserPrefs.normalizePalette(accentPalette)
        prefs.edit().putString(KEY_ACCENT_PALETTE, normalized).apply()
        state.value = readPrefs()
        return Result.success(Unit)
    }

    override suspend fun setFavorites(favoriteTrackKeys: List<String>): Result<Unit> {
        val bounded = favoriteTrackKeys.asSequence()
            .filter { it.isNotBlank() && it.length <= 256 }
            .distinct()
            .take(500)
            .toSet()
        prefs.edit().putStringSet(KEY_FAVORITES, bounded).apply()
        state.value = readPrefs()
        return Result.success(Unit)
    }

    override suspend fun savePlaybackPosition(trackKey: String, positionMs: Long): Result<Unit> {
        if (trackKey.isBlank()) return Result.success(Unit)
        prefs.edit()
            .putString(KEY_LAST_TRACK, trackKey.take(256))
            .putLong(KEY_LAST_POS, positionMs.coerceAtLeast(0L))
            .apply()
        state.value = readPrefs()
        return Result.success(Unit)
    }

    companion object {
        private const val PREFS_NAME = "azi_guest_prefs"
        private const val KEY_DARK_THEME = "dark_theme"
        private const val KEY_ACCENT_PALETTE = "accent_palette"
        private const val KEY_FAVORITES = "favorite_keys"
        private const val KEY_LAST_TRACK = "last_track_key"
        private const val KEY_LAST_POS = "last_position_ms"
        private const val KEY_GUEST_ACTIVE = "guest_session_active"

        fun isGuestSessionActive(context: Context): Boolean {
            return context.applicationContext
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getBoolean(KEY_GUEST_ACTIVE, false)
        }

        fun setGuestSessionActive(context: Context, active: Boolean) {
            context.applicationContext
                .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_GUEST_ACTIVE, active)
                .apply()
        }
    }
}
