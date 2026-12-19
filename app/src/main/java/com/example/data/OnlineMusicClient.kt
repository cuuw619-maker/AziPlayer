package com.example.data

import android.content.Context
import com.example.model.AudioTrack
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import kotlin.math.abs

data class OnlineTrackResult(
    val trackId: String,
    val title: String,
    val artist: String,
    val album: String,
    val durationMs: Long,
    val artworkUrl: String?,
    val streamUrl: String,
    val source: String // audius | jamendo
) {
    fun toAudioTrack(): AudioTrack {
        val numericId = -abs("${source}:$trackId".hashCode().toLong()).let {
            if (it == 0L) -1L else it
        }
        return AudioTrack(
            id = numericId,
            contentUri = streamUrl,
            title = title,
            artist = artist,
            album = album,
            durationMs = durationMs,
            albumArtUri = artworkUrl,
            mimeType = "audio/mpeg",
            bitrateKbps = if (source == "audius") 320 else 192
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
            "qualityLabel" to if (source == "audius") "AUDIUS · STREAM" else "JAMENDO · CC"
        )
    }
}

/**
 * Legal open-catalog streaming client:
 * - Audius Discovery API (zero API key required, full tracks)
 * - Optional Jamendo API v3 (enabled when JAMENDO_CLIENT_ID is provided via BuildConfig/prefs)
 */
class OnlineMusicClient(private val context: Context) {

    private val prefs by lazy {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    @Volatile
    private var cachedAudiusHost: String? = null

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
        if (audius.isNotEmpty()) return@withContext audius
        if (isJamendoConfigured()) {
            return@withContext fetchJamendoSearch("", limit.coerceIn(5, 30))
        }
        emptyList()
    }

    suspend fun search(query: String, limit: Int = 25): List<OnlineTrackResult> = withContext(Dispatchers.IO) {
        val cleaned = query.trim()
        if (cleaned.isEmpty()) return@withContext getTrending(limit)
        val out = ArrayList<OnlineTrackResult>()
        val audius = fetchAudiusSearch(cleaned, limit.coerceIn(5, 30))
        out.addAll(audius)
        if (isJamendoConfigured()) {
            out.addAll(fetchJamendoSearch(cleaned, 12))
        }
        out.distinctBy { "${it.source}:${it.trackId}" }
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
            val isStreamable = obj.optBoolean("is_streamable", true)
            if (!isStreamable) continue
            val userObj = obj.optJSONObject("user")
            val artist = userObj?.optString("name")?.trim().orEmpty().ifEmpty { "Audius Artist" }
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

    private fun httpGet(urlStr: String, timeoutMs: Int = 9000): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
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
    }
}
