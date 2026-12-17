package com.example.data

import com.example.model.UserPrefs
import com.google.firebase.firestore.FirebaseFirestore
import kotlinx.coroutines.flow.Flow

class AuthenticatedPrefsStore(
    private val repository: UserPrefsRepository,
    private val userId: String
) : PrefsStore {
    constructor(db: FirebaseFirestore, userId: String) : this(UserPrefsRepository(db), userId)

    override fun observePrefs(): Flow<UserPrefs> = repository.observePrefs(userId)

    override suspend fun ensureInitialized(email: String?): Result<Unit> =
        repository.ensureInitialized(userId, email)

    override suspend fun setDarkTheme(darkTheme: Boolean): Result<Unit> =
        repository.setDarkTheme(userId, darkTheme)

    override suspend fun setAccentPalette(accentPalette: String): Result<Unit> =
        repository.setAccentPalette(userId, accentPalette)

    override suspend fun setFavorites(favoriteTrackKeys: List<String>): Result<Unit> =
        repository.setFavorites(userId, favoriteTrackKeys)

    override suspend fun savePlaybackPosition(trackKey: String, positionMs: Long): Result<Unit> =
        repository.savePlaybackPosition(userId, trackKey, positionMs)
}
