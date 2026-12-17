package com.example.model

data class AudioTrack(
    val id: Long,
    val contentUri: String,
    val title: String,
    val artist: String,
    val album: String,
    val durationMs: Long,
    val albumArtUri: String?,
    val mimeType: String = "",
    val bitrateKbps: Int = 0
) {
    val trackKey: String get() = id.toString()

    val qualityLabel: String
        get() {
            val mime = mimeType.lowercase()
            val codec = when {
                mime.contains("flac") -> "FLAC"
                mime.contains("alac") -> "ALAC"
                mime.contains("wav") || mime.contains("x-wav") -> "WAV"
                mime.contains("opus") -> "OPUS"
                mime.contains("ogg") || mime.contains("vorbis") -> "OGG"
                mime.contains("mp4") || mime.contains("aac") || mime.contains("m4a") -> "AAC"
                mime.contains("mpeg") || mime.contains("mp3") -> "MP3"
                else -> "AZI AUDIO"
            }
            return if (bitrateKbps > 0 && codec !in setOf("FLAC", "ALAC", "WAV")) {
                "$codec · ${bitrateKbps} kbps"
            } else {
                codec
            }
        }
}
