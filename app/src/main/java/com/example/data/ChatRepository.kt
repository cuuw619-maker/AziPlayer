package com.example.data

import android.content.Context
import android.util.Base64
import com.example.model.ChatConversationRecord
import com.example.model.ChatRequestRecord
import com.example.model.ChiefAdminConfig
import com.example.model.CustomEmojiRecord
import com.example.model.DecryptedCallFrame
import com.example.model.EncryptedChatMessageRecord
import com.example.model.MessageReportRecord
import com.example.model.PublicProfile
import com.example.model.VoiceCallRecord
import com.example.rust.AziNativeCore
import com.google.firebase.Firebase
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.auth.auth
import com.google.firebase.firestore.Blob
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.FirebaseFirestoreException
import com.google.firebase.firestore.snapshots
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.ConcurrentHashMap

class ChatRepository(
    appContext: Context,
    private val db: FirebaseFirestore,
    private val auth: FirebaseAuth = Firebase.auth
) {
    private val vault = ChatVaultStore(appContext)
    private val peerPublicKeyCache = ConcurrentHashMap<String, String>()

    private fun requireSignedInUser(): FirebaseUser {
        return auth.currentUser ?: throw IllegalStateException("Требуется авторизация через Google.")
    }

    /**
     * Generates/loads the X25519 identity keypair via Rust + Android Keystore vault
     * and publishes the public key to `/chatKeys/{uid}`.
     */
    suspend fun ensureChatKeysPublished(uid: String): Result<String> = withContext(Dispatchers.IO) {
        try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val existingPriv = vault.loadPrivateKey(uid)
            val privB64: String
            val pubB64: String
            if (!existingPriv.isNullOrBlank()) {
                val derived = AziNativeCore.derivePublicKey(existingPriv)
                if (!derived.isNullOrBlank()) {
                    privB64 = existingPriv
                    pubB64 = derived
                } else {
                    val generated = AziNativeCore.generateIdentityKeypair()
                        ?: error("Не удалось сгенерировать ключи E2EE в ядре Rust.")
                    privB64 = generated.first
                    pubB64 = generated.second
                    vault.savePrivateKey(uid, privB64)
                }
            } else {
                val generated = AziNativeCore.generateIdentityKeypair()
                    ?: error("Не удалось сгенерировать ключи E2EE в ядре Rust.")
                privB64 = generated.first
                pubB64 = generated.second
                vault.savePrivateKey(uid, privB64)
            }

            val keyRef = db.collection("chatKeys").document(uid)
            val remote = runCatching { keyRef.get().await() }.getOrNull()
            if (remote == null || !remote.exists() || remote.getString("publicKeyB64") != pubB64) {
                keyRef.set(
                    mapOf(
                        "uid" to uid,
                        "publicKeyB64" to pubB64,
                        "keyVersion" to 1,
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                ).await()
            }
            peerPublicKeyCache[uid] = pubB64
            Result.success(pubB64)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun getOwnPublicKey(uid: String): String? = withContext(Dispatchers.IO) {
        peerPublicKeyCache[uid]?.let { return@withContext it }
        val priv = vault.loadPrivateKey(uid) ?: return@withContext null
        AziNativeCore.derivePublicKey(priv)?.also { peerPublicKeyCache[uid] = it }
    }

    suspend fun getPeerPublicKey(peerUid: String): String? {
        peerPublicKeyCache[peerUid]?.let { return it }
        val snap = runCatching { db.collection("chatKeys").document(peerUid).get().await() }.getOrNull()
            ?: return null
        val key = snap.getString("publicKeyB64")?.takeIf { it.isNotBlank() } ?: return null
        peerPublicKeyCache[peerUid] = key
        return key
    }

    suspend fun computeSafetyFingerprint(myUid: String, peerUid: String): String {
        val ourPub = getOwnPublicKey(myUid) ?: ensureChatKeysPublished(myUid).getOrNull() ?: return ""
        val peerPub = getPeerPublicKey(peerUid) ?: return ""
        return AziNativeCore.safetyFingerprint(ourPub, peerPub)
    }

    fun observeIncomingChatRequests(uid: String): Flow<List<ChatRequestRecord>> = flow {
        requireSignedInUser()
        val query = db.collection("chatRequests")
            .whereEqualTo("toUid", uid)
            .limit(40)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull {
                        it.toObject(ChatRequestRecord::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)
                    }.filter { it.status == "pending" }
                        .sortedByDescending { it.createdAt?.seconds ?: Long.MAX_VALUE }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    fun observeOutgoingChatRequests(uid: String): Flow<List<ChatRequestRecord>> = flow {
        requireSignedInUser()
        val query = db.collection("chatRequests")
            .whereEqualTo("fromUid", uid)
            .limit(40)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull {
                        it.toObject(ChatRequestRecord::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)
                    }.filter { it.status == "pending" }
                        .sortedByDescending { it.createdAt?.seconds ?: Long.MAX_VALUE }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    fun observeMyChats(uid: String): Flow<List<ChatConversationRecord>> = flow {
        requireSignedInUser()
        val query = db.collection("chats")
            .whereArrayContains("participantUids", uid)
            .limit(40)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull {
                        it.toObject(ChatConversationRecord::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)
                    }.sortedByDescending {
                        maxOf(it.lastMessageAtMs, it.updatedAt?.toDate()?.time ?: 0L)
                    }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    suspend fun sendChatRequestByUid(
        myProfile: PublicProfile,
        targetProfile: PublicProfile
    ): Result<String> {
        return try {
            val user = requireSignedInUser()
            check(user.uid == myProfile.uid)
            if (targetProfile.uid == myProfile.uid) {
                return Result.failure(IllegalArgumentException("Нельзя отправить заявку самому себе."))
            }
            val chatId = AziNativeCore.canonicalChatId(myProfile.uid, targetProfile.uid)
            val existingChat = runCatching { db.collection("chats").document(chatId).get().await() }.getOrNull()
            if (existingChat != null && existingChat.exists()) {
                return Result.success(chatId)
            }

            // Ensure our own E2EE public key is published
            ensureChatKeysPublished(myProfile.uid)

            val reqId = chatId
            val reqRef = db.collection("chatRequests").document(reqId)
            val existingReq = runCatching { reqRef.get().await() }.getOrNull()
            if (existingReq != null && existingReq.exists()) {
                val existingStatus = existingReq.getString("status")
                if (existingStatus == "pending") {
                    return Result.success(chatId)
                }
                // Clear old rejected/accepted request doc so set() runs as create under rules.
                runCatching { reqRef.delete().await() }
            }

            reqRef.set(
                hashMapOf<String, Any>(
                    "fromUid" to myProfile.uid,
                    "toUid" to targetProfile.uid,
                    "fromDisplayName" to myProfile.displayName.take(64).ifBlank { "Слушатель" },
                    "fromNickname" to (myProfile.primaryNickname ?: ""),
                    "toDisplayName" to targetProfile.displayName.take(64).ifBlank { "Слушатель" },
                    "toNickname" to (targetProfile.primaryNickname ?: ""),
                    "chatId" to chatId,
                    "status" to "pending",
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(chatId)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, "chatRequests")
            Result.failure(e)
        }
    }

    suspend fun acceptChatRequest(uid: String, requestId: String): Result<String> {
        val reqRef = db.collection("chatRequests").document(requestId)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val snap = reqRef.get().await()
            val req = snap.toObject(
                ChatRequestRecord::class.java,
                DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
            ) ?: error("Заявка в чат не найдена.")
            if (req.toUid != uid) error("Только получатель может принять заявку.")
            if (req.status != "pending") return Result.success(req.chatId)

            ensureChatKeysPublished(uid)

            val chatRef = db.collection("chats").document(req.chatId)
            val existingChat = try {
                chatRef.get().await()
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                null
            }
            val participants = listOf(req.fromUid, req.toUid).sorted()
            val batch = db.batch()
            if (existingChat == null || !existingChat.exists()) {
                batch.set(
                    chatRef,
                    mapOf(
                        "chatId" to req.chatId,
                        "participantUids" to participants,
                        "acceptedRequestId" to requestId,
                        "lastMessageAtMs" to 0L,
                        "createdAt" to FieldValue.serverTimestamp(),
                        "updatedAt" to FieldValue.serverTimestamp()
                    )
                )
            }
            batch.update(
                reqRef,
                mapOf(
                    "status" to "accepted",
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(req.chatId)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, reqRef.path)
            Result.failure(e)
        }
    }

    suspend fun rejectChatRequest(uid: String, requestId: String): Result<Unit> {
        val reqRef = db.collection("chatRequests").document(requestId)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            reqRef.update(
                mapOf(
                    "status" to "rejected",
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    /**
     * Observes encrypted messages from Firestore and batch-decrypts EVERY envelope exclusively inside Rust.
     */
    fun observeDecryptedMessages(
        myUid: String,
        peerUid: String,
        chatId: String
    ): Flow<List<Map<String, Any?>>> = flow {
        requireSignedInUser()
        val ourPriv = vault.loadPrivateKey(myUid)
            ?: run {
                ensureChatKeysPublished(myUid)
                vault.loadPrivateKey(myUid)
            }
            ?: throw IllegalStateException("Локальный закрытый ключ E2EE отсутствует.")

        val fallbackPeerPub = getPeerPublicKey(peerUid).orEmpty()
        val colRef = db.collection("chats").document(chatId).collection("messages")
            .limit(100)

        emitAll(
            colRef.snapshots()
                .map { snap ->
                    val peerPub = getPeerPublicKey(peerUid) ?: fallbackPeerPub
                    val arr = JSONArray()
                    for (doc in snap.documents) {
                        val rec = doc.toObject(
                            EncryptedChatMessageRecord::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        ) ?: continue
                        val reactObj = JSONObject()
                        for ((rUid, emojiVal) in rec.reactions) {
                            reactObj.put(rUid, emojiVal)
                        }
                        arr.put(
                            JSONObject().apply {
                                put("messageId", rec.messageId.ifBlank { doc.id })
                                put("senderUid", rec.senderUid)
                                put("kind", rec.kind)
                                put("ciphertextB64", rec.ciphertextB64)
                                put("nonceB64", rec.nonceB64)
                                put("senderPubKeyB64", rec.senderPubKeyB64)
                                put("mediaDurationMs", rec.mediaDurationMs)
                                put("createdAtMs", rec.createdAtMs)
                                put("reactions", reactObj)
                            }
                        )
                    }
                    withContext(Dispatchers.Default) {
                        val opened = AziNativeCore.openChatMessagesBatch(
                            myUid = myUid,
                            ourPrivB64 = ourPriv,
                            peerPubB64 = peerPub,
                            chatId = chatId,
                            messagesJson = arr.toString()
                        )
                        val list = ArrayList<Map<String, Any?>>(opened.length())
                        for (i in 0 until opened.length()) {
                            val o = opened.getJSONObject(i)
                            val reactionsMap = HashMap<String, String>()
                            val rJson = o.optJSONObject("reactions")
                            if (rJson != null) {
                                val keys = rJson.keys()
                                while (keys.hasNext()) {
                                    val k = keys.next()
                                    reactionsMap[k] = rJson.optString(k, "")
                                }
                            }
                            list.add(
                                mapOf(
                                    "messageId" to o.optString("messageId", ""),
                                    "senderUid" to o.optString("senderUid", ""),
                                    "kind" to o.optString("kind", "text"),
                                    "text" to o.optString("text", ""),
                                    "mediaB64" to o.optString("mediaB64", ""),
                                    "mediaMimeType" to o.optString("mediaMimeType", ""),
                                    "mediaDurationMs" to o.optLong("mediaDurationMs", 0L),
                                    "decrypted" to (o.isNull("decryptError") || o.optString("decryptError", "").isEmpty()),
                                    "createdAtMs" to o.optLong("createdAtMs", 0L),
                                    "reactions" to reactionsMap
                                )
                            )
                        }
                        list
                    }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    suspend fun sendEncryptedMessage(
        myUid: String,
        peerUid: String,
        chatId: String,
        kind: String,
        text: String,
        mediaBytes: ByteArray?,
        mediaMimeType: String,
        mediaDurationMs: Long
    ): Result<Unit> {
        return try {
            val user = requireSignedInUser()
            check(user.uid == myUid)
            ensureChatKeysPublished(myUid)
            val ourPriv = vault.loadPrivateKey(myUid)
                ?: error("Закрытый ключ шифрования не инициализирован.")
            val peerPub = getPeerPublicKey(peerUid)
                ?: error("Собеседник ещё не открыл вкладку чата и не опубликовал E2EE-ключ. Попросите друга зайти в раздел «Чат».")

            val mediaB64 = if (mediaBytes != null && mediaBytes.isNotEmpty()) {
                Base64.encodeToString(mediaBytes, Base64.NO_WRAP)
            } else {
                ""
            }

            val sealed = withContext(Dispatchers.Default) {
                AziNativeCore.sealChatMessage(
                    ourPrivB64 = ourPriv,
                    peerPubB64 = peerPub,
                    chatId = chatId,
                    kind = kind,
                    text = text,
                    mediaB64 = mediaB64,
                    mediaMimeType = mediaMimeType,
                    mediaDurationMs = mediaDurationMs
                )
            }
            if (!sealed.optBoolean("ok", false)) {
                error(sealed.optString("error", "Ошибка шифрования сообщения в Rust."))
            }

            val msgCol = db.collection("chats").document(chatId).collection("messages")
            val msgRef = msgCol.document()
            val msgId = msgRef.id
            val nowMs = System.currentTimeMillis()
            val chatRef = db.collection("chats").document(chatId)

            val ourPub = getOwnPublicKey(myUid)
                ?: AziNativeCore.derivePublicKey(ourPriv).orEmpty()
            val batch = db.batch()
            batch.set(
                msgRef,
                mapOf(
                    "messageId" to msgId,
                    "senderUid" to myUid,
                    "kind" to kind,
                    "ciphertextB64" to sealed.getString("ciphertextB64"),
                    "nonceB64" to sealed.getString("nonceB64"),
                    "senderPubKeyB64" to sealed.optString("senderPubKeyB64").ifBlank { ourPub },
                    "mediaDurationMs" to mediaDurationMs.coerceIn(0L, 120_000L),
                    "reactions" to emptyMap<String, String>(),
                    "createdAtMs" to nowMs,
                    "createdAt" to FieldValue.serverTimestamp()
                )
            )
            batch.update(
                chatRef,
                mapOf(
                    "lastMessageAtMs" to nowMs,
                    "lastMessageSenderUid" to myUid,
                    "lastMessageKind" to kind,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            )
            batch.commit().await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.WRITE, "chats/$chatId/messages")
            Result.failure(e)
        }
    }

    suspend fun toggleReaction(
        myUid: String,
        chatId: String,
        messageId: String,
        reactionValue: String?
    ): Result<Unit> {
        val msgRef = db.collection("chats").document(chatId).collection("messages").document(messageId)
        return try {
            val user = requireSignedInUser()
            check(user.uid == myUid)
            val snap = msgRef.get().await()
            val existingReactions = (snap.get("reactions") as? Map<*, *>)
                ?.entries
                ?.mapNotNull { (k, v) ->
                    val ks = k as? String
                    val vs = v as? String
                    if (ks != null && vs != null) ks to vs else null
                }
                ?.toMap()
                ?.toMutableMap()
                ?: mutableMapOf()

            val cleanValue = reactionValue?.trim()?.take(64).orEmpty()
            if (cleanValue.isEmpty() || existingReactions[myUid] == cleanValue) {
                existingReactions.remove(myUid)
            } else {
                existingReactions[myUid] = cleanValue
            }
            msgRef.update("reactions", existingReactions).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, msgRef.path)
            Result.failure(e)
        }
    }

    suspend fun submitCustomEmoji(
        user: FirebaseUser,
        creatorDisplayName: String,
        titleRaw: String,
        emoji: ProcessedEmoji
    ): Result<Unit> {
        val title = titleRaw.trim().take(32)
        if (title.isBlank()) {
            return Result.failure(IllegalArgumentException("Укажите название эмодзи."))
        }
        val ref = db.collection("customEmojis").document()
        return try {
            ref.set(
                mapOf(
                    "emojiId" to ref.id,
                    "creatorUid" to user.uid,
                    "creatorDisplayName" to creatorDisplayName.trim().ifBlank { "Слушатель" }.take(64),
                    "title" to title,
                    "mediaKind" to emoji.mediaKind,
                    "mimeType" to emoji.mimeType,
                    "mediaBytes" to Blob.fromBytes(emoji.bytes),
                    "status" to "pending",
                    "createdAt" to FieldValue.serverTimestamp(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, ref.path)
            Result.failure(e)
        }
    }

    fun observeApprovedCustomEmojis(): Flow<List<CustomEmojiRecord>> = flow {
        requireSignedInUser()
        val query = db.collection("customEmojis")
            .whereEqualTo("status", "approved")
            .limit(60)
        emitAll(
            query.snapshots()
                .map { snap -> snap.documents.mapNotNull { it.toCustomEmojiRecord() } }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    fun observeMyCustomEmojis(uid: String): Flow<List<CustomEmojiRecord>> = flow {
        requireSignedInUser()
        val query = db.collection("customEmojis")
            .whereEqualTo("creatorUid", uid)
            .limit(30)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { it.toCustomEmojiRecord() }
                        .sortedByDescending { it.createdAtMs }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    fun observePendingCustomEmojisForAdmin(): Flow<List<CustomEmojiRecord>> = flow {
        val user = requireSignedInUser()
        if (!ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            emit(emptyList())
            return@flow
        }
        val query = db.collection("customEmojis")
            .whereEqualTo("status", "pending")
            .limit(50)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { it.toCustomEmojiRecord() }
                        .sortedBy { it.createdAtMs }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    suspend fun approveCustomEmoji(adminUser: FirebaseUser, emojiId: String): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может одобрять эмодзи."))
        }
        val ref = db.collection("customEmojis").document(emojiId)
        return try {
            ref.update(
                mapOf(
                    "status" to "approved",
                    "reviewedByUid" to adminUser.uid,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun rejectCustomEmoji(
        adminUser: FirebaseUser,
        emojiId: String,
        reasonRaw: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может отклонять эмодзи."))
        }
        val cleanReason = reasonRaw.trim().take(300)
        if (cleanReason.length < 3) {
            return Result.failure(IllegalArgumentException("Укажите причину отказа (от 3 символов)."))
        }
        val ref = db.collection("customEmojis").document(emojiId)
        return try {
            ref.update(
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
            Result.failure(e)
        }
    }

    suspend fun reportMessage(
        myUid: String,
        chatId: String,
        messageId: String,
        reportedUid: String,
        messageKind: String,
        disclosedContentPreview: String,
        reasonRaw: String
    ): Result<Unit> {
        val cleanReason = reasonRaw.trim().take(400)
        if (cleanReason.length < 3) {
            return Result.failure(IllegalArgumentException("Опишите причину жалобы (от 3 символов)."))
        }
        val ref = db.collection("messageReports").document()
        return try {
            val user = requireSignedInUser()
            check(user.uid == myUid)
            ref.set(
                mapOf(
                    "reportId" to ref.id,
                    "chatId" to chatId,
                    "messageId" to messageId,
                    "reporterUid" to myUid,
                    "reportedUid" to reportedUid,
                    "messageKind" to messageKind,
                    "reportedContentPreview" to disclosedContentPreview.trim().take(1000),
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
            handleFirestoreError(e, OperationType.CREATE, ref.path)
            Result.failure(e)
        }
    }

    fun observeMessageReportsForAdmin(): Flow<List<MessageReportRecord>> = flow {
        val user = requireSignedInUser()
        if (!ChiefAdminConfig.isChiefAdminEmail(user.email, user.isEmailVerified)) {
            emit(emptyList())
            return@flow
        }
        val query = db.collection("messageReports")
            .whereEqualTo("status", "pending")
            .limit(50)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull {
                        it.toObject(MessageReportRecord::class.java, DocumentSnapshot.ServerTimestampBehavior.ESTIMATE)
                    }.sortedByDescending { it.createdAt?.seconds ?: Long.MAX_VALUE }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    suspend fun resolveMessageReport(
        adminUser: FirebaseUser,
        reportId: String,
        status: String,
        adminNote: String
    ): Result<Unit> {
        if (!ChiefAdminConfig.isChiefAdminEmail(adminUser.email, adminUser.isEmailVerified)) {
            return Result.failure(SecurityException("Только главный администратор может рассматривать жалобы."))
        }
        val safeStatus = if (status == "dismissed") "dismissed" else "reviewed"
        val ref = db.collection("messageReports").document(reportId)
        return try {
            ref.update(
                mapOf(
                    "status" to safeStatus,
                    "adminNote" to adminNote.trim().take(300),
                    "reviewedByUid" to adminUser.uid,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    private fun DocumentSnapshot.toCustomEmojiRecord(): CustomEmojiRecord? {
        if (!exists()) return null
        val bytes = getBlob("mediaBytes")?.toBytes() ?: return null
        return CustomEmojiRecord(
            emojiId = getString("emojiId") ?: id,
            creatorUid = getString("creatorUid") ?: "",
            creatorDisplayName = getString("creatorDisplayName") ?: "Слушатель",
            title = getString("title") ?: "Эмодзи",
            mediaKind = getString("mediaKind") ?: "image",
            mimeType = getString("mimeType") ?: "image/webp",
            mediaBytes = bytes,
            status = getString("status") ?: "pending",
            rejectionReason = getString("rejectionReason") ?: "",
            createdAtMs = getTimestamp("createdAt")?.toDate()?.time ?: 0L
        )
    }

    // === Friend-to-Friend E2EE Voice Calls ===

    fun observeMyCalls(uid: String): Flow<List<VoiceCallRecord>> = flow {
        requireSignedInUser()
        val query = db.collection("calls")
            .whereArrayContains("participantUids", uid)
            .limit(20)
        emitAll(
            query.snapshots()
                .map { snap ->
                    snap.documents.mapNotNull { doc ->
                        doc.toObject(
                            VoiceCallRecord::class.java,
                            DocumentSnapshot.ServerTimestampBehavior.ESTIMATE
                        )
                    }.sortedByDescending { it.updatedAt?.seconds ?: Long.MAX_VALUE }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    suspend fun startVoiceCall(
        myProfile: PublicProfile,
        peerUid: String,
        peerDisplayName: String,
        peerNickname: String?,
        explicitChatId: String? = null
    ): Result<VoiceCallRecord> {
        return try {
            val user = requireSignedInUser()
            check(user.uid == myProfile.uid)
            if (peerUid == myProfile.uid) {
                return Result.failure(IllegalArgumentException("Нельзя позвонить самому себе."))
            }
            val chatId = explicitChatId?.takeIf { it.isNotBlank() }
                ?: AziNativeCore.canonicalChatId(myProfile.uid, peerUid)
            val chatSnap = db.collection("chats").document(chatId).get().await()
            if (!chatSnap.exists()) {
                return Result.failure(IllegalStateException("Звонить можно только друзьям после принятия заявки в чат."))
            }
            ensureChatKeysPublished(myProfile.uid)
            val peerPub = getPeerPublicKey(peerUid)
            if (peerPub.isNullOrBlank()) {
                return Result.failure(IllegalStateException("Друг ещё не открыл раздел «Чат» и не активировал E2EE-ключ."))
            }

            val callRef = db.collection("calls").document()
            val callId = callRef.id
            val participants = listOf(myProfile.uid, peerUid).sorted()
            val safeMyName = myProfile.displayName.trim().ifBlank { "Слушатель" }.take(64)
            val safePeerName = peerDisplayName.trim().ifBlank { "Друг" }.take(64)
            val payload = hashMapOf<String, Any?>(
                "callId" to callId,
                "chatId" to chatId,
                "callerUid" to myProfile.uid,
                "calleeUid" to peerUid,
                "participantUids" to participants,
                "callerDisplayName" to safeMyName,
                "calleeDisplayName" to safePeerName,
                "callerNickname" to myProfile.primaryNickname?.takeIf { it.isNotBlank() }?.take(32),
                "calleeNickname" to peerNickname?.takeIf { it.isNotBlank() }?.take(32),
                "callKind" to "voice",
                "status" to "ringing",
                "callerMuted" to false,
                "calleeMuted" to false,
                "startedAtMs" to 0L,
                "endedAtMs" to 0L,
                "createdAt" to FieldValue.serverTimestamp(),
                "updatedAt" to FieldValue.serverTimestamp()
            ).filterValues { it != null }

            callRef.set(payload).await()
            Result.success(
                VoiceCallRecord(
                    id = callId,
                    callId = callId,
                    chatId = chatId,
                    callerUid = myProfile.uid,
                    calleeUid = peerUid,
                    participantUids = participants,
                    callerDisplayName = safeMyName,
                    calleeDisplayName = safePeerName,
                    callerNickname = myProfile.primaryNickname.orEmpty(),
                    calleeNickname = peerNickname.orEmpty(),
                    callKind = "voice",
                    status = "ringing"
                )
            )
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.CREATE, "calls")
            Result.failure(e)
        }
    }

    suspend fun answerVoiceCall(uid: String, callId: String): Result<Unit> {
        val ref = db.collection("calls").document(callId)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            ensureChatKeysPublished(uid)
            ref.update(
                mapOf(
                    "status" to "active",
                    "startedAtMs" to System.currentTimeMillis(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            handleFirestoreError(e, OperationType.UPDATE, ref.path)
            Result.failure(e)
        }
    }

    suspend fun declineVoiceCall(uid: String, callId: String): Result<Unit> {
        val ref = db.collection("calls").document(callId)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            ref.update(
                mapOf(
                    "status" to "declined",
                    "endedByUid" to uid,
                    "endedAtMs" to System.currentTimeMillis(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun endVoiceCall(uid: String, callId: String): Result<Unit> {
        val ref = db.collection("calls").document(callId)
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            ref.update(
                mapOf(
                    "status" to "ended",
                    "endedByUid" to uid,
                    "endedAtMs" to System.currentTimeMillis(),
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun setCallMute(uid: String, call: VoiceCallRecord, muted: Boolean): Result<Unit> {
        val ref = db.collection("calls").document(call.callId.ifBlank { call.id })
        return try {
            val user = requireSignedInUser()
            check(user.uid == uid)
            val field = if (call.callerUid == uid) "callerMuted" else "calleeMuted"
            ref.update(
                mapOf(
                    field to muted,
                    "updatedAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    suspend fun sendEncryptedCallFrame(
        myUid: String,
        peerUid: String,
        call: VoiceCallRecord,
        seq: Long,
        muLawBytes: ByteArray
    ): Result<Unit> {
        return try {
            val callId = call.callId.ifBlank { call.id }
            val ourPriv = vault.loadPrivateKey(myUid) ?: return Result.failure(IllegalStateException("E2EE key missing"))
            val ourPub = getOwnPublicKey(myUid) ?: AziNativeCore.derivePublicKey(ourPriv).orEmpty()
            val peerPub = getPeerPublicKey(peerUid) ?: return Result.failure(IllegalStateException("Peer key missing"))
            val callContext = "${call.chatId}_call_$callId"
            val muLawB64 = Base64.encodeToString(muLawBytes, Base64.NO_WRAP)

            val sealed = withContext(Dispatchers.Default) {
                AziNativeCore.sealChatMessage(
                    ourPrivB64 = ourPriv,
                    peerPubB64 = peerPub,
                    chatId = callContext,
                    kind = "voice",
                    text = seq.toString(),
                    mediaB64 = muLawB64,
                    mediaMimeType = "audio/mulaw",
                    mediaDurationMs = 240L
                )
            }
            if (!sealed.optBoolean("ok", false)) {
                error(sealed.optString("error", "Voice frame encryption error"))
            }

            val framesCol = db.collection("calls").document(callId).collection("frames")
            val frameRef = framesCol.document()
            val participants = call.participantUids.ifEmpty { listOf(myUid, peerUid).sorted() }
            frameRef.set(
                mapOf(
                    "frameId" to frameRef.id,
                    "senderUid" to myUid,
                    "participantUids" to participants,
                    "seq" to seq,
                    "ciphertextB64" to sealed.getString("ciphertextB64"),
                    "nonceB64" to sealed.getString("nonceB64"),
                    "senderPubKeyB64" to sealed.optString("senderPubKeyB64").ifBlank { ourPub },
                    "createdAtMs" to System.currentTimeMillis(),
                    "createdAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    fun observeIncomingCallFrames(
        myUid: String,
        peerUid: String,
        call: VoiceCallRecord
    ): Flow<List<DecryptedCallFrame>> = flow {
        requireSignedInUser()
        val callId = call.callId.ifBlank { call.id }
        val ourPriv = vault.loadPrivateKey(myUid) ?: run {
            ensureChatKeysPublished(myUid)
            vault.loadPrivateKey(myUid)
        } ?: return@flow
        val fallbackPeerPub = getPeerPublicKey(peerUid).orEmpty()
        val callContext = "${call.chatId}_call_$callId"
        val query = db.collection("calls").document(callId).collection("frames")
            .whereArrayContains("participantUids", myUid)
            .limit(40)

        emitAll(
            query.snapshots()
                .map { snap ->
                    val peerPub = getPeerPublicKey(peerUid) ?: fallbackPeerPub
                    val arr = JSONArray()
                    val remoteDocs = ArrayList<Pair<String, Long>>()
                    for (doc in snap.documents) {
                        val senderUid = doc.getString("senderUid") ?: continue
                        if (senderUid == myUid) continue
                        val frameId = doc.getString("frameId") ?: doc.id
                        val seq = doc.getLong("seq") ?: 0L
                        val ct = doc.getString("ciphertextB64") ?: continue
                        val nonce = doc.getString("nonceB64") ?: continue
                        val sPub = doc.getString("senderPubKeyB64") ?: peerPub
                        val createdAtMs = doc.getLong("createdAtMs") ?: 0L
                        remoteDocs.add(doc.id to seq)
                        arr.put(
                            JSONObject().apply {
                                put("messageId", frameId)
                                put("senderUid", senderUid)
                                put("kind", "voice")
                                put("ciphertextB64", ct)
                                put("nonceB64", nonce)
                                put("senderPubKeyB64", sPub)
                                put("mediaDurationMs", 240L)
                                put("createdAtMs", createdAtMs)
                            }
                        )
                    }
                    if (arr.length() == 0) return@map emptyList()

                    withContext(Dispatchers.Default) {
                        val opened = AziNativeCore.openChatMessagesBatch(
                            myUid = myUid,
                            ourPrivB64 = ourPriv,
                            peerPubB64 = peerPub,
                            chatId = callContext,
                            messagesJson = arr.toString()
                        )
                        val seqByFrameId = remoteDocs.toMap()
                        val frames = ArrayList<DecryptedCallFrame>(opened.length())
                        for (i in 0 until opened.length()) {
                            val o = opened.getJSONObject(i)
                            val err = if (o.isNull("decryptError")) "" else o.optString("decryptError", "")
                            if (err.isNotEmpty()) continue
                            val b64 = o.optString("mediaB64", "")
                            if (b64.isBlank()) continue
                            val decoded = runCatching { Base64.decode(b64, Base64.DEFAULT) }.getOrNull() ?: continue
                            val fid = o.optString("messageId", "")
                            val seqVal = o.optString("text", "").toLongOrNull() ?: seqByFrameId[fid] ?: 0L
                            frames.add(
                                DecryptedCallFrame(
                                    frameId = fid,
                                    senderUid = o.optString("senderUid", peerUid),
                                    seq = seqVal,
                                    muLawBytes = decoded,
                                    createdAtMs = o.optLong("createdAtMs", 0L)
                                )
                            )
                        }
                        for ((docId, _) in remoteDocs) {
                            db.collection("calls").document(callId).collection("frames").document(docId).delete()
                        }
                        frames.sortedBy { it.seq }
                    }
                }
                .catch { error ->
                    val fsErr = generateSequence(error) { it.cause }
                        .filterIsInstance<FirebaseFirestoreException>().firstOrNull()
                    if (fsErr == null && error is CancellationException) throw error
                    emit(emptyList())
                }
        )
    }

    suspend fun sendEncryptedVideoFrame(
        myUid: String,
        peerUid: String,
        call: VoiceCallRecord,
        seq: Long,
        jpegBytes: ByteArray
    ): Result<Unit> {
        return try {
            val callId = call.callId.ifBlank { call.id }
            val ourPriv = vault.loadPrivateKey(myUid) ?: return Result.failure(IllegalStateException("E2EE key missing"))
            val ourPub = getOwnPublicKey(myUid) ?: AziNativeCore.derivePublicKey(ourPriv).orEmpty()
            val peerPub = getPeerPublicKey(peerUid) ?: return Result.failure(IllegalStateException("Peer key missing"))
            val callContext = "${call.chatId}_screen_$callId"
            val jpegB64 = Base64.encodeToString(jpegBytes, Base64.NO_WRAP)

            val sealed = withContext(Dispatchers.Default) {
                AziNativeCore.sealChatMessage(
                    ourPrivB64 = ourPriv,
                    peerPubB64 = peerPub,
                    chatId = callContext,
                    kind = "image",
                    text = seq.toString(),
                    mediaB64 = jpegB64,
                    mediaMimeType = "image/jpeg",
                    mediaDurationMs = 0L
                )
            }
            if (!sealed.optBoolean("ok", false)) {
                error(sealed.optString("error", "Screen frame encryption error"))
            }

            val ct = sealed.getString("ciphertextB64")
            if (ct.length > 175_000) {
                return Result.failure(IllegalStateException("Frame too large"))
            }
            val framesCol = db.collection("calls").document(callId).collection("videoFrames")
            val frameRef = framesCol.document("latest_${myUid.take(12)}")
            val participants = call.participantUids.ifEmpty { listOf(myUid, peerUid).sorted() }
            frameRef.set(
                mapOf(
                    "frameId" to frameRef.id,
                    "senderUid" to myUid,
                    "participantUids" to participants,
                    "seq" to seq,
                    "ciphertextB64" to ct,
                    "nonceB64" to sealed.getString("nonceB64"),
                    "senderPubKeyB64" to sealed.optString("senderPubKeyB64").ifBlank { ourPub },
                    "createdAtMs" to System.currentTimeMillis(),
                    "createdAt" to FieldValue.serverTimestamp()
                )
            ).await()
            Result.success(Unit)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Result.failure(e)
        }
    }

    fun observeIncomingVideoFrames(
        myUid: String,
        peerUid: String,
        call: VoiceCallRecord
    ): Flow<ByteArray?> = flow {
        requireSignedInUser()
        val callId = call.callId.ifBlank { call.id }
        val ourPriv = vault.loadPrivateKey(myUid) ?: return@flow
        val fallbackPeerPub = getPeerPublicKey(peerUid).orEmpty()
        val callContext = "${call.chatId}_screen_$callId"
        val query = db.collection("calls").document(callId).collection("videoFrames")
            .whereArrayContains("participantUids", myUid)
            .limit(4)

        emitAll(
            query.snapshots().map { snap ->
                val peerPub = getPeerPublicKey(peerUid) ?: fallbackPeerPub
                val remoteDoc = snap.documents
                    .filter { it.getString("senderUid") != myUid }
                    .maxByOrNull { it.getLong("seq") ?: 0L }
                    ?: return@map null
                val ct = remoteDoc.getString("ciphertextB64") ?: return@map null
                val nonce = remoteDoc.getString("nonceB64") ?: return@map null
                val sPub = remoteDoc.getString("senderPubKeyB64") ?: peerPub
                val arr = JSONArray().apply {
                    put(
                        JSONObject().apply {
                            put("messageId", remoteDoc.id)
                            put("senderUid", remoteDoc.getString("senderUid") ?: "")
                            put("kind", "image")
                            put("ciphertextB64", ct)
                            put("nonceB64", nonce)
                            put("senderPubKeyB64", sPub)
                            put("createdAtMs", remoteDoc.getLong("createdAtMs") ?: 0L)
                        }
                    )
                }
                withContext(Dispatchers.Default) {
                    val opened = AziNativeCore.openChatMessagesBatch(
                        myUid = myUid,
                        ourPrivB64 = ourPriv,
                        peerPubB64 = peerPub,
                        chatId = callContext,
                        messagesJson = arr.toString()
                    )
                    val first = if (opened.length() > 0) opened.optJSONObject(0) else null
                    val err = if (first == null || first.isNull("decryptError")) "" else first.optString("decryptError", "")
                    val b64 = if (err.isEmpty()) first?.optString("mediaB64").orEmpty() else ""
                    if (b64.isNotEmpty()) {
                        runCatching { Base64.decode(b64, Base64.NO_WRAP) }.getOrNull()
                    } else null
                }
            }
        )
    }
}
