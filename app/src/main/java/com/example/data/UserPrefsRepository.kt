package com.example.data

import android.content.Context
import com.example.R
import com.example.model.UserPrefs
import com.google.firebase.Firebase
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.auth
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.snapshots
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.tasks.await

class UserPrefsRepository(
    private val db: FirebaseFirestore,
    private val auth: FirebaseAuth = Firebase.auth
) {
    constructor(context: Context) : this(
        FirebaseFirestore.getInstance(
            context.applicationContext.getString(R.string.firestore_database_id)
        )
    )

    private fun requireUserId(expectedUid: String): String {
        val uid = auth.currentUser?.uid
            ?: throw IllegalStateException("User must be signed in with Google before accessing Firestore.")
        check(uid == expectedUid) { "Signed-in user changed; refusing cross-user write." }
        return uid
    }

    fun observePrefs(userId: String): Flow<UserPrefs> = flow {
        val uid = requireUserId(userId)
        val docRef = db.collection("users").document(uid)
        emitAll(
            docRef.snapshots()
                .map { snapshot ->
                    if (snapshot.exists()) {
                        val parsed = snapshot.toObject(
                            UserPrefs::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        ) ?: UserPrefs(userId = uid, darkTheme = true)
                        parsed.copy(
                            accentPalette = UserPrefs.normalizePalette(parsed.accentPalette)
                        )
                    } else {
                        UserPrefs(userId = uid, darkTheme = true)
                    }
                }
                .catch { error ->
                    val firestoreError = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (firestoreError == null && error is CancellationException) throw error
                    val exceptionToLog = firestoreError ?: (error as? Exception)
                    if (exceptionToLog != null && auth.currentUser?.uid == uid) {
                        handleFirestoreError(exceptionToLog, OperationType.GET, docRef.path)
                    }
                    throw error
                }
        )
    }

    suspend fun ensureInitialized(userId: String, email: String? = auth.currentUser?.email): Result<Unit> {
        var docPath = "users/$userId"
        return try {
            val uid = requireUserId(userId)
            val docRef = db.collection("users").document(uid)
            docPath = docRef.path
            val snapshot = docRef.get().await()
            val cleanEmail = email?.trim()?.takeIf { it.isNotEmpty() && it.length <= 320 }
            if (!snapshot.exists()) {
                val payload = hashMapOf<String, Any>(
                    "userId" to uid,
                    "darkTheme" to true,
                    "accentPalette" to UserPrefs.DEFAULT_ACCENT_PALETTE,
                    "favoriteTrackKeys" to emptyList<String>(),
                    "lastPositionMs" to 0L,
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
                if (cleanEmail != null) {
                    payload["email"] = cleanEmail
                }
                docRef.set(payload).await()
            } else if (cleanEmail != null && snapshot.getString("email") != cleanEmail) {
                docRef.update(
                    mapOf(
                        "email" to cleanEmail,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            }
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, docPath)
            Result.failure(e)
        }
    }

    suspend fun setDarkTheme(userId: String, darkTheme: Boolean): Result<Unit> {
        var docPath = "users/$userId"
        return try {
            val uid = requireUserId(userId)
            val docRef = db.collection("users").document(uid)
            docPath = docRef.path
            val snapshot = docRef.get().await()
            if (!snapshot.exists()) {
                docRef.set(
                    mapOf(
                        "userId" to uid,
                        "darkTheme" to darkTheme,
                        "accentPalette" to UserPrefs.DEFAULT_ACCENT_PALETTE,
                        "favoriteTrackKeys" to emptyList<String>(),
                        "lastPositionMs" to 0L,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            } else {
                docRef.update(
                    mapOf(
                        "darkTheme" to darkTheme,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            }
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, docPath)
            Result.failure(e)
        }
    }

    suspend fun setAccentPalette(userId: String, accentPalette: String): Result<Unit> {
        var docPath = "users/$userId"
        return try {
            val uid = requireUserId(userId)
            val normalized = UserPrefs.normalizePalette(accentPalette)
            val docRef = db.collection("users").document(uid)
            docPath = docRef.path
            val snapshot = docRef.get().await()
            if (!snapshot.exists()) {
                docRef.set(
                    mapOf(
                        "userId" to uid,
                        "darkTheme" to true,
                        "accentPalette" to normalized,
                        "favoriteTrackKeys" to emptyList<String>(),
                        "lastPositionMs" to 0L,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            } else {
                docRef.update(
                    mapOf(
                        "accentPalette" to normalized,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            }
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, docPath)
            Result.failure(e)
        }
    }

    suspend fun setFavorites(userId: String, favoriteTrackKeys: List<String>): Result<Unit> {
        var docPath = "users/$userId"
        return try {
            val uid = requireUserId(userId)
            val bounded = favoriteTrackKeys
                .asSequence()
                .filter { it.isNotBlank() && it.length <= MAX_TRACK_KEY_LEN }
                .distinct()
                .take(MAX_FAVORITES)
                .toList()
            val docRef = db.collection("users").document(uid)
            docPath = docRef.path
            val snapshot = docRef.get().await()
            if (!snapshot.exists()) {
                docRef.set(
                    mapOf(
                        "userId" to uid,
                        "darkTheme" to true,
                        "accentPalette" to UserPrefs.DEFAULT_ACCENT_PALETTE,
                        "favoriteTrackKeys" to bounded,
                        "lastPositionMs" to 0L,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            } else {
                docRef.update(
                    mapOf(
                        "favoriteTrackKeys" to bounded,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            }
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, docPath)
            Result.failure(e)
        }
    }

    suspend fun savePlaybackPosition(
        userId: String,
        trackKey: String,
        positionMs: Long
    ): Result<Unit> {
        var docPath = "users/$userId"
        return try {
            val uid = requireUserId(userId)
            require(trackKey.isNotBlank() && trackKey.length <= MAX_TRACK_KEY_LEN) {
                "Invalid track key"
            }
            val safePos = positionMs.coerceIn(0L, MAX_POSITION_MS)
            val docRef = db.collection("users").document(uid)
            docPath = docRef.path
            val snapshot = docRef.get().await()
            if (!snapshot.exists()) {
                docRef.set(
                    mapOf(
                        "userId" to uid,
                        "darkTheme" to true,
                        "accentPalette" to UserPrefs.DEFAULT_ACCENT_PALETTE,
                        "favoriteTrackKeys" to emptyList<String>(),
                        "lastTrackKey" to trackKey,
                        "lastPositionMs" to safePos,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            } else {
                docRef.update(
                    mapOf(
                        "lastTrackKey" to trackKey,
                        "lastPositionMs" to safePos,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            }
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, docPath)
            Result.failure(e)
        }
    }

    private companion object {
        const val MAX_FAVORITES = 500
        const val MAX_TRACK_KEY_LEN = 256
        const val MAX_POSITION_MS = 86_400_000L
    }
}
