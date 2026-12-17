package com.example.data

import com.example.model.UserPrefs
import kotlinx.coroutines.flow.Flow

interface PrefsStore {
    fun observePrefs(): Flow<UserPrefs>
    suspend fun ensureInitialized(email: String? = null): Result<Unit>
    suspend fun setDarkTheme(darkTheme: Boolean): Result<Unit>
    suspend fun setAccentPalette(accentPalette: String): Result<Unit>
    suspend fun setFavorites(favoriteTrackKeys: List<String>): Result<Unit>
    suspend fun savePlaybackPosition(trackKey: String, positionMs: Long): Result<Unit>
}
