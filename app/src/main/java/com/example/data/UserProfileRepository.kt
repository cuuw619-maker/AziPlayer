package com.example.data

import com.example.model.BadgeCatalog
import com.example.model.ChiefAdminConfig
import com.example.model.NicknameRequest
import com.example.model.ProfileBadgeGrant
import com.example.model.ProfileMediaPayload
import com.example.model.PublicProfile
import com.google.firebase.Firebase
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.auth.auth
import com.google.firebase.firestore.Blob
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldPath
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

class UserProfileRepository(
    private val db: FirebaseFirestore,
    private val auth: FirebaseAuth = Firebase.auth
) {

    private fun requireSignedInUser(): FirebaseUser {
        return auth.currentUser
            ?: throw IllegalStateException("Требуется авторизация через Google.")
    }

    fun isCurrentUserChiefAdmin(): Boolean {
        val user = auth.currentUser ?: return false
        return ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)
    }

    suspend fun ensureProfileInitialized(user: FirebaseUser): Result<PublicProfile> {
        val uid = user.uid
        val docRef = db.collection("publicProfiles").document(uid)
        return try {
            val isAdmin = ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)
            val snapshot = docRef.get().await()
            if (!snapshot.exists()) {
                val initialName = user.displayName
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
                    ?: user.email?.substringBefore('@')?.takeIf { it.isNotEmpty() }
                    ?: "Слушатель"
                val batch = db.batch()
                batch.set(
                    docRef,
                    PublicProfile.buildInitialCreateMap(
                        uid = uid,
                        displayName = initialName,
                        isChiefAdmin = isAdmin
                    )
                )
                if (isAdmin) {
                    val adminBadge = BadgeCatalog.presetOrDefault(BadgeCatalog.BADGE_ADMIN)
                    batch.set(
                        docRef.collection("badges").document(adminBadge.badgeId),
                        mapOf(
                            "badgeId" to adminBadge.badgeId,
                            "title" to adminBadge.title,
                            "description" to adminBadge.description,
                            "iconKey" to adminBadge.iconKey,
                            "grantedByUid" to uid,
                            "createdAt" to FieldValue.serverTimestamp()
                        )
                    )
                }
                batch.commit().await()
            } else if (isAdmin) {
                val existing = snapshot.toObject(
                    PublicProfile::class.java,
                    DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                )
                if (existing != null && (!existing.isAdmin || BadgeCatalog.BADGE_ADMIN !in existing.badges)) {
                    val updatedBadges = (existing.badges + BadgeCatalog.BADGE_ADMIN).distinct().take(25)
                    val batch = db.batch()
                    batch.update(
                        docRef,
                        mapOf(
                            "isAdmin" to true,
                            "badges" to updatedBadges,
                            "updatedAt" to FieldValue.serverTimestamp()
                        )
                    )
                    val adminBadge = BadgeCatalog.presetOrDefault(BadgeCatalog.BADGE_ADMIN)
                    batch.set(
                        docRef.collection("badges").document(adminBadge.badgeId),
                        mapOf(
                            "badgeId" to adminBadge.badgeId,
                            "title" to adminBadge.title,
                            "description" to adminBadge.description,
                            "iconKey" to adminBadge.iconKey,
                            "grantedByUid" to uid,
                            "createdAt" to FieldValue.serverTimestamp()
                        )
                    )
                    batch.commit().await()
                }
            }

            val finalSnap = docRef.get().await()
            val profile = finalSnap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: PublicProfile(id = uid, uid = uid, displayName = user.displayName ?: "Слушатель", isAdmin = isAdmin)
            Result.success(profile)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, docRef.path)
            Result.failure(e)
        }
    }

    fun observePublicProfile(uid: String): Flow<PublicProfile?> = flow {
        requireSignedInUser()
        val docRef = db.collection("publicProfiles").document(uid)
        emitAll(
            docRef.snapshots()
                .map { snap ->
                    if (snap.exists()) {
                        snap.toObject(
                            PublicProfile::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    } else {
                        null
                    }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    handleFirestoreError(fsErr ?: error, OperationType.GET, docRef.path)
                    throw error
                }
        )
    }

    fun observeProfileBadges(uid: String): Flow<List<ProfileBadgeGrant>> = flow {
        requireSignedInUser()
        val colRef = db.collection("publicProfiles").document(uid).collection("badges")
        emitAll(
            colRef.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toObject(
                            ProfileBadgeGrant::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    fun observeMyNicknameRequests(uid: String): Flow<List<NicknameRequest>> = flow {
        requireSignedInUser()
        val query = db.collection("nicknameRequests")
            .whereEqualTo("requesterUid", uid)
            .limit(30)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toObject(
                            NicknameRequest::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }.sortedByDescending { it.createdAt?.seconds ?: Long.MAX_VALUE }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    handleFirestoreError(fsErr ?: error, OperationType.LIST, "nicknameRequests")
                    emit(emptyList())
                }
        )
    }

    fun observePendingRequestsForAdmin(): Flow<List<NicknameRequest>> = flow {
        val user = requireSignedInUser()
        if (!ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            emit(emptyList())
            return@flow
        }
        val query = db.collection("nicknameRequests")
            .whereEqualTo("status", "pending")
            .limit(50)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toObject(
                            NicknameRequest::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }.sortedBy { it.createdAt?.seconds ?: Long.MAX_VALUE }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    handleFirestoreError(fsErr ?: error, OperationType.LIST, "nicknameRequests")
                    emit(emptyList())
                }
        )
    }

    suspend fun loadProfileMedia(uid: String): Result<ProfileMediaPayload?> {
        val docRef = db.collection("profileMedia").document(uid)
        return try {
            requireSignedInUser()
            val snap = docRef.get().await()
            if (!snap.exists()) return Result.success(null)
            val payload = ProfileMediaPayload(
                uid = uid,
                avatarBytes = snap.getBlob("avatarBytes")?.toBytes(),
                avatarMimeType = snap.getString("avatarMimeType"),
                bannerBytes = snap.getBlob("bannerBytes")?.toBytes(),
                bannerKind = snap.getString("bannerKind") ?: "none",
                bannerMimeType = snap.getString("bannerMimeType"),
                bannerWidth = (snap.getLong("bannerWidth") ?: 0L).toInt(),
                bannerHeight = (snap.getLong("bannerHeight") ?: 0L).toInt(),
                bannerDurationMs = (snap.getLong("bannerDurationMs") ?: 0L).toInt()
            )
            Result.success(payload)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.GET, docRef.path)
            Result.failure(e)
        }
    }

    suspend fun getPublicProfileWithMedia(uid: String): Result<Triple<PublicProfile?, List<ProfileBadgeGrant>, ProfileMediaPayload?>> {
        return try {
            requireSignedInUser()
            val profileSnap = db.collection("publicProfiles").document(uid).get().await()
            val profile = if (profileSnap.exists()) {
                profileSnap.toObject(
                    PublicProfile::class.java,
                    DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                )
            } else null

            val badges = if (profile != null) {
                db.collection("publicProfiles").document(uid).collection("badges")
                    .get().await()
                    .documents.mapNotNull {
                        it.toObject(
                            ProfileBadgeGrant::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }
            } else emptyList()

            val media = loadProfileMedia(uid).getOrNull()
            Result.success(Triple(profile, badges, media))
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.GET, "publicProfiles/$uid")
            Result.failure(e)
        }
    }

    suspend fun searchUsers(rawQuery: String): Result<List<PublicProfile>> {
        return try {
            requireSignedInUser()
            val cleaned = rawQuery.trim().removePrefix("@").lowercase()
            val results = LinkedHashMap<String, PublicProfile>()

            if (cleaned.isEmpty()) {
                val directorySnap = db.collection("publicProfiles")
                    .limit(20)
                    .get()
                    .await()
                for (doc in directorySnap.documents) {
                    val p = doc.toObject(
                        PublicProfile::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                    ) ?: continue
                    results[p.uid] = p
                }
                return Result.success(results.values.toList())
            }

            // 1. Exact/array-contains match on primary & confirmed additional nicknames (single-field index)
            val exactArraySnap = db.collection("publicProfiles")
                .whereArrayContains("searchableNicknames", cleaned)
                .limit(20)
                .get()
                .await()
            for (doc in exactArraySnap.documents) {
                val p = doc.toObject(
                    PublicProfile::class.java,
                    DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                ) ?: continue
                results[p.uid] = p
            }

            // 2. Prefix lookup on /usernames registry (single-field documentId index)
            val prefixClaimsSnap = db.collection("usernames")
                .orderBy(FieldPath.documentId())
                .startAt(cleaned)
                .endAt(cleaned + "\uf8ff")
                .limit(20)
                .get()
                .await()
            val uidsFromClaims = prefixClaimsSnap.documents
                .mapNotNull { it.getString("uid") }
                .distinct()
                .filter { it !in results }
                .take(15)
            for (targetUid in uidsFromClaims) {
                val profSnap = db.collection("publicProfiles").document(targetUid).get().await()
                val p = profSnap.toObject(
                    PublicProfile::class.java,
                    DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                ) ?: continue
                results[p.uid] = p
            }

            // 3. Fallback prefix match on display name from bounded directory snapshot
            if (results.size < 20) {
                val fallbackSnap = db.collection("publicProfiles")
                    .limit(30)
                    .get()
                    .await()
                for (doc in fallbackSnap.documents) {
                    val p = doc.toObject(
                        PublicProfile::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                    ) ?: continue
                    val matchesDisplay = p.displayName.contains(cleaned, ignoreCase = true)
                    val matchesNick = p.searchableNicknames.any { it.contains(cleaned) }
                    if (matchesDisplay || matchesNick) {
                        results[p.uid] = p
                    }
                }
            }

            Result.success(results.values.toList())
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.LIST, "publicProfiles")
            Result.failure(e)
        }
    }

    suspend fun updateDisplayNameAndBio(
        uid: String,
        displayName: String,
        bio: String
    ): Result<Unit> {
        val docRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val safeName = displayName.trim().take(64)
            require(safeName.isNotEmpty()) { "Имя профиля не может быть пустым." }
            val safeBio = bio.trim().take(240)
            docRef.update(
                mapOf(
                    "displayName" to safeName,
                    "bio" to safeBio,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, docRef.path)
            Result.failure(e)
        }
    }

    suspend fun uploadAvatar(uid: String, avatar: ProcessedAvatar): Result<Long> {
        val mediaRef = db.collection("profileMedia").document(uid)
        val profileRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val nowMs = System.currentTimeMillis()
            val mediaSnap = mediaRef.get().await()
            val batch = db.batch()
            if (!mediaSnap.exists()) {
                batch.set(
                    mediaRef,
                    mapOf(
                        "userId" to uid,
                        "avatarBytes" to Blob.fromBytes(avatar.bytes),
                        "avatarMimeType" to avatar.mimeType,
                        "bannerKind" to "none",
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                batch.update(
                    mediaRef,
                    mapOf(
                        "avatarBytes" to Blob.fromBytes(avatar.bytes),
                        "avatarMimeType" to avatar.mimeType,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.update(
                profileRef,
                mapOf(
                    "avatarUpdatedAt" to nowMs,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(nowMs)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, mediaRef.path)
            Result.failure(e)
        }
    }

    suspend fun uploadBanner(uid: String, banner: ProcessedBanner): Result<Long> {
        val mediaRef = db.collection("profileMedia").document(uid)
        val profileRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val nowMs = System.currentTimeMillis()
            val mediaSnap = mediaRef.get().await()

            val bannerBytes: ByteArray
            val bannerKind: String
            val bannerMime: String
            val width: Int
            val height: Int
            val durationMs: Int

            when (banner) {
                is ProcessedBanner.Photo -> {
                    bannerBytes = banner.bytes
                    bannerKind = "image"
                    bannerMime = banner.mimeType
                    width = banner.width
                    height = banner.height
                    durationMs = 0
                }
                is ProcessedBanner.VideoLoop -> {
                    bannerBytes = banner.bytes
                    bannerKind = "video"
                    bannerMime = banner.mimeType
                    width = banner.width
                    height = banner.height
                    durationMs = banner.durationMs
                }
            }

            val batch = db.batch()
            if (!mediaSnap.exists()) {
                batch.set(
                    mediaRef,
                    mapOf(
                        "userId" to uid,
                        "bannerBytes" to Blob.fromBytes(bannerBytes),
                        "bannerKind" to bannerKind,
                        "bannerMimeType" to bannerMime,
                        "bannerWidth" to width,
                        "bannerHeight" to height,
                        "bannerDurationMs" to durationMs,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                batch.update(
                    mediaRef,
                    mapOf(
                        "bannerBytes" to Blob.fromBytes(bannerBytes),
                        "bannerKind" to bannerKind,
                        "bannerMimeType" to bannerMime,
                        "bannerWidth" to width,
                        "bannerHeight" to height,
                        "bannerDurationMs" to durationMs,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.update(
                profileRef,
                mapOf(
                    "bannerKind" to bannerKind,
                    "bannerUpdatedAt" to nowMs,
                    "bannerMimeType" to bannerMime,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(nowMs)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, mediaRef.path)
            Result.failure(e)
        }
    }

    suspend fun clearBanner(uid: String): Result<Unit> {
        val mediaRef = db.collection("profileMedia").document(uid)
        val profileRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val batch = db.batch()
            val mediaSnap = mediaRef.get().await()
            if (mediaSnap.exists()) {
                batch.update(
                    mediaRef,
                    mapOf(
                        "bannerBytes" to FieldValue.delete(),
                        "bannerMimeType" to FieldValue.delete(),
                        "bannerKind" to "none",
                        "bannerWidth" to 0,
                        "bannerHeight" to 0,
                        "bannerDurationMs" to 0,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.update(
                profileRef,
                mapOf(
                    "bannerKind" to "none",
                    "bannerMimeType" to FieldValue.delete(),
                    "bannerUpdatedAt" to System.currentTimeMillis(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, profileRef.path)
            Result.failure(e)
        }
    }

    suspend fun submitNicknameRequest(
        user: FirebaseUser,
        requesterDisplayName: String,
        nicknameRaw: String,
        kind: String,
        reasonRaw: String?
    ): Result<Unit> {
        val nickname = nicknameRaw.trim().removePrefix("@")
        if (!ChiefAdminConfig.isValidNickname(nickname)) {
            return Result.failure(
                IllegalArgumentException("Никнейм должен содержать от 4 до 24 латинских букв, цифр или _.")
            )
        }
        val safeKind = if (kind == "extra") "extra" else "primary"
        val cleanReason = reasonRaw?.trim().orEmpty()
        if (safeKind == "extra" && cleanReason.length < 3) {
            return Result.failure(
                IllegalArgumentException("Для дополнительного никнейма обязательно укажите причину заявки.")
            )
        }
        val lower = nickname.lowercase()

        return try {
            val claimSnap = db.collection("usernames").document(lower).get().await()
            if (claimSnap.exists()) {
                return Result.failure(IllegalStateException("Никнейм @$nickname уже занят."))
            }
            val reqRef = db.collection("nicknameRequests").document()
            val payload = hashMapOf<String, Any>(
                "requesterUid" to user.uid,
                "requesterDisplayName" to requesterDisplayName.trim().ifBlank { "Слушатель" }.take(64),
                "requestedNickname" to nickname,
                "requestedNicknameLower" to lower,
                "kind" to safeKind,
                "status" to "pending",
                "createdAt" to FieldValue.serverTimestamp(),
                "updatedAt" to FieldValue.serverTimestamp()
            )
            if (cleanReason.isNotEmpty()) {
                payload["requestReason"] = cleanReason.take(300)
            }
            reqRef.set(payload).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, "nicknameRequests")
            Result.failure(e)
        }
    }

    suspend fun cancelNicknameRequest(uid: String, requestId: String): Result<Unit> {
        val ref = db.collection("nicknameRequests").document(requestId)
        return try {
            requireSignedInUser()
            val snap = ref.get().await()
            if (snap.exists() && snap.getString("requesterUid") == uid) {
                ref.delete().await()
            }
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.DELETE, ref.path)
            Result.failure(e)
        }
    }

    suspend fun claimAdminOwnNickname(
        adminUser: FirebaseUser,
        nicknameRaw: String,
        kind: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может напрямую закреплять никнеймы."))
        }
        val nickname = nicknameRaw.trim().removePrefix("@")
        if (!ChiefAdminConfig.isValidNickname(nickname)) {
            return Result.failure(IllegalArgumentException("Допустимы 4–24 символа: латиница, цифры, _."))
        }
        val lower = nickname.lowercase()
        val safeKind = if (kind == "extra") "extra" else "primary"
        val profileRef = db.collection("publicProfiles").document(adminUser.uid)
        val claimRef = db.collection("usernames").document(lower)

        return try {
            if (claimRef.get().await().exists()) {
                return Result.failure(IllegalStateException("Никнейм @$nickname уже занят."))
            }
            val profileSnap = profileRef.get().await()
            val currentProfile = profileSnap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Профиль администратора ещё не инициализирован.")

            val batch = db.batch()
            batch.set(
                claimRef,
                mapOf(
                    "uid" to adminUser.uid,
                    "nickname" to nickname,
                    "kind" to safeKind,
                    "approvedByUid" to adminUser.uid,
                    "isActive" to true,
                    "createdAt" to FieldValue.serverTimestamp()
                )
            )
            if (safeKind == "primary") {
                val searchable = (listOf(lower) + currentProfile.extraNicknames.map { it.lowercase() }).distinct()
                batch.update(
                    profileRef,
                    mapOf(
                        "primaryNickname" to nickname,
                        "primaryNicknameLower" to lower,
                        "searchableNicknames" to searchable,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                val updatedExtras = (currentProfile.extraNicknames + nickname).distinct().take(500)
                val searchable = (listOfNotNull(currentProfile.primaryNicknameLower) + updatedExtras.map { it.lowercase() }).distinct()
                batch.update(
                    profileRef,
                    mapOf(
                        "extraNicknames" to updatedExtras,
                        "searchableNicknames" to searchable,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, claimRef.path)
            Result.failure(e)
        }
    }

    suspend fun approveNicknameRequest(adminUser: FirebaseUser, requestId: String): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может одобрять заявки."))
        }
        val reqRef = db.collection("nicknameRequests").document(requestId)
        return try {
            val reqSnap = reqRef.get().await()
            val req = reqSnap.toObject(
                NicknameRequest::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Заявка не найдена.")
            if (req.status != "pending") {
                error("Заявка уже обработана.")
            }
            val claimRef = db.collection("usernames").document(req.requestedNicknameLower)
            if (claimRef.get().await().exists()) {
                error("Никнейм @${req.requestedNickname} уже занят другим пользователем.")
            }
            val profileRef = db.collection("publicProfiles").document(req.requesterUid)
            val profileSnap = profileRef.get().await()
            val targetProfile = profileSnap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Профиль пользователя не найден.")

            val batch = db.batch()
            batch.set(
                claimRef,
                mapOf(
                    "uid" to req.requesterUid,
                    "nickname" to req.requestedNickname,
                    "kind" to req.kind,
                    "approvedByUid" to adminUser.uid,
                    "isActive" to true,
                    "createdAt" to FieldValue.serverTimestamp()
                )
            )
            if (req.kind == "primary") {
                val searchable = (listOf(req.requestedNicknameLower) + targetProfile.extraNicknames.map { it.lowercase() }).distinct()
                batch.update(
                    profileRef,
                    mapOf(
                        "primaryNickname" to req.requestedNickname,
                        "primaryNicknameLower" to req.requestedNicknameLower,
                        "searchableNicknames" to searchable,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                val extras = (targetProfile.extraNicknames + req.requestedNickname).distinct().take(500)
                val searchable = (listOfNotNull(targetProfile.primaryNicknameLower) + extras.map { it.lowercase() }).distinct()
                batch.update(
                    profileRef,
                    mapOf(
                        "extraNicknames" to extras,
                        "searchableNicknames" to searchable,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.update(
                reqRef,
                mapOf(
                    "status" to "approved",
                    "reviewedByUid" to adminUser.uid,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, reqRef.path)
            Result.failure(e)
        }
    }

    suspend fun rejectNicknameRequest(
        adminUser: FirebaseUser,
        requestId: String,
        rejectionReason: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может отклонять заявки."))
        }
        val cleanReason = rejectionReason.trim().take(300)
        if (cleanReason.length < 3) {
            return Result.failure(IllegalArgumentException("Укажите причину отказа (минимум 3 символа)."))
        }
        val reqRef = db.collection("nicknameRequests").document(requestId)
        return try {
            reqRef.update(
                mapOf(
                    "status" to "rejected",
                    "rejectionReason" to cleanReason,
                    "reviewedByUid" to adminUser.uid,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, reqRef.path)
            Result.failure(e)
        }
    }

    suspend fun grantBadge(
        adminUser: FirebaseUser,
        targetUid: String,
        badgeIdRaw: String,
        titleRaw: String?,
        descriptionRaw: String?,
        iconKeyRaw: String?
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может выдавать значки."))
        }
        val badgeId = badgeIdRaw.trim().lowercase().replace(Regex("[^a-z0-9_\\-]"), "_").take(48)
        if (badgeId.isBlank()) {
            return Result.failure(IllegalArgumentException("Некорректный идентификатор значка."))
        }
        val profileRef = db.collection("publicProfiles").document(targetUid)
        return try {
            val snap = profileRef.get().await()
            val profile = snap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Профиль не найден.")

            val meta = BadgeCatalog.presetOrDefault(
                badgeId = badgeId,
                customTitle = titleRaw?.trim()?.take(64),
                customDesc = descriptionRaw?.trim()?.take(200),
                customIcon = iconKeyRaw?.trim()?.take(40)
            )
            val updatedBadges = (profile.badges + badgeId).distinct().take(25)
            val batch = db.batch()
            batch.update(
                profileRef,
                mapOf(
                    "badges" to updatedBadges,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.set(
                profileRef.collection("badges").document(badgeId),
                mapOf(
                    "badgeId" to badgeId,
                    "title" to meta.title,
                    "description" to meta.description,
                    "iconKey" to meta.iconKey,
                    "grantedByUid" to adminUser.uid,
                    "createdAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, profileRef.path)
            Result.failure(e)
        }
    }

    suspend fun revokeBadge(
        adminUser: FirebaseUser,
        targetUid: String,
        badgeId: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может отзывать значки."))
        }
        val profileRef = db.collection("publicProfiles").document(targetUid)
        return try {
            val snap = profileRef.get().await()
            val profile = snap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Профиль не найден.")
            val updatedBadges = profile.badges.filterNot { it == badgeId }
            val batch = db.batch()
            batch.update(
                profileRef,
                mapOf(
                    "badges" to updatedBadges,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.delete(profileRef.collection("badges").document(badgeId))
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, profileRef.path)
            Result.failure(e)
        }
    }

    /**
     * Records one genuine full track listen (>=95% without forward scrub).
     * Returns the newly unlocked badge ID ("listener_100") if this increment crossed 100.
     */
    suspend fun recordFullListen(uid: String): Result<String?> {
        val profileRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val snap = profileRef.get().await()
            val profile = snap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: return Result.success(null)

            val nextCount = profile.fullListensCount + 1L
            val shouldUnlock100 = nextCount >= 100L && BadgeCatalog.BADGE_LISTENER_100 !in profile.badges
            val batch = db.batch()
            if (shouldUnlock100) {
                val updatedBadges = (profile.badges + BadgeCatalog.BADGE_LISTENER_100).distinct().take(25)
                batch.update(
                    profileRef,
                    mapOf(
                        "fullListensCount" to nextCount,
                        "badges" to updatedBadges,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
                val badgeMeta = BadgeCatalog.presetOrDefault(BadgeCatalog.BADGE_LISTENER_100)
                batch.set(
                    profileRef.collection("badges").document(badgeMeta.badgeId),
                    mapOf(
                        "badgeId" to badgeMeta.badgeId,
                        "title" to badgeMeta.title,
                        "description" to badgeMeta.description,
                        "iconKey" to badgeMeta.iconKey,
                        "grantedByUid" to uid,
                        "createdAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                batch.update(
                    profileRef,
                    mapOf(
                        "fullListensCount" to nextCount,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.commit().await()
            Result.success(if (shouldUnlock100) BadgeCatalog.BADGE_LISTENER_100 else null)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, profileRef.path)
            Result.failure(e)
        }
    }
}
