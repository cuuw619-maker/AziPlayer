package com.example.data

import com.example.rust.AziNativeCore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

data class SyncLrcFetchResult(
    val ok: Boolean,
    val sourceTrack: String,
    val sourceArtist: String,
    val parsedJson: String,
    val error: String? = null
)

/**
 * Fetches word-level karaoke lyrics exclusively from SyncLRC (`https://api.synclrc.dev`)
 * and parses `<mm:ss.xx>` Enhanced LRC timestamps natively inside Rust (`AziNativeCore`).
 */
class SyncLrcClient {

    suspend fun fetchWordSyncedLyrics(
        titleRaw: String,
        artistRaw: String,
        albumRaw: String,
        durationMs: Long
    ): SyncLrcFetchResult = withContext(Dispatchers.IO) {
        val cleanTitle = cleanTrackMetadata(titleRaw)
        val cleanArtist = cleanTrackMetadata(artistRaw)
            .takeUnless {
                it.equals("<unknown>", ignoreCase = true) ||
                    it.equals("unknown", ignoreCase = true) ||
                    it.equals("неизвестный исполнитель", ignoreCase = true)
            }
            .orEmpty()
        val cleanAlbum = cleanTrackMetadata(albumRaw)
            .takeUnless { it.equals("<unknown>", ignoreCase = true) }
            .orEmpty()

        if (cleanTitle.isBlank()) {
            return@withContext SyncLrcFetchResult(
                ok = false,
                sourceTrack = titleRaw,
                sourceArtist = artistRaw,
                parsedJson = """{"mode":"plain","lines":[]}""",
                error = "Название трека не указано."
            )
        }

        // 1. Direct query to SyncLRC /lyrics (karaoke format=lrc)
        val directPayload = queryLyricsEndpoint(
            track = cleanTitle,
            artist = cleanArtist,
            album = cleanAlbum,
            durationSec = (durationMs / 1000L).takeIf { it > 0L }
        )

        var resolved = directPayload?.let { parseApiBodyToParsedResult(it, cleanTitle, cleanArtist, durationMs) }
        if (resolved != null && hasNonEmptyLines(resolved.parsedJson)) {
            return@withContext resolved
        }

        // 2. Fallback via SyncLRC /search?q=... by track title
        val searchQuery = if (cleanArtist.isNotBlank()) "$cleanTitle $cleanArtist" else cleanTitle
        val candidates = querySearchEndpoint(searchQuery).ifEmpty {
            if (cleanArtist.isNotBlank()) querySearchEndpoint(cleanTitle) else emptyList()
        }

        for (candidate in candidates.take(4)) {
            val cTrack = candidate.optString("trackName")
                .ifBlank { candidate.optString("track") }
                .ifBlank { candidate.optString("name") }
                .ifBlank { cleanTitle }
            val cArtist = candidate.optString("artistName")
                .ifBlank { candidate.optString("artist") }
                .ifBlank { cleanArtist }

            // Check if candidate already embeds lyrics
            val inlineParsed = parseApiBodyToParsedResult(
                candidate.toString(),
                cTrack,
                cArtist,
                durationMs
            )
            if (inlineParsed != null && hasNonEmptyLines(inlineParsed.parsedJson)) {
                return@withContext inlineParsed
            }

            val hit = queryLyricsEndpoint(
                track = cTrack,
                artist = cArtist,
                album = candidate.optString("albumName", ""),
                durationSec = candidate.optLong("duration", 0L).takeIf { it > 0L }
            )
            resolved = hit?.let { parseApiBodyToParsedResult(it, cTrack, cArtist, durationMs) }
            if (resolved != null && hasNonEmptyLines(resolved.parsedJson)) {
                return@withContext resolved
            }
        }

        SyncLrcFetchResult(
            ok = false,
            sourceTrack = cleanTitle,
            sourceArtist = cleanArtist,
            parsedJson = """{"mode":"plain","lines":[]}""",
            error = "Текст не найден в SyncLRC для «$cleanTitle»."
        )
    }

    private fun queryLyricsEndpoint(
        track: String,
        artist: String,
        album: String,
        durationSec: Long?
    ): String? {
        val params = buildString {
            append("?track=").append(enc(track))
            if (artist.isNotBlank()) append("&artist=").append(enc(artist))
            if (album.isNotBlank()) append("&album=").append(enc(album))
            if (durationSec != null && durationSec > 0L) append("&duration=").append(durationSec)
            append("&type=karaoke&format=lrc")
        }
        return httpGet("$BASE_URL/lyrics$params")
    }

    private fun querySearchEndpoint(query: String): List<JSONObject> {
        val body = httpGet("$BASE_URL/search?q=${enc(query)}&limit=5") ?: return emptyList()
        val trimmed = body.trim()
        val arr = when {
            trimmed.startsWith("[") -> runCatching { JSONArray(trimmed) }.getOrNull()
            trimmed.startsWith("{") -> {
                val obj = runCatching { JSONObject(trimmed) }.getOrNull() ?: return emptyList()
                obj.optJSONArray("results")
                    ?: obj.optJSONArray("tracks")
                    ?: obj.optJSONArray("items")
                    ?: obj.optJSONArray("data")
            }
            else -> null
        } ?: return emptyList()

        val out = ArrayList<JSONObject>(arr.length())
        for (i in 0 until arr.length()) {
            arr.optJSONObject(i)?.let { out.add(it) }
        }
        return out
    }

    private fun parseApiBodyToParsedResult(
        body: String,
        defaultTrack: String,
        defaultArtist: String,
        durationMs: Long
    ): SyncLrcFetchResult? {
        val trimmed = body.trim()
        if (trimmed.isEmpty()) return null

        var lrcText = ""
        var plainText = ""
        var resolvedTrack = defaultTrack
        var resolvedArtist = defaultArtist

        if (trimmed.startsWith("{")) {
            val obj = runCatching { JSONObject(trimmed) }.getOrNull() ?: return null
            if (obj.has("error") && obj.optString("karaoke").isBlank() && obj.optString("lyrics").isBlank()) {
                return null
            }
            resolvedTrack = obj.optString("trackName")
                .ifBlank { obj.optString("track") }
                .ifBlank { defaultTrack }
            resolvedArtist = obj.optString("artistName")
                .ifBlank { obj.optString("artist") }
                .ifBlank { defaultArtist }

            lrcText = listOf(
                obj.optString("karaoke"),
                obj.optString("karaokeLyrics"),
                obj.optString("syncedLyrics"),
                obj.optString("synced"),
                obj.optString("lrc"),
                obj.optString("lyrics")
            ).firstOrNull { it.isNotBlank() && it != "null" }.orEmpty()

            plainText = listOf(
                obj.optString("plainLyrics"),
                obj.optString("plain"),
                obj.optString("unsyncedLyrics")
            ).firstOrNull { it.isNotBlank() && it != "null" }.orEmpty()
        } else {
            lrcText = trimmed
        }

        if (lrcText.isBlank() && plainText.isBlank()) return null

        val parsedJson = AziNativeCore.parseSyncLrc(lrcText, plainText, durationMs)
        return SyncLrcFetchResult(
            ok = hasNonEmptyLines(parsedJson),
            sourceTrack = resolvedTrack,
            sourceArtist = resolvedArtist,
            parsedJson = parsedJson
        )
    }

    private fun hasNonEmptyLines(parsedJson: String): Boolean {
        val obj = runCatching { JSONObject(parsedJson) }.getOrNull() ?: return false
        val lines = obj.optJSONArray("lines") ?: return false
        return lines.length() > 0
    }

    private fun httpGet(urlStr: String): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 9_000
                readTimeout = 10_000
                setRequestProperty("Accept", "application/json, text/plain;q=0.9")
                setRequestProperty("User-Agent", "AziPlayer/2.0 (Android; SyncLRC)")
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else return null
            stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun cleanTrackMetadata(raw: String): String {
        return raw
            .replace(Regex("\\.(mp3|flac|m4a|wav|ogg|aac|opus)$", RegexOption.IGNORE_CASE), "")
            .replace(Regex("\\s*\\((Official|Lyric|Audio|Visualizer|HD).*?\\)", RegexOption.IGNORE_CASE), "")
            .replace(Regex("\\s*\\[(Official|Lyric|Audio|Visualizer|HD).*?\\]", RegexOption.IGNORE_CASE), "")
            .trim()
    }

    private fun enc(value: String): String = URLEncoder.encode(value, "UTF-8")

    companion object {
        private const val BASE_URL = "https://api.synclrc.dev"
    }
}
