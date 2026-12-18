package com.example.data

import com.example.model.BadgeCatalog
import com.example.model.ChiefAdminConfig
import com.example.model.NicknameRequest
import com.example.model.PendingProfileMediaItem
import com.example.model.ProfileBadgeGrant
import com.example.model.ProfileMediaPayload
import com.example.model.PublicProfile
import com.example.model.ShortNicknameAccessRequest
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
        var lastStep = "profile_init"
        return try {
            // Attempt profile initialization with at most one forced ID-token refresh on PERMISSION_DENIED
            var attempt = 0
            while (true) {
                attempt += 1
                try {
                    val isAdmin = ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)
                    lastStep = "profile_get"
                    val snapshot = docRef.get().await()
                    val adminBadgeRef = docRef.collection("badges").document(BadgeCatalog.BADGE_ADMIN)

                    if (!snapshot.exists()) {
                        lastStep = "profile_create"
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
                                adminBadgeRef,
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
                        val needsProfileFlags = existing != null && (
                            !existing.isAdmin ||
                                !existing.verified ||
                                !existing.shortNicknameAllowed ||
                                BadgeCatalog.BADGE_ADMIN !in existing.badges
                            )
                        if (needsProfileFlags && existing != null) {
                            lastStep = "profile_admin_update"
                            val updatedBadges = (existing.badges + BadgeCatalog.BADGE_ADMIN).distinct().take(25)
                            docRef.update(
                                mapOf(
                                    "isAdmin" to true,
                                    "verified" to true,
                                    "shortNicknameAllowed" to true,
                                    "badges" to updatedBadges,
                                    "updatedAt" to FieldValue.serverTimestamp()
                                )
                            ).await()
                        }
                        // Never overwrite an existing badges/admin doc with a fresh serverTimestamp createdAt
                        // (firestore.rules enforces incoming().createdAt == existing().createdAt on update).
                        lastStep = "badge_admin_get"
                        val badgeSnap = adminBadgeRef.get().await()
                        if (!badgeSnap.exists()) {
                            lastStep = "badge_admin_create"
                            val adminBadge = BadgeCatalog.presetOrDefault(BadgeCatalog.BADGE_ADMIN)
                            adminBadgeRef.set(
                                mapOf(
                                    "badgeId" to adminBadge.badgeId,
                                    "title" to adminBadge.title,
                                    "description" to adminBadge.description,
                                    "iconKey" to adminBadge.iconKey,
                                    "grantedByUid" to uid,
                                    "createdAt" to FieldValue.serverTimestamp()
                                )
                            ).await()
                        }
                    }

                    lastStep = "profile_reload"
                    val finalSnap = docRef.get().await()
                    val profile = finalSnap.toObject(
                        PublicProfile::class.java,
                        DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                    ) ?: PublicProfile(
                        id = uid,
                        uid = uid,
                        displayName = user.displayName ?: "Слушатель",
                        isAdmin = isAdmin,
                        verified = isAdmin,
                        shortNicknameAllowed = isAdmin
                    )
                    return Result.success(profile)
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    val fsErr = generateSequence(e) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>()
                        .firstOrNull()
                    if (attempt == 1 && fsErr?.code == FirebaseFirestoreException.Code.PERMISSION_DENIED) {
                        runCatching { user.getIdToken(true).await() }
                        continue
                    }
                    throw e
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            val op = when {
                lastStep.endsWith("get") || lastStep.endsWith("reload") -> OperationType.GET
                lastStep.endsWith("update") -> OperationType.UPDATE
                else -> OperationType.CREATE
            }
            handleFirestoreError(e, op, "${docRef.path} [$lastStep]")
            val detail = e.localizedMessage?.takeIf { it.isNotBlank() } ?: e.javaClass.simpleName
            Result.failure(Exception("[$lastStep] $detail", e))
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
                    if (auth.currentUser?.uid == uid) {
                        handleFirestoreError(fsErr ?: error, OperationType.GET, docRef.path)
                    }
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
                    emit(emptyList())
                }
        )
    }

    fun observeMyShortNickAccessRequests(uid: String): Flow<List<ShortNicknameAccessRequest>> = flow {
        requireSignedInUser()
        val query = db.collection("shortNicknameAccessRequests")
            .whereEqualTo("requesterUid", uid)
            .limit(20)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toObject(
                            ShortNicknameAccessRequest::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }.sortedByDescending { it.createdAt?.seconds ?: Long.MAX_VALUE }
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

    fun observePendingShortNickAccessForAdmin(): Flow<List<ShortNicknameAccessRequest>> = flow {
        val user = requireSignedInUser()
        if (!ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            emit(emptyList())
            return@flow
        }
        val query = db.collection("shortNicknameAccessRequests")
            .whereEqualTo("status", "pending")
            .limit(50)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toObject(
                            ShortNicknameAccessRequest::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }.sortedBy { it.createdAt?.seconds ?: Long.MAX_VALUE }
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

    fun observePendingProfileMediaForAdmin(): Flow<List<PendingProfileMediaItem>> = flow {
        val user = requireSignedInUser()
        if (!ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            emit(emptyList())
            return@flow
        }
        val query = db.collection("pendingProfileMedia")
            .whereEqualTo("status", "pending")
            .limit(50)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toPendingMediaItem()
                    }.sortedBy { it.updatedAtMs }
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

    private fun DocumentSnapshot.toPendingMediaItem(): PendingProfileMediaItem? {
        if (!exists()) return null
        return PendingProfileMediaItem(
            uid = getString("userId") ?: id,
            requesterDisplayName = getString("requesterDisplayName") ?: "Слушатель",
            hasAvatar = getBoolean("hasAvatar") == true,
            avatarBytes = getBlob("avatarBytes")?.toBytes(),
            avatarMimeType = getString("avatarMimeType"),
            hasBanner = getBoolean("hasBanner") == true,
            bannerKind = getString("bannerKind") ?: "none",
            bannerBytes = getBlob("bannerBytes")?.toBytes(),
            bannerMimeType = getString("bannerMimeType"),
            bannerWidth = (getLong("bannerWidth") ?: 0L).toInt(),
            bannerHeight = (getLong("bannerHeight") ?: 0L).toInt(),
            bannerDurationMs = (getLong("bannerDurationMs") ?: 0L).toInt(),
            updatedAtMs = getTimestamp("updatedAt")?.toDate()?.time ?: 0L
        )
    }

    suspend fun loadOwnPendingProfileMedia(uid: String): Result<PendingProfileMediaItem?> {
        val docRef = db.collection("pendingProfileMedia").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid || ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified))
            val snap = docRef.get().await()
            Result.success(snap.toPendingMediaItem())
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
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

    suspend fun uploadAvatar(
        uid: String,
        displayName: String,
        avatar: ProcessedAvatar
    ): Result<Boolean> {
        val profileRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val isChiefAdmin = ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)
            val nowMs = System.currentTimeMillis()
            val batch = db.batch()

            if (isChiefAdmin) {
                val mediaRef = db.collection("profileMedia").document(uid)
                val mediaSnap = mediaRef.get().await()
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
                return Result.success(true) // applied immediately
            }

            // Regular user: upload to moderation queue; old approved profileMedia stays untouched for others
            val pendingRef = db.collection("pendingProfileMedia").document(uid)
            val existingPending = pendingRef.get().await()
            val hasBannerPending = existingPending.exists() && existingPending.getBoolean("hasBanner") == true
            val safeDisplay = displayName.trim().ifBlank { "Слушатель" }.take(64)

            if (!existingPending.exists()) {
                batch.set(
                    pendingRef,
                    mapOf(
                        "userId" to uid,
                        "requesterDisplayName" to safeDisplay,
                        "hasAvatar" to true,
                        "avatarBytes" to Blob.fromBytes(avatar.bytes),
                        "avatarMimeType" to avatar.mimeType,
                        "hasBanner" to false,
                        "status" to "pending",
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                batch.update(
                    pendingRef,
                    mapOf(
                        "requesterDisplayName" to safeDisplay,
                        "hasAvatar" to true,
                        "avatarBytes" to Blob.fromBytes(avatar.bytes),
                        "avatarMimeType" to avatar.mimeType,
                        "status" to "pending",
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }

            val profileSnap = profileRef.get().await()
            val profileUpdates = hashMapOf<String, Any>(
                "hasPendingMedia" to true,
                "pendingMediaType" to if (hasBannerPending) "both" else "avatar",
                "updatedAt" to FieldValue.serverTimestamp()
            )
            if (profileSnap.contains("pendingMediaRejectedReason")) {
                profileUpdates["pendingMediaRejectedReason"] = FieldValue.delete()
            }
            batch.update(profileRef, profileUpdates)
            batch.commit().await()
            Result.success(false) // pending moderation
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, "pendingProfileMedia/$uid")
            Result.failure(e)
        }
    }

    suspend fun uploadBanner(
        uid: String,
        displayName: String,
        banner: ProcessedBanner
    ): Result<Boolean> {
        val profileRef = db.collection("publicProfiles").document(uid)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val isChiefAdmin = ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)
            val nowMs = System.currentTimeMillis()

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
            if (isChiefAdmin) {
                val mediaRef = db.collection("profileMedia").document(uid)
                val mediaSnap = mediaRef.get().await()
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
                return Result.success(true)
            }

            // Regular user: send to moderation queue
            val pendingRef = db.collection("pendingProfileMedia").document(uid)
            val existingPending = pendingRef.get().await()
            val hasAvatarPending = existingPending.exists() && existingPending.getBoolean("hasAvatar") == true
            val safeDisplay = displayName.trim().ifBlank { "Слушатель" }.take(64)

            if (!existingPending.exists()) {
                batch.set(
                    pendingRef,
                    mapOf(
                        "userId" to uid,
                        "requesterDisplayName" to safeDisplay,
                        "hasAvatar" to false,
                        "hasBanner" to true,
                        "bannerBytes" to Blob.fromBytes(bannerBytes),
                        "bannerKind" to bannerKind,
                        "bannerMimeType" to bannerMime,
                        "bannerWidth" to width,
                        "bannerHeight" to height,
                        "bannerDurationMs" to durationMs,
                        "status" to "pending",
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            } else {
                batch.update(
                    pendingRef,
                    mapOf(
                        "requesterDisplayName" to safeDisplay,
                        "hasBanner" to true,
                        "bannerBytes" to Blob.fromBytes(bannerBytes),
                        "bannerKind" to bannerKind,
                        "bannerMimeType" to bannerMime,
                        "bannerWidth" to width,
                        "bannerHeight" to height,
                        "bannerDurationMs" to durationMs,
                        "status" to "pending",
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }

            val profileSnap = profileRef.get().await()
            val profileUpdates = hashMapOf<String, Any>(
                "hasPendingMedia" to true,
                "pendingMediaType" to if (hasAvatarPending) "both" else "banner",
                "updatedAt" to FieldValue.serverTimestamp()
            )
            if (profileSnap.contains("pendingMediaRejectedReason")) {
                profileUpdates["pendingMediaRejectedReason"] = FieldValue.delete()
            }
            batch.update(profileRef, profileUpdates)
            batch.commit().await()
            Result.success(false)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, "pendingProfileMedia/$uid")
            Result.failure(e)
        }
    }

    suspend fun clearBanner(uid: String): Result<Unit> {
        val mediaRef = db.collection("profileMedia").document(uid)
        val pendingRef = db.collection("pendingProfileMedia").document(uid)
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
            val pendingSnap = pendingRef.get().await()
            if (pendingSnap.exists() && pendingSnap.getBoolean("hasBanner") == true) {
                if (pendingSnap.getBoolean("hasAvatar") == true) {
                    batch.update(
                        pendingRef,
                        mapOf(
                            "hasBanner" to false,
                            "bannerBytes" to FieldValue.delete(),
                            "bannerMimeType" to FieldValue.delete(),
                            "bannerKind" to "none",
                            "updatedAt" to FieldValue.serverTimestamp()
                        )
                    )
                    batch.update(
                        profileRef,
                        mapOf(
                            "hasPendingMedia" to true,
                            "pendingMediaType" to "avatar",
                            "updatedAt" to FieldValue.serverTimestamp()
                        )
                    )
                } else {
                    batch.delete(pendingRef)
                    batch.update(
                        profileRef,
                        mapOf(
                            "hasPendingMedia" to false,
                            "pendingMediaType" to "none",
                            "updatedAt" to FieldValue.serverTimestamp()
                        )
                    )
                }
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

    suspend fun approvePendingProfileMedia(adminUser: FirebaseUser, targetUid: String): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может одобрять медиа."))
        }
        val pendingRef = db.collection("pendingProfileMedia").document(targetUid)
        val mediaRef = db.collection("profileMedia").document(targetUid)
        val profileRef = db.collection("publicProfiles").document(targetUid)

        return try {
            val pendingSnap = pendingRef.get().await()
            if (!pendingSnap.exists()) error("Заявка на медиа уже обработана.")
            val mediaSnap = mediaRef.get().await()
            val profileSnap = profileRef.get().await()
            val hasAvatar = pendingSnap.getBoolean("hasAvatar") == true && pendingSnap.getBlob("avatarBytes") != null
            val hasBanner = pendingSnap.getBoolean("hasBanner") == true && pendingSnap.getBlob("bannerBytes") != null
            val nowMs = System.currentTimeMillis()

            val batch = db.batch()
            if (!mediaSnap.exists()) {
                val initMap = hashMapOf<String, Any>(
                    "userId" to targetUid,
                    "bannerKind" to if (hasBanner) (pendingSnap.getString("bannerKind") ?: "none") else "none",
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
                if (hasAvatar) {
                    initMap["avatarBytes"] = pendingSnap.getBlob("avatarBytes")!!
                    pendingSnap.getString("avatarMimeType")?.let { initMap["avatarMimeType"] = it }
                }
                if (hasBanner) {
                    initMap["bannerBytes"] = pendingSnap.getBlob("bannerBytes")!!
                    pendingSnap.getString("bannerMimeType")?.let { initMap["bannerMimeType"] = it }
                    initMap["bannerWidth"] = (pendingSnap.getLong("bannerWidth") ?: 0L).toInt()
                    initMap["bannerHeight"] = (pendingSnap.getLong("bannerHeight") ?: 0L).toInt()
                    initMap["bannerDurationMs"] = (pendingSnap.getLong("bannerDurationMs") ?: 0L).toInt()
                }
                batch.set(mediaRef, initMap)
            } else {
                val updMap = hashMapOf<String, Any>(
                    "updatedAt" to FieldValue.serverTimestamp()
                )
                if (hasAvatar) {
                    updMap["avatarBytes"] = pendingSnap.getBlob("avatarBytes")!!
                    pendingSnap.getString("avatarMimeType")?.let { updMap["avatarMimeType"] = it }
                }
                if (hasBanner) {
                    updMap["bannerBytes"] = pendingSnap.getBlob("bannerBytes")!!
                    updMap["bannerKind"] = pendingSnap.getString("bannerKind") ?: "image"
                    pendingSnap.getString("bannerMimeType")?.let { updMap["bannerMimeType"] = it }
                    updMap["bannerWidth"] = (pendingSnap.getLong("bannerWidth") ?: 0L).toInt()
                    updMap["bannerHeight"] = (pendingSnap.getLong("bannerHeight") ?: 0L).toInt()
                    updMap["bannerDurationMs"] = (pendingSnap.getLong("bannerDurationMs") ?: 0L).toInt()
                }
                batch.update(mediaRef, updMap)
            }

            val profileUpdate = hashMapOf<String, Any>(
                "hasPendingMedia" to false,
                "pendingMediaType" to "none",
                "updatedAt" to FieldValue.serverTimestamp()
            )
            if (profileSnap.contains("pendingMediaRejectedReason")) {
                profileUpdate["pendingMediaRejectedReason"] = FieldValue.delete()
            }
            if (hasAvatar) {
                profileUpdate["avatarUpdatedAt"] = nowMs
            }
            if (hasBanner) {
                profileUpdate["bannerKind"] = pendingSnap.getString("bannerKind") ?: "image"
                profileUpdate["bannerUpdatedAt"] = nowMs
                pendingSnap.getString("bannerMimeType")?.let { profileUpdate["bannerMimeType"] = it }
            }
            batch.update(profileRef, profileUpdate)
            batch.delete(pendingRef)
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, mediaRef.path)
            Result.failure(e)
        }
    }

    suspend fun rejectPendingProfileMedia(
        adminUser: FirebaseUser,
        targetUid: String,
        reasonRaw: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может отклонять медиа."))
        }
        val cleanReason = reasonRaw.trim().take(300)
        if (cleanReason.length < 3) {
            return Result.failure(IllegalArgumentException("Укажите причину отклонения (от 3 символов)."))
        }
        val pendingRef = db.collection("pendingProfileMedia").document(targetUid)
        val profileRef = db.collection("publicProfiles").document(targetUid)
        return try {
            val batch = db.batch()
            batch.update(
                profileRef,
                mapOf(
                    "hasPendingMedia" to false,
                    "pendingMediaType" to "none",
                    "pendingMediaRejectedReason" to cleanReason,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.delete(pendingRef)
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, profileRef.path)
            Result.failure(e)
        }
    }

    suspend fun submitShortNicknameAccessRequest(
        user: FirebaseUser,
        displayName: String,
        reasonRaw: String
    ): Result<Unit> {
        val cleanReason = reasonRaw.trim().take(300)
        if (cleanReason.length < 3) {
            return Result.failure(IllegalArgumentException("Опишите причину запроса доступа к коротким никнеймам (от 3 символов)."))
        }
        return try {
            val profileSnap = db.collection("publicProfiles").document(user.uid).get().await()
            val profile = profileSnap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            )
            if (profile?.shortNicknameAllowed == true || profile?.isAdmin == true) {
                return Result.failure(IllegalStateException("Доступ к коротким никнеймам (3+ символов) уже открыт."))
            }
            val ref = db.collection("shortNicknameAccessRequests").document()
            ref.set(
                mapOf(
                    "requesterUid" to user.uid,
                    "requesterDisplayName" to displayName.trim().ifBlank { "Слушатель" }.take(64),
                    "reason" to cleanReason,
                    "status" to "pending",
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, "shortNicknameAccessRequests")
            Result.failure(e)
        }
    }

    suspend fun cancelShortNickAccessRequest(uid: String, requestId: String): Result<Unit> {
        val ref = db.collection("shortNicknameAccessRequests").document(requestId)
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
            Result.failure(e)
        }
    }

    suspend fun approveShortNickAccessRequest(adminUser: FirebaseUser, requestId: String): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может одобрять доступ."))
        }
        val reqRef = db.collection("shortNicknameAccessRequests").document(requestId)
        return try {
            val snap = reqRef.get().await()
            val req = snap.toObject(
                ShortNicknameAccessRequest::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Заявка не найдена.")
            if (req.status != "pending") error("Заявка уже обработана.")

            val profileRef = db.collection("publicProfiles").document(req.requesterUid)
            val batch = db.batch()
            batch.update(
                profileRef,
                mapOf(
                    "shortNicknameAllowed" to true,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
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

    suspend fun rejectShortNickAccessRequest(
        adminUser: FirebaseUser,
        requestId: String,
        reasonRaw: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может отклонять заявки."))
        }
        val cleanReason = reasonRaw.trim().take(300)
        if (cleanReason.length < 3) {
            return Result.failure(IllegalArgumentException("Укажите причину отказа (от 3 символов)."))
        }
        val reqRef = db.collection("shortNicknameAccessRequests").document(requestId)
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

    suspend fun submitNicknameRequest(
        user: FirebaseUser,
        requesterDisplayName: String,
        nicknameRaw: String,
        kind: String,
        reasonRaw: String?
    ): Result<Unit> {
        val nickname = nicknameRaw.trim().removePrefix("@")
        val safeKind = if (kind == "extra") "extra" else "primary"
        val cleanReason = reasonRaw?.trim().orEmpty()
        if (safeKind == "extra" && cleanReason.length < 3) {
            return Result.failure(
                IllegalArgumentException("Для дополнительного никнейма обязательно укажите причину заявки.")
            )
        }
        val lower = nickname.lowercase()

        return try {
            val profileSnap = db.collection("publicProfiles").document(user.uid).get().await()
            val profile = profileSnap.toObject(
                PublicProfile::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            )
            val isAdmin = ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified) ||
                profile?.isAdmin == true
            val shortAllowed = profile?.shortNicknameAllowed == true || isAdmin

            val validationError = ChiefAdminConfig.validateNicknameForUser(
                nickname = nickname,
                isChiefAdmin = isAdmin,
                shortNicknameAllowed = shortAllowed
            )
            if (validationError != null) {
                return Result.failure(IllegalArgumentException(validationError))
            }

            if (safeKind == "extra" && !isAdmin &&
                (profile?.extraNicknames?.size ?: 0) >= ChiefAdminConfig.MAX_EXTRA_NICKNAMES_REGULAR
            ) {
                return Result.failure(
                    IllegalStateException("Достигнут лимит: максимум ${ChiefAdminConfig.MAX_EXTRA_NICKNAMES_REGULAR} дополнительных никнеймов.")
                )
            }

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
        val validationError = ChiefAdminConfig.validateNicknameForUser(
            nickname = nickname,
            isChiefAdmin = true,
            shortNicknameAllowed = true
        )
        if (validationError != null) {
            return Result.failure(IllegalArgumentException(validationError))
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
            if (req.status != "pending") error("Заявка уже обработана.")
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

            if (req.kind == "extra" && !targetProfile.isAdmin &&
                targetProfile.extraNicknames.size >= ChiefAdminConfig.MAX_EXTRA_NICKNAMES_REGULAR
            ) {
                error("У пользователя уже ${ChiefAdminConfig.MAX_EXTRA_NICKNAMES_REGULAR} дополнительных никнеймов.")
            }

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
                val maxExtras = if (targetProfile.isAdmin) 500 else ChiefAdminConfig.MAX_EXTRA_NICKNAMES_REGULAR
                val extras = (targetProfile.extraNicknames + req.requestedNickname).distinct().take(maxExtras)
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

    suspend fun setUserVerified(
        adminUser: FirebaseUser,
        targetUid: String,
        verified: Boolean
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может управлять галочкой верификации."))
        }
        val profileRef = db.collection("publicProfiles").document(targetUid)
        return try {
            profileRef.update(
                mapOf(
                    "verified" to verified,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, profileRef.path)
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
