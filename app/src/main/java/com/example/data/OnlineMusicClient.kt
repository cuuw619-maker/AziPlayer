package com.example.data

import android.content.Context
import com.example.model.AudioTrack
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs

data class OnlineTrackResult(
    val trackId: String,
    val title: String,
    val artist: String,
    val album: String,
    val durationMs: Long,
    val artworkUrl: String?,
    val streamUrl: String,
    val source: String // youtube | audius | jamendo
) {
    fun toAudioTrack(resolvedStreamUrl: String = streamUrl): AudioTrack {
        val numericId = -abs("${source}:$trackId".hashCode().toLong()).let {
            if (it == 0L) -1L else it
        }
        return AudioTrack(
            id = numericId,
            contentUri = resolvedStreamUrl,
            title = title,
            artist = artist,
            album = album,
            durationMs = durationMs,
            albumArtUri = artworkUrl,
            mimeType = if (source == "youtube") "audio/mp4" else "audio/mpeg",
            bitrateKbps = when (source) {
                "audius" -> 320
                "youtube" -> 160
                else -> 192
            }
        )
    }

    fun toBridgeMap(): Map<String, Any?> {
        val numericId = -abs("${source}:$trackId".hashCode().toLong()).let {
            if (it == 0L) -1L else it
        }
        val totalSec = (durationMs / 1000L).coerceAtLeast(0L)
        val durationLabel = "%d:%02d".format(totalSec / 60L, totalSec % 60L)
        return mapOf(
            "trackKey" to numericId.toString(),
            "onlineId" to trackId,
            "title" to title,
            "artist" to artist,
            "album" to album,
            "durationMs" to durationMs,
            "durationLabel" to durationLabel,
            "albumArtUri" to artworkUrl,
            "streamUrl" to streamUrl,
            "source" to source,
            "qualityLabel" to when (source) {
                "youtube" -> "YOUTUBE · STREAM"
                "audius" -> "AUDIUS · STREAM"
                else -> "JAMENDO · CC"
            }
        )
    }
}

/**
 * Multi-source online music client (zero required API keys):
 * - YouTube audio search & resolution via public Piped / Invidious instances
 * - Audius Discovery API (full tracks, zero key)
 * - Optional Jamendo API v3 (enabled when JAMENDO_CLIENT_ID is provided)
 */
class OnlineMusicClient(private val context: Context) {

    private val prefs by lazy {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    @Volatile
    private var cachedAudiusHost: String? = null

    @Volatile
    private var preferredPipedHost: String? = null

    private data class CachedStream(val url: String, val expiresAtMs: Long)
    private val youtubeStreamCache = ConcurrentHashMap<String, CachedStream>()

    fun getJamendoClientId(): String {
        val override = prefs.getString(KEY_JAMENDO_ID, null)?.trim().orEmpty()
        if (override.isNotEmpty()) return override
        return readBuildConfigString("JAMENDO_CLIENT_ID")
    }

    fun setJamendoClientId(clientId: String) {
        prefs.edit().putString(KEY_JAMENDO_ID, clientId.trim()).apply()
    }

    fun isJamendoConfigured(): Boolean = getJamendoClientId().isNotBlank()

    suspend fun getTrending(limit: Int = 25): List<OnlineTrackResult> = withContext(Dispatchers.IO) {
        val audius = fetchAudiusTrending(limit.coerceIn(5, 40))
        val yt = if (audius.size < 8) fetchYoutubeSearch("top music 2025 audio", 12) else emptyList()
        val combined = (audius + yt).distinctBy { "${it.source}:${it.trackId}" }
        if (combined.isNotEmpty()) return@withContext combined
        if (isJamendoConfigured()) {
            return@withContext fetchJamendoSearch("", limit.coerceIn(5, 30))
        }
        emptyList()
    }

    suspend fun search(query: String, limit: Int = 25): List<OnlineTrackResult> = withContext(Dispatchers.IO) {
        val cleaned = query.trim()
        if (cleaned.isEmpty()) return@withContext getTrending(limit)
        coroutineScope {
            val ytDeferred = async { fetchYoutubeSearch(cleaned, 15) }
            val audiusDeferred = async { fetchAudiusSearch(cleaned, limit.coerceIn(5, 25)) }
            val jamendoDeferred = async {
                if (isJamendoConfigured()) fetchJamendoSearch(cleaned, 10) else emptyList()
            }
            val yt = ytDeferred.await()
            val audius = audiusDeferred.await()
            val jamendo = jamendoDeferred.await()
            (yt + audius + jamendo).distinctBy { "${it.source}:${it.trackId}" }
        }
    }

    /**
     * Resolves a direct audio stream URL for a YouTube videoId via rotating Piped/Invidious nodes.
     */
    suspend fun resolveYoutubeStreamUrl(videoId: String): String? = withContext(Dispatchers.IO) {
        val cleanId = videoId.trim()
        if (cleanId.isEmpty()) return@withContext null

        val cached = youtubeStreamCache[cleanId]
        if (cached != null && System.currentTimeMillis() < cached.expiresAtMs) {
            return@withContext cached.url
        }

        val orderedPiped = buildList {
            preferredPipedHost?.let { add(it) }
            for (h in PIPED_INSTANCES) {
                if (h != preferredPipedHost) add(h)
            }
        }
        for (host in orderedPiped) {
            val raw = httpGet("$host/streams/$cleanId", timeoutMs = 6500) ?: continue
            val url = parseBestPipedAudioUrl(raw)
            if (!url.isNullOrBlank()) {
                preferredPipedHost = host
                youtubeStreamCache[cleanId] = CachedStream(url, System.currentTimeMillis() + STREAM_CACHE_MS)
                return@withContext url
            }
        }

        for (host in INVIDIOUS_INSTANCES) {
            val raw = httpGet("$host/api/v1/videos/$cleanId?fields=adaptiveFormats", timeoutMs = 6500) ?: continue
            val url = parseBestInvidiousAudioUrl(raw)
            if (!url.isNullOrBlank()) {
                youtubeStreamCache[cleanId] = CachedStream(url, System.currentTimeMillis() + STREAM_CACHE_MS)
                return@withContext url
            }
        }
        null
    }

    /**
     * Matches an imported Spotify track to the best playable YouTube/Audius stream.
     */
    suspend fun resolveBestPlayableTrack(
        artist: String,
        title: String,
        expectedDurationMs: Long
    ): Pair<OnlineTrackResult, String>? = withContext(Dispatchers.IO) {
        val query = "$artist $title".trim()
        val ytHits = fetchYoutubeSearch(query, 8)
        val sortedYt = ytHits.sortedBy { hit ->
            if (expectedDurationMs > 0L && hit.durationMs > 0L) {
                abs(hit.durationMs - expectedDurationMs)
            } else {
                0L
            }
        }
        for (candidate in sortedYt.take(4)) {
            val url = resolveYoutubeStreamUrl(candidate.trackId)
            if (!url.isNullOrBlank()) {
                return@withContext candidate to url
            }
        }
        val audiusHits = fetchAudiusSearch(query, 5)
        val bestAudius = audiusHits.minByOrNull { hit ->
            if (expectedDurationMs > 0L && hit.durationMs > 0L) {
                abs(hit.durationMs - expectedDurationMs)
            } else {
                0L
            }
        }
        if (bestAudius != null && bestAudius.streamUrl.startsWith("https://")) {
            return@withContext bestAudius to bestAudius.streamUrl
        }
        null
    }

    private fun fetchYoutubeSearch(query: String, limit: Int): List<OnlineTrackResult> {
        val encoded = URLEncoder.encode(query, "UTF-8")
        val orderedPiped = buildList {
            preferredPipedHost?.let { add(it) }
            for (h in PIPED_INSTANCES) {
                if (h != preferredPipedHost) add(h)
            }
        }
        for (host in orderedPiped) {
            val raw = httpGet("$host/search?q=$encoded&filter=music_songs", timeoutMs = 6000) ?: continue
            val parsed = parsePipedSearch(raw, limit)
            if (parsed.isNotEmpty()) {
                preferredPipedHost = host
                return parsed
            }
        }
        for (host in INVIDIOUS_INSTANCES) {
            val raw = httpGet("$host/api/v1/search?q=$encoded&type=video&sort_by=relevance", timeoutMs = 6000) ?: continue
            val parsed = parseInvidiousSearch(raw, limit)
            if (parsed.isNotEmpty()) return parsed
        }
        return emptyList()
    }

    private fun parsePipedSearch(raw: String, limit: Int): List<OnlineTrackResult> {
        return runCatching {
            val items = JSONObject(raw).optJSONArray("items") ?: return@runCatching emptyList()
            val out = ArrayList<OnlineTrackResult>()
            for (i in 0 until items.length()) {
                if (out.size >= limit) break
                val obj = items.optJSONObject(i) ?: continue
                if (obj.optString("type").lowercase().let { it.isNotEmpty() && it != "stream" }) continue
                val urlPath = obj.optString("url")
                val videoId = urlPath.substringAfter("v=").substringBefore("&").trim()
                val title = obj.optString("title").trim()
                if (videoId.isEmpty() || title.isEmpty()) continue
                val durSec = obj.optLong("duration", 0L).coerceAtLeast(0L)
                if (durSec <= 0L) continue
                val artist = obj.optString("uploaderName").trim().ifBlank { "YouTube Music" }
                val thumb = obj.optString("thumbnail").takeIf { it.startsWith("https://") }
                out.add(
                    OnlineTrackResult(
                        trackId = videoId,
                        title = title,
                        artist = artist,
                        album = "YouTube",
                        durationMs = durSec * 1000L,
                        artworkUrl = thumb,
                        streamUrl = "yt:$videoId",
                        source = "youtube"
                    )
                )
            }
            out
        }.getOrDefault(emptyList())
    }

    private fun parseInvidiousSearch(raw: String, limit: Int): List<OnlineTrackResult> {
        return runCatching {
            val arr = JSONArray(raw)
            val out = ArrayList<OnlineTrackResult>()
            for (i in 0 until arr.length()) {
                if (out.size >= limit) break
                val obj = arr.optJSONObject(i) ?: continue
                val videoId = obj.optString("videoId").trim()
                val title = obj.optString("title").trim()
                val durSec = obj.optLong("lengthSeconds", 0L).coerceAtLeast(0L)
                if (videoId.isEmpty() || title.isEmpty() || durSec <= 0L) continue
                val artist = obj.optString("author").trim().ifBlank { "YouTube" }
                val thumbs = obj.optJSONArray("videoThumbnails")
                val thumb = thumbs?.optJSONObject(0)?.optString("url")?.takeIf { it.startsWith("https://") }
                out.add(
                    OnlineTrackResult(
                        trackId = videoId,
                        title = title,
                        artist = artist,
                        album = "YouTube",
                        durationMs = durSec * 1000L,
                        artworkUrl = thumb,
                        streamUrl = "yt:$videoId",
                        source = "youtube"
                    )
                )
            }
            out
        }.getOrDefault(emptyList())
    }

    private fun parseBestPipedAudioUrl(raw: String): String? {
        return runCatching {
            val streams = JSONObject(raw).optJSONArray("audioStreams") ?: return@runCatching null
            var bestUrl: String? = null
            var bestScore = -1
            for (i in 0 until streams.length()) {
                val s = streams.optJSONObject(i) ?: continue
                val url = s.optString("url").trim()
                if (!url.startsWith("https://")) continue
                val mime = s.optString("mimeType").lowercase()
                val bitrate = s.optInt("bitrate", 0)
                val bonus = if (mime.contains("mp4") || mime.contains("m4a")) 500_000 else 0
                val score = bonus + bitrate
                if (score > bestScore) {
                    bestScore = score
                    bestUrl = url
                }
            }
            bestUrl
        }.getOrNull()
    }

    private fun parseBestInvidiousAudioUrl(raw: String): String? {
        return runCatching {
            val formats = JSONObject(raw).optJSONArray("adaptiveFormats") ?: return@runCatching null
            var bestUrl: String? = null
            var bestBitrate = -1
            for (i in 0 until formats.length()) {
                val f = formats.optJSONObject(i) ?: continue
                val type = f.optString("type").lowercase()
                if (!type.startsWith("audio/")) continue
                val url = f.optString("url").trim()
                if (!url.startsWith("https://")) continue
                val bitrate = f.optString("bitrate").toIntOrNull() ?: 0
                if (bitrate > bestBitrate) {
                    bestBitrate = bitrate
                    bestUrl = url
                }
            }
            bestUrl
        }.getOrNull()
    }

    private fun resolveAudiusHost(): String {
        cachedAudiusHost?.let { return it }
        val discovered = runCatching {
            val raw = httpGet("https://api.audius.co", timeoutMs = 6000) ?: return@runCatching null
            val arr = JSONObject(raw).optJSONArray("data") ?: return@runCatching null
            if (arr.length() > 0) arr.optString(0).trimEnd('/') else null
        }.getOrNull()
        val chosen = if (!discovered.isNullOrBlank() && discovered.startsWith("https://")) {
            discovered
        } else {
            FALLBACK_AUDIUS_HOST
        }
        cachedAudiusHost = chosen
        return chosen
    }

    private fun fetchAudiusTrending(limit: Int): List<OnlineTrackResult> {
        return runCatching {
            val host = resolveAudiusHost()
            val raw = httpGet("$host/v1/tracks/trending?app_name=$APP_NAME&limit=$limit")
                ?: return@runCatching emptyList()
            parseAudiusTracks(host, JSONObject(raw).optJSONArray("data"))
        }.getOrElse {
            cachedAudiusHost = null
            emptyList()
        }
    }

    private fun fetchAudiusSearch(query: String, limit: Int): List<OnlineTrackResult> {
        return runCatching {
            val host = resolveAudiusHost()
            val q = URLEncoder.encode(query, "UTF-8")
            val raw = httpGet("$host/v1/tracks/search?query=$q&app_name=$APP_NAME&limit=$limit")
                ?: return@runCatching emptyList()
            parseAudiusTracks(host, JSONObject(raw).optJSONArray("data"))
        }.getOrElse {
            cachedAudiusHost = null
            emptyList()
        }
    }

    private fun parseAudiusTracks(host: String, arr: JSONArray?): List<OnlineTrackResult> {
        if (arr == null || arr.length() == 0) return emptyList()
        val out = ArrayList<OnlineTrackResult>(arr.length())
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            val id = obj.optString("id").trim()
            val title = obj.optString("title").trim()
            if (id.isEmpty() || title.isEmpty()) continue
            if (!obj.optBoolean("is_streamable", true)) continue
            val artist = obj.optJSONObject("user")?.optString("name")?.trim().orEmpty().ifEmpty { "Audius Artist" }
            val durationSec = obj.optLong("duration", 0L).coerceAtLeast(0L)
            val artObj = obj.optJSONObject("artwork")
            val artUrl = artObj?.optString("480x480")?.takeIf { it.startsWith("https://") }
                ?: artObj?.optString("150x150")?.takeIf { it.startsWith("https://") }
            val streamUrl = "$host/v1/tracks/$id/stream?app_name=$APP_NAME"
            out.add(
                OnlineTrackResult(
                    trackId = id,
                    title = title,
                    artist = artist,
                    album = "Audius",
                    durationMs = durationSec * 1000L,
                    artworkUrl = artUrl,
                    streamUrl = streamUrl,
                    source = "audius"
                )
            )
        }
        return out
    }

    private fun fetchJamendoSearch(query: String, limit: Int): List<OnlineTrackResult> {
        val clientId = getJamendoClientId()
        if (clientId.isBlank()) return emptyList()
        return runCatching {
            val encodedId = URLEncoder.encode(clientId, "UTF-8")
            val searchParam = if (query.isNotBlank()) {
                "&search=${URLEncoder.encode(query, "UTF-8")}"
            } else {
                "&order=popularity_week"
            }
            val url = "https://api.jamendo.com/v3.0/tracks/?client_id=$encodedId&format=json&limit=$limit&audioformat=mp32$searchParam"
            val raw = httpGet(url) ?: return@runCatching emptyList()
            val results = JSONObject(raw).optJSONArray("results") ?: return@runCatching emptyList()
            val out = ArrayList<OnlineTrackResult>(results.length())
            for (i in 0 until results.length()) {
                val obj = results.optJSONObject(i) ?: continue
                val id = obj.optString("id").trim()
                val title = obj.optString("name").trim()
                val streamUrl = obj.optString("audio").trim()
                if (id.isEmpty() || title.isEmpty() || !streamUrl.startsWith("https://")) continue
                val artist = obj.optString("artist_name").trim().ifEmpty { "Jamendo Artist" }
                val album = obj.optString("album_name").trim().ifEmpty { "Jamendo" }
                val durSec = obj.optLong("duration", 0L).coerceAtLeast(0L)
                val artUrl = obj.optString("image").takeIf { it.startsWith("https://") }
                out.add(
                    OnlineTrackResult(
                        trackId = id,
                        title = title,
                        artist = artist,
                        album = album,
                        durationMs = durSec * 1000L,
                        artworkUrl = artUrl,
                        streamUrl = streamUrl,
                        source = "jamendo"
                    )
                )
            }
            out
        }.getOrDefault(emptyList())
    }

    private fun httpGet(urlStr: String, timeoutMs: Int = 8500): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                instanceFollowRedirects = true
                connectTimeout = timeoutMs
                readTimeout = timeoutMs
                setRequestProperty("Accept", "application/json")
                setRequestProperty("User-Agent", "AziPlayer/0.3-alpha")
            }
            if (conn.responseCode !in 200..299) return null
            BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use { it.readText() }
        } catch (_: Throwable) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun readBuildConfigString(fieldName: String): String {
        return runCatching {
            val clazz = Class.forName("${context.packageName}.BuildConfig")
            val field = clazz.getDeclaredField(fieldName)
            (field.get(null) as? String)?.trim().orEmpty()
        }.getOrDefault("")
    }

    companion object {
        private const val PREFS_NAME = "azi_online_music_prefs"
        private const val KEY_JAMENDO_ID = "jamendo_client_id"
        private const val APP_NAME = "AziPlayer"
        private const val FALLBACK_AUDIUS_HOST = "https://discoveryprovider.audius.co"
        private const val STREAM_CACHE_MS = 30 * 60 * 1000L

        private val PIPED_INSTANCES = listOf(
            "https://pipedapi.kavin.rocks",
            "https://api.piped.yt",
            "https://pipedapi.tokhmi.xyz",
            "https://pipedapi.adminforge.de"
        )
        private val INVIDIOUS_INSTANCES = listOf(
            "https://inv.nadeko.net",
            "https://invidious.nerdvpn.de",
            "https://yewtu.be"
        )
    }
}
