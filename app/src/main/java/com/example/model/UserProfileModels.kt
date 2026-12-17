package com.example.model

import androidx.annotation.Keep
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentId
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.IgnoreExtraProperties
import com.google.firebase.firestore.ServerTimestamp

object ChiefAdminConfig {
    const val CHIEF_ADMIN_EMAIL = "leonidleon582@gmail.com"
    val NICKNAME_REGEX = Regex("^[a-zA-Z0-9_]{4,24}$")

    fun isChiefAdminEmail(email: String?, emailVerified: Boolean): Boolean {
        return emailVerified && email?.trim()?.equals(CHIEF_ADMIN_EMAIL, ignoreCase = true) == true
    }

    fun isValidNickname(nickname: String): Boolean = NICKNAME_REGEX.matches(nickname.trim())
}

@Keep
data class BadgeCatalogEntry(
    val badgeId: String,
    val title: String,
    val description: String,
    val iconKey: String
)

object BadgeCatalog {
    const val BADGE_ADMIN = "admin"
    const val BADGE_LISTENER_100 = "listener_100"

    val PRESETS: List<BadgeCatalogEntry> = listOf(
        BadgeCatalogEntry(
            badgeId = BADGE_ADMIN,
            title = "Главный администратор",
            description = "Управление платформой, модерация никнеймов и выдача значков.",
            iconKey = "shield_crown"
        ),
        BadgeCatalogEntry(
            badgeId = BADGE_LISTENER_100,
            title = "100 прослушиваний",
            description = "Прослушано 100 треков полностью (95%+ без перемотки вперёд).",
            iconKey = "headphones_100"
        ),
        BadgeCatalogEntry(
            badgeId = "founder",
            title = "Основатель волны",
            description = "Особый знак первых участников Azi Player.",
            iconKey = "diamond"
        ),
        BadgeCatalogEntry(
            badgeId = "audiophile",
            title = "Аудиофил",
            description = "Выдаётся за тонкий вкус и преданность качественному звуку.",
            iconKey = "waveform"
        ),
        BadgeCatalogEntry(
            badgeId = "curator",
            title = "Куратор",
            description = "Признанный собиратель музыкальных подборок.",
            iconKey = "vinyl"
        ),
        BadgeCatalogEntry(
            badgeId = "creator",
            title = "Автор",
            description = "Создатель музыкального контента и обложек.",
            iconKey = "spark"
        )
    )

    fun presetOrDefault(
        badgeId: String,
        customTitle: String? = null,
        customDesc: String? = null,
        customIcon: String? = null
    ): BadgeCatalogEntry {
        val found = PRESETS.firstOrNull { it.badgeId == badgeId }
        if (found != null) return found
        return BadgeCatalogEntry(
            badgeId = badgeId,
            title = customTitle?.takeIf { it.isNotBlank() } ?: badgeId.replace('_', ' ').replaceFirstChar { it.uppercase() },
            description = customDesc?.takeIf { it.isNotBlank() } ?: "Выдано главным администратором.",
            iconKey = customIcon?.takeIf { it.isNotBlank() } ?: "award"
        )
    }
}

@Keep
@IgnoreExtraProperties
data class PublicProfile(
    @DocumentId val id: String = "",
    val uid: String = "",
    val displayName: String = "",
    val bio: String? = null,
    val primaryNickname: String? = null,
    val primaryNicknameLower: String? = null,
    val extraNicknames: List<String> = emptyList(),
    val searchableNicknames: List<String> = emptyList(),
    val badges: List<String> = emptyList(),
    val isAdmin: Boolean = false,
    val avatarUpdatedAt: Long? = null,
    val bannerKind: String = "none",
    val bannerUpdatedAt: Long? = null,
    val bannerMimeType: String? = null,
    val fullListensCount: Long = 0L,
    val isDiscoverable: Boolean = true,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null
) {
    fun toBridgeMap(
        badgeGrants: List<ProfileBadgeGrant> = emptyList(),
        avatarBytes: ByteArray? = null,
        bannerBytes: ByteArray? = null
    ): Map<String, Any?> {
        val resolvedBadges = badges.map { badgeId ->
            val grant = badgeGrants.firstOrNull { it.badgeId == badgeId }
            val meta = BadgeCatalog.presetOrDefault(
                badgeId = badgeId,
                customTitle = grant?.title,
                customDesc = grant?.description,
                customIcon = grant?.iconKey
            )
            mapOf(
                "badgeId" to meta.badgeId,
                "title" to meta.title,
                "description" to meta.description,
                "iconKey" to meta.iconKey,
                "grantedAtMs" to (grant?.createdAt?.toDate()?.time ?: 0L)
            )
        }
        return mapOf(
            "uid" to uid,
            "displayName" to displayName,
            "bio" to (bio ?: ""),
            "primaryNickname" to primaryNickname,
            "extraNicknames" to extraNicknames,
            "badges" to badges,
            "badgeDetails" to resolvedBadges,
            "isAdmin" to isAdmin,
            "avatarUpdatedAt" to (avatarUpdatedAt ?: 0L),
            "bannerKind" to bannerKind,
            "bannerUpdatedAt" to (bannerUpdatedAt ?: 0L),
            "bannerMimeType" to bannerMimeType,
            "fullListensCount" to fullListensCount,
            "avatarBytes" to avatarBytes,
            "bannerBytes" to if (bannerKind == "image") bannerBytes else null,
            "hasVideoBanner" to (bannerKind == "video" && bannerBytes != null && bannerBytes.isNotEmpty())
        )
    }

    companion object {
        fun buildInitialCreateMap(
            uid: String,
            displayName: String,
            isChiefAdmin: Boolean
        ): Map<String, Any> {
            val safeName = displayName.trim().ifBlank { "Слушатель" }.take(64)
            return hashMapOf(
                "uid" to uid,
                "displayName" to safeName,
                "extraNicknames" to emptyList<String>(),
                "searchableNicknames" to emptyList<String>(),
                "badges" to if (isChiefAdmin) listOf(BadgeCatalog.BADGE_ADMIN) else emptyList(),
                "isAdmin" to isChiefAdmin,
                "bannerKind" to "none",
                "fullListensCount" to 0L,
                "isDiscoverable" to true,
                "createdAt" to FieldValue.serverTimestamp(),
                "updatedAt" to FieldValue.serverTimestamp()
            )
        }
    }
}

@Keep
@IgnoreExtraProperties
data class ProfileBadgeGrant(
    @DocumentId val id: String = "",
    val badgeId: String = "",
    val title: String = "",
    val description: String = "",
    val iconKey: String = "award",
    val grantedByUid: String = "",
    @ServerTimestamp val createdAt: Timestamp? = null
)

@Keep
@IgnoreExtraProperties
data class NicknameRequest(
    @DocumentId val id: String = "",
    val requesterUid: String = "",
    val requesterDisplayName: String = "",
    val requestedNickname: String = "",
    val requestedNicknameLower: String = "",
    val kind: String = "primary",
    val requestReason: String? = null,
    val status: String = "pending",
    val rejectionReason: String? = null,
    val reviewedByUid: String? = null,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "requesterUid" to requesterUid,
        "requesterDisplayName" to requesterDisplayName,
        "requestedNickname" to requestedNickname,
        "kind" to kind,
        "requestReason" to (requestReason ?: ""),
        "status" to status,
        "rejectionReason" to (rejectionReason ?: ""),
        "createdAtMs" to (createdAt?.toDate()?.time ?: 0L),
        "updatedAtMs" to (updatedAt?.toDate()?.time ?: 0L)
    )
}

data class ProfileMediaPayload(
    val uid: String,
    val avatarBytes: ByteArray? = null,
    val avatarMimeType: String? = null,
    val bannerBytes: ByteArray? = null,
    val bannerKind: String = "none",
    val bannerMimeType: String? = null,
    val bannerWidth: Int = 0,
    val bannerHeight: Int = 0,
    val bannerDurationMs: Int = 0
)
