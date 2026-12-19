package com.example.data

import com.example.rust.AziNativeCore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest

data class SyncLrcFetchResult(
    val ok: Boolean,
    val sourceTrack: String,
    val sourceArtist: String,
    val parsedJson: String,
    val sourceName: String = "SyncLRC",
    val error: String? = null
)

/**
 * Multi-source lyrics waterfall prioritizing word-synced (`karaoke`) lyrics:
 *  1. SyncLRC (`https://api.synclrc.dev`) — word-level Enhanced LRC
 *  2. NetEase Cloud Music (`music.163.com`) — YRC word-level karaoke & LRC
 *  3. LRCLIB (`https://lrclib.net/api`) — synced LRC & plain lyrics
 * Includes optional offline disk caching.
 */
class SyncLrcClient(private val cacheDir: File? = null) {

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

        // Check offline disk cache first (only accept karaoke immediately; otherwise try upgrading if network available)
        val cached = readCachedResult(cleanTitle, cleanArtist)
        if (cached != null && modeOf(cached.parsedJson) == "karaoke") {
            return@withContext cached
        }

        var best: SyncLrcFetchResult? = cached

        // 1. SyncLRC (highest priority for word-synced karaoke)
        val syncLrcHit = fetchFromSyncLrc(cleanTitle, cleanArtist, cleanAlbum, durationMs)
        if (syncLrcHit != null) {
            if (isBetterLyrics(syncLrcHit.parsedJson, best?.parsedJson)) {
                best = syncLrcHit
            }
            if (modeOf(best?.parsedJson) == "karaoke") {
                writeCachedResult(cleanTitle, cleanArtist, best!!)
                return@withContext best!!
            }
        }

        // 2. NetEase YRC / LRC (great word-synced karaoke coverage)
        val neteaseHit = fetchFromNetEase(cleanTitle, cleanArtist, durationMs)
        if (neteaseHit != null) {
            if (isBetterLyrics(neteaseHit.parsedJson, best?.parsedJson)) {
                best = neteaseHit
            }
            if (modeOf(best?.parsedJson) == "karaoke") {
                writeCachedResult(cleanTitle, cleanArtist, best!!)
                return@withContext best!!
            }
        }

        // 3. LRCLIB (broad synced & plain catalog)
        val lrclibHit = fetchFromLrclib(cleanTitle, cleanArtist, cleanAlbum, durationMs)
        if (lrclibHit != null && isBetterLyrics(lrclibHit.parsedJson, best?.parsedJson)) {
            best = lrclibHit
        }

        if (best != null && hasNonEmptyLines(best.parsedJson)) {
            writeCachedResult(cleanTitle, cleanArtist, best)
            return@withContext best
        }

        SyncLrcFetchResult(
            ok = false,
            sourceTrack = cleanTitle,
            sourceArtist = cleanArtist,
            parsedJson = """{"mode":"plain","lines":[]}""",
            error = "Текст не найден для «$cleanTitle» (SyncLRC, NetEase, LRCLIB)."
        )
    }

    fun getCacheSizeBytes(): Long {
        val dir = cacheDir ?: return 0L
        if (!dir.exists()) return 0L
        return dir.listFiles()?.sumOf { it.length() } ?: 0L
    }

    fun clearCache(): Int {
        val dir = cacheDir ?: return 0
        if (!dir.exists()) return 0
        var removed = 0
        dir.listFiles()?.forEach { f ->
            if (f.delete()) removed++
        }
        return removed
    }

    private fun fetchFromSyncLrc(
        cleanTitle: String,
        cleanArtist: String,
        cleanAlbum: String,
        durationMs: Long
    ): SyncLrcFetchResult? {
        val directPayload = queryLyricsEndpoint(
            track = cleanTitle,
            artist = cleanArtist,
            album = cleanAlbum,
            durationSec = (durationMs / 1000L).takeIf { it > 0L }
        )
        var best = directPayload?.let { parseApiBodyToParsedResult(it, cleanTitle, cleanArtist, durationMs, "SyncLRC") }
        if (best != null && modeOf(best.parsedJson) == "karaoke") {
            return best
        }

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

            val inlineParsed = parseApiBodyToParsedResult(
                candidate.toString(),
                cTrack,
                cArtist,
                durationMs,
                "SyncLRC"
            )
            if (inlineParsed != null && isBetterLyrics(inlineParsed.parsedJson, best?.parsedJson)) {
                best = inlineParsed
                if (modeOf(best.parsedJson) == "karaoke") return best
            }

            val hit = queryLyricsEndpoint(
                track = cTrack,
                artist = cArtist,
                album = candidate.optString("albumName", ""),
                durationSec = candidate.optLong("duration", 0L).takeIf { it > 0L }
            )
            val resolved = hit?.let { parseApiBodyToParsedResult(it, cTrack, cArtist, durationMs, "SyncLRC") }
            if (resolved != null && isBetterLyrics(resolved.parsedJson, best?.parsedJson)) {
                best = resolved
                if (modeOf(best.parsedJson) == "karaoke") return best
            }
        }
        return best
    }

    private fun fetchFromNetEase(
        cleanTitle: String,
        cleanArtist: String,
        durationMs: Long
    ): SyncLrcFetchResult? {
        val q = if (cleanArtist.isNotBlank()) "$cleanTitle $cleanArtist" else cleanTitle
        val searchBody = httpGet(
            "https://music.163.com/api/search/get?s=${enc(q)}&type=1&limit=4",
            extraHeaders = mapOf("Referer" to "https://music.163.com/")
        ) ?: return null
        val songs = runCatching {
            JSONObject(searchBody).optJSONObject("result")?.optJSONArray("songs")
        }.getOrNull() ?: return null

        var best: SyncLrcFetchResult? = null
        for (i in 0 until minOf(songs.length(), 3)) {
            val song = songs.optJSONObject(i) ?: continue
            val songId = song.optLong("id", 0L)
            if (songId <= 0L) continue
            val songName = song.optString("name", cleanTitle).ifBlank { cleanTitle }
            val songArtist = song.optJSONArray("artists")
                ?.optJSONObject(0)
                ?.optString("name", cleanArtist)
                ?.ifBlank { cleanArtist } ?: cleanArtist

            val lyricBody = httpGet(
                "https://music.163.com/api/song/lyric?id=$songId&lv=1&kv=1&yv=1&tv=1",
                extraHeaders = mapOf("Referer" to "https://music.163.com/")
            ) ?: continue
            val lObj = runCatching { JSONObject(lyricBody) }.getOrNull() ?: continue
            val yrc = lObj.optJSONObject("yrc")?.optString("lyric", "").orEmpty()
            val lrc = lObj.optJSONObject("lrc")?.optString("lyric", "").orEmpty()
            val klyric = lObj.optJSONObject("klyric")?.optString("lyric", "").orEmpty()

            val candidateRaw = listOf(yrc, klyric, lrc).firstOrNull { it.isNotBlank() }.orEmpty()
            if (candidateRaw.isBlank()) continue
            val parsedJson = AziNativeCore.parseSyncLrc(candidateRaw, "", durationMs)
            if (!hasNonEmptyLines(parsedJson)) continue
            val result = SyncLrcFetchResult(
                ok = true,
                sourceTrack = songName,
                sourceArtist = songArtist,
                parsedJson = parsedJson,
                sourceName = "NetEase"
            )
            if (isBetterLyrics(result.parsedJson, best?.parsedJson)) {
                best = result
                if (modeOf(best.parsedJson) == "karaoke") return best
            }
        }
        return best
    }

    private fun fetchFromLrclib(
        cleanTitle: String,
        cleanArtist: String,
        cleanAlbum: String,
        durationMs: Long
    ): SyncLrcFetchResult? {
        val params = buildString {
            append("?track_name=").append(enc(cleanTitle))
            if (cleanArtist.isNotBlank()) append("&artist_name=").append(enc(cleanArtist))
            if (cleanAlbum.isNotBlank()) append("&album_name=").append(enc(cleanAlbum))
            val durSec = durationMs / 1000L
            if (durSec > 0L) append("&duration=").append(durSec)
        }
        val direct = httpGet("$LRCLIB_BASE/get$params")
        var best = direct?.let { parseApiBodyToParsedResult(it, cleanTitle, cleanArtist, durationMs, "LRCLIB") }
        if (best != null && modeOf(best.parsedJson) == "karaoke") return best

        val q = if (cleanArtist.isNotBlank()) "$cleanTitle $cleanArtist" else cleanTitle
        val searchBody = httpGet("$LRCLIB_BASE/search?q=${enc(q)}") ?: return best
        val arr = runCatching { JSONArray(searchBody) }.getOrNull() ?: return best
        for (i in 0 until minOf(arr.length(), 4)) {
            val item = arr.optJSONObject(i) ?: continue
            val hit = parseApiBodyToParsedResult(
                item.toString(),
                item.optString("trackName", cleanTitle),
                item.optString("artistName", cleanArtist),
                durationMs,
                "LRCLIB"
            )
            if (hit != null && isBetterLyrics(hit.parsedJson, best?.parsedJson)) {
                best = hit
                if (modeOf(best.parsedJson) == "karaoke") return best
            }
        }
        return best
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
        durationMs: Long,
        sourceName: String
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
        if (!hasNonEmptyLines(parsedJson)) return null
        return SyncLrcFetchResult(
            ok = true,
            sourceTrack = resolvedTrack,
            sourceArtist = resolvedArtist,
            parsedJson = parsedJson,
            sourceName = sourceName
        )
    }

    private fun modeRank(mode: String?): Int = when (mode) {
        "karaoke" -> 3
        "synced" -> 2
        "plain" -> 1
        else -> 0
    }

    private fun modeOf(parsedJson: String?): String {
        if (parsedJson.isNullOrBlank()) return ""
        return runCatching { JSONObject(parsedJson).optString("mode", "") }.getOrDefault("")
    }

    private fun isBetterLyrics(candidateJson: String, currentBestJson: String?): Boolean {
        if (!hasNonEmptyLines(candidateJson)) return false
        if (currentBestJson == null || !hasNonEmptyLines(currentBestJson)) return true
        return modeRank(modeOf(candidateJson)) > modeRank(modeOf(currentBestJson))
    }

    private fun hasNonEmptyLines(parsedJson: String): Boolean {
        val obj = runCatching { JSONObject(parsedJson) }.getOrNull() ?: return false
        val lines = obj.optJSONArray("lines") ?: return false
        return lines.length() > 0
    }

    private fun cacheFile(title: String, artist: String): File? {
        val dir = cacheDir ?: return null
        val key = "${title.lowercase().trim()}|${artist.lowercase().trim()}"
        val digest = MessageDigest.getInstance("SHA-256").digest(key.toByteArray(Charsets.UTF_8))
        val hex = digest.take(16).joinToString("") { "%02x".format(it) }
        return File(dir, "$hex.json")
    }

    private fun readCachedResult(title: String, artist: String): SyncLrcFetchResult? {
        val f = cacheFile(title, artist) ?: return null
        if (!f.exists()) return null
        return runCatching {
            val obj = JSONObject(f.readText(Charsets.UTF_8))
            val parsed = obj.optString("parsedJson", "")
            if (!hasNonEmptyLines(parsed)) return null
            SyncLrcFetchResult(
                ok = true,
                sourceTrack = obj.optString("sourceTrack", title),
                sourceArtist = obj.optString("sourceArtist", artist),
                parsedJson = parsed,
                sourceName = obj.optString("sourceName", "Cache")
            )
        }.getOrNull()
    }

    private fun writeCachedResult(title: String, artist: String, result: SyncLrcFetchResult) {
        val dir = cacheDir ?: return
        runCatching {
            if (!dir.exists()) dir.mkdirs()
            val f = cacheFile(title, artist) ?: return
            val obj = JSONObject().apply {
                put("sourceTrack", result.sourceTrack)
                put("sourceArtist", result.sourceArtist)
                put("sourceName", result.sourceName)
                put("parsedJson", result.parsedJson)
                put("cachedAtMs", System.currentTimeMillis())
            }
            f.writeText(obj.toString(), Charsets.UTF_8)
        }
    }

    private fun httpGet(
        urlStr: String,
        extraHeaders: Map<String, String> = emptyMap()
    ): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 7_500
                readTimeout = 8_500
                setRequestProperty("Accept", "application/json, text/plain;q=0.9")
                setRequestProperty("User-Agent", "AziPlayer/0.3-alpha (Android; Lyrics)")
                extraHeaders.forEach { (k, v) -> setRequestProperty(k, v) }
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
        private const val LRCLIB_BASE = "https://lrclib.net/api"
    }
}
