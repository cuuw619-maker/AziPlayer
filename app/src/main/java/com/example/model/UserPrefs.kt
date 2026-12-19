package com.example.model

import androidx.annotation.Keep
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentId
import com.google.firebase.firestore.IgnoreExtraProperties
import com.google.firebase.firestore.ServerTimestamp

@Keep
@IgnoreExtraProperties
data class UserPrefs(
    @DocumentId val id: String = "",
    val userId: String = "",
    val darkTheme: Boolean = true,
    val accentPalette: String = DEFAULT_ACCENT_PALETTE,
    val favoriteTrackKeys: List<String> = emptyList(),
    val lastTrackKey: String? = null,
    val lastPositionMs: Long = 0L,
    @ServerTimestamp val createdAt: Timestamp? = null,
    @ServerTimestamp val updatedAt: Timestamp? = null
) {
    companion object {
        const val DEFAULT_ACCENT_PALETTE = "platinum"
        val SUPPORTED_PALETTES = setOf(
            "platinum",
            "champagne",
            "rosewood",
            "indigo",
            "slate",
            "sage",
            "emerald",
            // Legacy compatibility ids
            "crimson",
            "cobalt",
            "amber",
            "graphite",
            "plum"
        )
        private val HEX_COLOR_REGEX = Regex("^#[0-9a-f]{6}$")

        fun normalizePalette(raw: String?): String {
            val clean = raw?.trim()?.lowercase().orEmpty()
            return if (clean in SUPPORTED_PALETTES || HEX_COLOR_REGEX.matches(clean)) {
                clean
            } else {
                DEFAULT_ACCENT_PALETTE
            }
        }
    }
}
