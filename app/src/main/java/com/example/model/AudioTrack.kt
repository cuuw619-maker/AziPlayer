package com.example.model

import androidx.compose.runtime.Immutable

@Immutable
data class AudioTrack(
    val id: Long,
    val contentUri: String,
    val title: String,
    val artist: String,
    val album: String,
    val durationMs: Long,
    val albumArtUri: String?
) {
    val trackKey: String get() = id.toString()
}
