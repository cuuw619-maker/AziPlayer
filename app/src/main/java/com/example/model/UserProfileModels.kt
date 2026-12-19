package com.example.model

import androidx.annotation.Keep
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentId
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.IgnoreExtraProperties
import com.google.firebase.firestore.ServerTimestamp

object ChiefAdminConfig {
    const val CHIEF_ADMIN_EMAIL = "leonidleon582@gmail.com"
    const val MAX_EXTRA_NICKNAMES_REGULAR = 5

    val DEFAULT_NICKNAME_REGEX = Regex("^[a-zA-Z0-9_]{4,12}$")
    val SHORT_NICKNAME_REGEX = Regex("^[a-zA-Z0-9_]{3,16}$")
    val ADMIN_NICKNAME_REGEX = Regex("^[a-zA-Z0-9_]{3,24}$")

    fun isChiefAdminEmail(email: String?, emailVerified: Boolean): Boolean {
        return emailVerified && email?.trim()?.equals(CHIEF_ADMIN_EMAIL, ignoreCase = true) == true
    }

    fun validateNicknameForUser(
        nickname: String,
        isChiefAdmin: Boolean,
        shortNicknameAllowed: Boolean
    ): String? {
        val clean = nickname.trim().removePrefix("@")
        if (isChiefAdmin) {
            return if (ADMIN_NICKNAME_REGEX.matches(clean)) null
            else "От 3 до 24 символов: латиница (A–Z), цифры и _."
        }
        if (shortNicknameAllowed) {
            return if (SHORT_NICKNAME_REGEX.matches(clean)) null
            else "С доступом к коротким никам допустимо от 3 до 16 символов (A–Z, 0–9, _)."
        }
        return if (DEFAULT_NICKNAME_REGEX.matches(clean)) null
        else "Без доступа к коротким никам допустимо от 4 до 12 символов (A–Z, 0–9, _). Сначала запросите доступ к 3+ символам."
    }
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
            description = "Управление платформой, модерация никнеймов, медиа и значков.",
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
        ),
        BadgeCatalogEntry(
            badgeId = "co_author",
            title = "Соавтор",
            description = "Участвовал в создании, идеях или развитии Azi Player.",
            iconKey = "co_author"
        ),
        BadgeCatalogEntry(
            badgeId = "first_user",
            title = "Первый пользователь",
            description = "Один из самых первых слушателей раннего релиза Azi Player.",
            iconKey = "first_user"
        ),
        BadgeCatalogEntry(
            badgeId = "beta_tester",
            title = "Тестировщик",
            description = "Помогает находить ошибки и проверять новые версии приложения.",
            iconKey = "bug_shield"
        ),
        BadgeCatalogEntry(
            badgeId = "lyricist",
            title = "Автор текстов",
            description = "Добавляет и выверяет точные синхронизированные тексты песен.",
            iconKey = "lyrics"
        ),
        BadgeCatalogEntry(
            badgeId = "supporter",
            title = "Поддержка",
            description = "Особая благодарность за помощь сообществу и обратную связь.",
            iconKey = "heart_ring"
        ),
        BadgeCatalogEntry(
            badgeId = "meloman",
            title = "Меломан",
            description = "Собрал яркую коллекцию жанров и открывает новые треки.",
            iconKey = "music_note"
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
            title = customTitle?.takeIf { it.isNotBlank() }
                ?: badgeId.replace('_', ' ').replaceFirstChar { it.uppercase() },
            description = customDesc?.takeIf { it.isNotBlank() }
                ?: "Выдано главным администратором.",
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
    val verified: Boolean = false,
    val shortNicknameAllowed: Boolean = false,
    val hasPendingMedia: Boolean = false,
    val pendingMediaType: String = "none",
    val pendingMediaRejectedReason: String? = null,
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
        bannerBytes: ByteArray? = null,
        pendingAvatarBytes: ByteArray? = null,
        pendingBannerBytes: ByteArray? = null,
        pendingBannerKind: String? = null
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
            "verified" to (verified || isAdmin),
            "shortNicknameAllowed" to (shortNicknameAllowed || isAdmin),
            "hasPendingMedia" to hasPendingMedia,
            "pendingMediaType" to pendingMediaType,
            "pendingMediaRejectedReason" to (pendingMediaRejectedReason ?: ""),
            "avatarUpdatedAt" to (avatarUpdatedAt ?: 0L),
            "bannerKind" to bannerKind,
            "bannerUpdatedAt" to (bannerUpdatedAt ?: 0L),
            "bannerMimeType" to bannerMimeType,
            "fullListensCount" to fullListensCount,
            "avatarBytes" to avatarBytes,
            "bannerBytes" to if (bannerKind == "image") bannerBytes else null,
            "hasVideoBanner" to (bannerKind == "video" && bannerBytes != null && bannerBytes.isNotEmpty()),
            "pendingAvatarBytes" to pendingAvatarBytes,
            "pendingBannerBytes" to pendingBannerBytes,
            "pendingBannerKind" to (pendingBannerKind ?: "none")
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
                "verified" to isChiefAdmin,
                "shortNicknameAllowed" to isChiefAdmin,
                "hasPendingMedia" to false,
                "pendingMediaType" to "none",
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

@Keep
@IgnoreExtraProperties
data class ShortNicknameAccessRequest(
    @DocumentId val id: String = "",
    val requesterUid: String = "",
    val requesterDisplayName: String = "",
    val reason: String = "",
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
        "reason" to reason,
        "status" to status,
        "rejectionReason" to (rejectionReason ?: ""),
        "createdAtMs" to (createdAt?.toDate()?.time ?: 0L)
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

data class PendingProfileMediaItem(
    val uid: String,
    val requesterDisplayName: String,
    val hasAvatar: Boolean,
    val avatarBytes: ByteArray? = null,
    val avatarMimeType: String? = null,
    val hasBanner: Boolean,
    val bannerKind: String = "none",
    val bannerBytes: ByteArray? = null,
    val bannerMimeType: String? = null,
    val bannerWidth: Int = 0,
    val bannerHeight: Int = 0,
    val bannerDurationMs: Int = 0,
    val updatedAtMs: Long = 0L
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "uid" to uid,
        "requesterDisplayName" to requesterDisplayName,
        "hasAvatar" to hasAvatar,
        "avatarBytes" to avatarBytes,
        "hasBanner" to hasBanner,
        "bannerKind" to bannerKind,
        "bannerBytes" to bannerBytes,
        "bannerMimeType" to bannerMimeType,
        "updatedAtMs" to updatedAtMs
    )
}
