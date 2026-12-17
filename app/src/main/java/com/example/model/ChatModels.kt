package com.example.model

import androidx.annotation.Keep
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentId
import com.google.firebase.firestore.IgnoreExtraProperties
import com.google.firebase.firestore.ServerTimestamp

@Keep
@IgnoreExtraProperties
data class ChatRequestRecord(
    @DocumentId val id: String = "",
    val fromUid: String = "",
    val toUid: String = "",
    val fromDisplayName: String = "",
    val fromNickname: String = "",
    val toDisplayName: String = "",
    val toNickname: String = "",
    val chatId: String = "",
    val status: String = "pending",
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "fromUid" to fromUid,
        "toUid" to toUid,
        "fromDisplayName" to fromDisplayName,
        "fromNickname" to fromNickname,
        "toDisplayName" to toDisplayName,
        "toNickname" to toNickname,
        "chatId" to chatId,
        "status" to status,
        "createdAtMs" to (createdAt?.toDate()?.time ?: 0L)
    )
}

@Keep
@IgnoreExtraProperties
data class ChatConversationRecord(
    @DocumentId val id: String = "",
    val chatId: String = "",
    val participantUids: List<String> = emptyList(),
    val lastMessageAtMs: Long = 0L,
    val lastMessageSenderUid: String? = null,
    val lastMessageKind: String? = null,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null
)

@Keep
@IgnoreExtraProperties
data class EncryptedChatMessageRecord(
    @DocumentId val id: String = "",
    val messageId: String = "",
    val senderUid: String = "",
    val kind: String = "text",
    val ciphertextB64: String = "",
    val nonceB64: String = "",
    val senderPubKeyB64: String = "",
    val mediaDurationMs: Long = 0L,
    val reactions: Map<String, String> = emptyMap(),
    val createdAtMs: Long = 0L,
    @ServerTimestamp val createdAt: Timestamp? = null
)

data class CustomEmojiRecord(
    val emojiId: String,
    val creatorUid: String,
    val creatorDisplayName: String,
    val title: String,
    val mediaKind: String, // "image" | "gif" | "video"
    val mimeType: String,
    val mediaBytes: ByteArray,
    val status: String, // "pending" | "approved" | "rejected"
    val rejectionReason: String = "",
    val createdAtMs: Long = 0L
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "emojiId" to emojiId,
        "creatorUid" to creatorUid,
        "creatorDisplayName" to creatorDisplayName,
        "title" to title,
        "mediaKind" to mediaKind,
        "mimeType" to mimeType,
        "mediaBytes" to mediaBytes,
        "status" to status,
        "rejectionReason" to rejectionReason,
        "createdAtMs" to createdAtMs
    )
}

@Keep
@IgnoreExtraProperties
data class MessageReportRecord(
    @DocumentId val id: String = "",
    val reportId: String = "",
    val chatId: String = "",
    val messageId: String = "",
    val reporterUid: String = "",
    val reportedUid: String = "",
    val reason: String = "",
    val messageKind: String = "text",
    val reportedContentPreview: String = "",
    val status: String = "pending",
    val adminNote: String? = null,
    val reviewedByUid: String? = null,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "reportId" to reportId,
        "chatId" to chatId,
        "messageId" to messageId,
        "reporterUid" to reporterUid,
        "reportedUid" to reportedUid,
        "reason" to reason,
        "messageKind" to messageKind,
        "reportedContentPreview" to reportedContentPreview,
        "status" to status,
        "adminNote" to (adminNote ?: ""),
        "createdAtMs" to (createdAt?.toDate()?.time ?: 0L)
    )
}
