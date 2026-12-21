package com.example.data

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.security.MessageDigest
import java.security.SecureRandom

data class SpotifyPlaylistSummary(
    val id: String,
    val name: String,
    val trackCount: Int,
    val imageUrl: String?
) {
    fun toBridgeMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "name" to name,
        "trackCount" to trackCount,
        "imageUrl" to imageUrl
    )
}

data class SpotifyTrackEntry(
    val id: String,
    val title: String,
    val artist: String,
    val album: String,
    val durationMs: Long,
    val artworkUrl: String?,
    val previewUrl: String?
) {
    fun toBridgeMap(): Map<String, Any?> {
        val totalSec = (durationMs / 1000L).coerceAtLeast(0L)
        return mapOf(
            "id" to id,
            "title" to title,
            "artist" to artist,
            "album" to album,
            "durationMs" to durationMs,
            "durationLabel" to "%d:%02d".format(totalSec / 60L, totalSec % 60L),
            "artworkUrl" to artworkUrl,
            "previewUrl" to previewUrl
        )
    }
}

/**
 * Spotify Web API OAuth2 PKCE manager (zero client secret needed on device).
 * Redirect URI: `aziplayer://spotify-callback`
 */
class SpotifyAuthManager(private val context: Context) {

    private val prefs by lazy {
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    fun getClientId(): String {
        val override = prefs.getString(KEY_CLIENT_ID, null)?.trim().orEmpty()
        if (override.isNotEmpty()) return override
        return readBuildConfigString("SPOTIFY_CLIENT_ID")
    }

    fun setClientId(clientId: String) {
        prefs.edit().putString(KEY_CLIENT_ID, clientId.trim()).apply()
    }

    fun isConfigured(): Boolean = getClientId().isNotBlank()

    fun isConnected(): Boolean = !prefs.getString(KEY_ACCESS_TOKEN, null).isNullOrBlank() ||
        !prefs.getString(KEY_REFRESH_TOKEN, null).isNullOrBlank() ||
        getImportedPlaylists().isNotEmpty()

    fun getDisplayName(): String = prefs.getString(KEY_DISPLAY_NAME, "").orEmpty()

    fun buildAuthIntent(): Intent? {
        val clientId = getClientId()
        if (clientId.isBlank()) return null

        val verifierBytes = ByteArray(48)
        SecureRandom().nextBytes(verifierBytes)
        val verifier = Base64.encodeToString(
            verifierBytes,
            Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING
        )
        val challenge = Base64.encodeToString(
            MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray(Charsets.US_ASCII)),
            Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING
        )
        val stateBytes = ByteArray(16)
        SecureRandom().nextBytes(stateBytes)
        val state = Base64.encodeToString(
            stateBytes,
            Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING
        )

        prefs.edit()
            .putString(KEY_PKCE_VERIFIER, verifier)
            .putString(KEY_OAUTH_STATE, state)
            .apply()

        val uri = Uri.parse("https://accounts.spotify.com/authorize").buildUpon()
            .appendQueryParameter("response_type", "code")
            .appendQueryParameter("client_id", clientId)
            .appendQueryParameter("redirect_uri", REDIRECT_URI)
            .appendQueryParameter("scope", SCOPES)
            .appendQueryParameter("code_challenge_method", "S256")
            .appendQueryParameter("code_challenge", challenge)
            .appendQueryParameter("state", state)
            .build()

        return Intent(Intent.ACTION_VIEW, uri).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
    }

    suspend fun handleRedirectUri(uri: Uri): Boolean = withContext(Dispatchers.IO) {
        if (uri.scheme != "aziplayer" || uri.host != "spotify-callback") return@withContext false
        val code = uri.getQueryParameter("code")?.trim().orEmpty()
        val state = uri.getQueryParameter("state")?.trim().orEmpty()
        val expectedState = prefs.getString(KEY_OAUTH_STATE, "").orEmpty()
        val verifier = prefs.getString(KEY_PKCE_VERIFIER, "").orEmpty()
        val clientId = getClientId()
        if (code.isEmpty() || verifier.isEmpty() || clientId.isEmpty()) return@withContext false
        if (expectedState.isNotEmpty() && state != expectedState) return@withContext false

        val body = "grant_type=authorization_code" +
            "&code=${URLEncoder.encode(code, "UTF-8")}" +
            "&redirect_uri=${URLEncoder.encode(REDIRECT_URI, "UTF-8")}" +
            "&client_id=${URLEncoder.encode(clientId, "UTF-8")}" +
            "&code_verifier=${URLEncoder.encode(verifier, "UTF-8")}"

        val json = postForm("https://accounts.spotify.com/api/token", body) ?: return@withContext false
        saveTokens(json)
        fetchAndSaveProfile()
        prefs.edit().remove(KEY_PKCE_VERIFIER).remove(KEY_OAUTH_STATE).apply()
        true
    }

    fun disconnect() {
        prefs.edit()
            .remove(KEY_ACCESS_TOKEN)
            .remove(KEY_REFRESH_TOKEN)
            .remove(KEY_EXPIRES_AT_MS)
            .remove(KEY_DISPLAY_NAME)
            .remove(KEY_PKCE_VERIFIER)
            .remove(KEY_OAUTH_STATE)
            .apply()
    }

    /**
     * Imports a public Spotify playlist or album directly from its web embed page
     * (zero API key or Developer Client ID required).
     */
    suspend fun importPlaylistFromUrl(urlOrId: String): Result<Pair<SpotifyPlaylistSummary, List<SpotifyTrackEntry>>> =
        withContext(Dispatchers.IO) {
            runCatching {
                val input = urlOrId.trim()
                val typeAndId = extractSpotifyEntity(input)
                    ?: error("Вставьте корректную ссылку на плейлист или альбом Spotify.")
                val entityType = typeAndId.first // "playlist" or "album"
                val entityId = typeAndId.second
                val embedUrl = "https://open.spotify.com/embed/$entityType/$entityId"
                val html = httpGetRaw(embedUrl)
                    ?: error("Не удалось открыть веб-страницу Spotify. Проверьте сеть.")

                val nextDataRegex = Regex(
                    "<script[^>]*id=\"__NEXT_DATA__\"[^>]*>([\\s\\S]*?)</script>",
                    RegexOption.IGNORE_CASE
                )
                val jsonText = nextDataRegex.find(html)?.groupValues?.getOrNull(1)
                    ?: error("Не удалось разобрать данные плейлиста Spotify.")

                val root = JSONObject(jsonText)
                val entity = root.optJSONObject("props")
                    ?.optJSONObject("pageProps")
                    ?.optJSONObject("state")
                    ?.optJSONObject("data")
                    ?.optJSONObject("entity")
                    ?: error("Плейлист скрыт или изменил формат Spotify.")

                val playlistName = entity.optString("name").trim()
                    .ifBlank { entity.optString("title").trim() }
                    .ifBlank { "Spotify ${if (entityType == "album") "Альбом" else "Плейлист"}" }

                val coverSources = entity.optJSONObject("coverArt")?.optJSONArray("sources")
                val coverUrl = if (coverSources != null && coverSources.length() > 0) {
                    coverSources.optJSONObject(0)?.optString("url")
                        ?.takeIf { it.startsWith("https://") }
                } else {
                    entity.optJSONArray("images")?.optJSONObject(0)?.optString("url")
                        ?.takeIf { it.startsWith("https://") }
                }

                val tracks = parseEmbedEntityTracks(entity, playlistName, coverUrl)
                if (tracks.isEmpty()) {
                    error("В этом плейлисте не найдено треков.")
                }

                val summary = SpotifyPlaylistSummary(
                    id = "${entityType}_$entityId",
                    name = playlistName,
                    trackCount = tracks.size,
                    imageUrl = coverUrl
                )
                saveImportedPlaylist(summary, tracks)
                summary to tracks
            }
        }

    fun getImportedPlaylists(): List<SpotifyPlaylistSummary> {
        val raw = prefs.getString(KEY_IMPORTED_PLAYLISTS, null) ?: return emptyList()
        return runCatching {
            val arr = JSONArray(raw)
            val out = ArrayList<SpotifyPlaylistSummary>(arr.length())
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val id = obj.optString("id").trim()
                val name = obj.optString("name").trim()
                if (id.isEmpty() || name.isEmpty()) continue
                val count = obj.optJSONArray("tracks")?.length() ?: obj.optInt("trackCount", 0)
                val img = obj.optString("imageUrl").takeIf { it.startsWith("https://") }
                out.add(SpotifyPlaylistSummary(id, name, count, img))
            }
            out
        }.getOrDefault(emptyList())
    }

    fun getImportedPlaylistTracks(playlistId: String): List<SpotifyTrackEntry> {
        val raw = prefs.getString(KEY_IMPORTED_PLAYLISTS, null) ?: return emptyList()
        return runCatching {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (obj.optString("id") != playlistId) continue
                val tracksArr = obj.optJSONArray("tracks") ?: return@runCatching emptyList()
                val out = ArrayList<SpotifyTrackEntry>(tracksArr.length())
                for (j in 0 until tracksArr.length()) {
                    val t = tracksArr.optJSONObject(j) ?: continue
                    val id = t.optString("id").trim()
                    val title = t.optString("title").trim()
                    if (id.isEmpty() || title.isEmpty()) continue
                    out.add(
                        SpotifyTrackEntry(
                            id = id,
                            title = title,
                            artist = t.optString("artist").ifBlank { "Spotify Artist" },
                            album = t.optString("album"),
                            durationMs = t.optLong("durationMs", 0L).coerceAtLeast(0L),
                            artworkUrl = t.optString("artworkUrl").takeIf { it.startsWith("https://") },
                            previewUrl = t.optString("previewUrl").takeIf { it.startsWith("https://") }
                        )
                    )
                }
                return@runCatching out
            }
            emptyList()
        }.getOrDefault(emptyList())
    }

    fun removeImportedPlaylist(playlistId: String) {
        val raw = prefs.getString(KEY_IMPORTED_PLAYLISTS, null) ?: return
        runCatching {
            val arr = JSONArray(raw)
            val kept = JSONArray()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (obj.optString("id") != playlistId) kept.put(obj)
            }
            prefs.edit().putString(KEY_IMPORTED_PLAYLISTS, kept.toString()).apply()
        }
    }

    private fun extractSpotifyEntity(raw: String): Pair<String, String>? {
        val albumMatch = Regex("spotify\\.com/(?:intl-[a-z-]+/)?album/([a-zA-Z0-9]{22})").find(raw)
        if (albumMatch != null) return "album" to albumMatch.groupValues[1]
        val uriAlbumMatch = Regex("spotify:album:([a-zA-Z0-9]{22})").find(raw)
        if (uriAlbumMatch != null) return "album" to uriAlbumMatch.groupValues[1]

        val plMatch = Regex("spotify\\.com/(?:intl-[a-z-]+/)?playlist/([a-zA-Z0-9]{22})").find(raw)
        if (plMatch != null) return "playlist" to plMatch.groupValues[1]
        val uriPlMatch = Regex("spotify:playlist:([a-zA-Z0-9]{22})").find(raw)
        if (uriPlMatch != null) return "playlist" to uriPlMatch.groupValues[1]

        val rawIdMatch = Regex("^([a-zA-Z0-9]{22})$").find(raw)
        if (rawIdMatch != null) return "playlist" to rawIdMatch.groupValues[1]
        return null
    }

    private fun parseEmbedEntityTracks(
        entity: JSONObject,
        albumFallback: String,
        coverFallback: String?
    ): List<SpotifyTrackEntry> {
        val out = ArrayList<SpotifyTrackEntry>()
        val trackList = entity.optJSONArray("trackList")
        if (trackList != null && trackList.length() > 0) {
            for (i in 0 until trackList.length()) {
                val item = trackList.optJSONObject(i) ?: continue
                val title = item.optString("title").trim()
                if (title.isEmpty()) continue
                val artist = item.optString("subtitle").trim()
                    .replace('\u00A0', ' ')
                    .ifBlank { "Spotify Artist" }
                val uri = item.optString("uri").trim()
                val id = uri.substringAfterLast(':').ifBlank { "sp_${i}_${title.hashCode()}" }
                val durMs = item.optLong("duration", 0L).coerceAtLeast(0L)
                val preview = item.optJSONObject("audioPreview")?.optString("url")
                    ?.takeIf { it.startsWith("https://") }
                out.add(
                    SpotifyTrackEntry(
                        id = id,
                        title = title,
                        artist = artist,
                        album = albumFallback,
                        durationMs = durMs,
                        artworkUrl = coverFallback,
                        previewUrl = preview
                    )
                )
            }
            if (out.isNotEmpty()) return out
        }

        val tracksItems = entity.optJSONObject("tracks")?.optJSONArray("items")
            ?: entity.optJSONArray("tracks")
            ?: return out
        for (i in 0 until tracksItems.length()) {
            val wrap = tracksItems.optJSONObject(i) ?: continue
            val t = wrap.optJSONObject("track") ?: wrap
            val title = t.optString("name").trim()
            if (title.isEmpty()) continue
            val id = t.optString("id").trim().ifBlank { "sp_${i}_${title.hashCode()}" }
            val artistsArr = t.optJSONArray("artists")
            val artist = buildString {
                if (artistsArr != null) {
                    for (a in 0 until artistsArr.length()) {
                        val n = artistsArr.optJSONObject(a)?.optString("name")?.trim().orEmpty()
                        if (n.isNotEmpty()) {
                            if (isNotEmpty()) append(", ")
                            append(n)
                        }
                    }
                }
            }.ifBlank { "Spotify Artist" }
            val album = t.optJSONObject("album")?.optString("name")?.trim().orEmpty().ifBlank { albumFallback }
            val artUrl = t.optJSONObject("album")?.optJSONArray("images")?.optJSONObject(0)
                ?.optString("url")?.takeIf { it.startsWith("https://") } ?: coverFallback
            val durMs = t.optLong("duration_ms", 0L).coerceAtLeast(0L)
            val preview = t.optString("preview_url").takeIf { it.startsWith("https://") }
            out.add(SpotifyTrackEntry(id, title, artist, album, durMs, artUrl, preview))
        }
        return out
    }

    private fun saveImportedPlaylist(summary: SpotifyPlaylistSummary, tracks: List<SpotifyTrackEntry>) {
        val existing = runCatching {
            JSONArray(prefs.getString(KEY_IMPORTED_PLAYLISTS, "[]"))
        }.getOrElse { JSONArray() }
        val updated = JSONArray()
        val entryObj = JSONObject().apply {
            put("id", summary.id)
            put("name", summary.name)
            put("trackCount", tracks.size)
            put("imageUrl", summary.imageUrl ?: "")
            val tArr = JSONArray()
            for (t in tracks) {
                tArr.put(
                    JSONObject().apply {
                        put("id", t.id)
                        put("title", t.title)
                        put("artist", t.artist)
                        put("album", t.album)
                        put("durationMs", t.durationMs)
                        put("artworkUrl", t.artworkUrl ?: "")
                        put("previewUrl", t.previewUrl ?: "")
                    }
                )
            }
            put("tracks", tArr)
        }
        updated.put(entryObj)
        for (i in 0 until existing.length()) {
            val obj = existing.optJSONObject(i) ?: continue
            if (obj.optString("id") != summary.id && updated.length() < 20) {
                updated.put(obj)
            }
        }
        prefs.edit().putString(KEY_IMPORTED_PLAYLISTS, updated.toString()).apply()
    }

    private fun httpGetRaw(urlStr: String): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                instanceFollowRedirects = true
                connectTimeout = 9000
                readTimeout = 10000
                setRequestProperty(
                    "User-Agent",
                    "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36"
                )
                setRequestProperty("Accept", "text/html,application/xhtml+xml,application/json")
            }
            if (conn.responseCode !in 200..299) return null
            BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use { it.readText() }
        } catch (_: Throwable) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    suspend fun getPlaylists(): List<SpotifyPlaylistSummary> = withContext(Dispatchers.IO) {
        val imported = getImportedPlaylists()
        val token = ensureValidAccessToken()
        if (token == null) return@withContext imported
        val raw = apiGet("https://api.spotify.com/v1/me/playlists?limit=30", token)
            ?: return@withContext imported
        val items = JSONObject(raw).optJSONArray("items") ?: return@withContext imported
        val out = ArrayList<SpotifyPlaylistSummary>(items.length() + imported.size)
        out.addAll(imported)
        for (i in 0 until items.length()) {
            val obj = items.optJSONObject(i) ?: continue
            val id = obj.optString("id").trim()
            val name = obj.optString("name").trim()
            if (id.isEmpty() || name.isEmpty()) continue
            val trackCount = obj.optJSONObject("tracks")?.optInt("total", 0) ?: 0
            val images = obj.optJSONArray("images")
            val imgUrl = if (images != null && images.length() > 0) {
                images.optJSONObject(0)?.optString("url")?.takeIf { it.startsWith("https://") }
            } else {
                null
            }
            out.add(SpotifyPlaylistSummary(id, name, trackCount, imgUrl))
        }
        out
    }

    suspend fun getPlaylistTracks(playlistId: String): List<SpotifyTrackEntry> = withContext(Dispatchers.IO) {
        if (playlistId.startsWith("playlist_") || playlistId.startsWith("album_")) {
            return@withContext getImportedPlaylistTracks(playlistId)
        }
        val token = ensureValidAccessToken() ?: return@withContext emptyList()
        val safeId = URLEncoder.encode(playlistId.trim(), "UTF-8")
        val raw = apiGet("https://api.spotify.com/v1/playlists/$safeId/tracks?limit=50", token)
            ?: return@withContext emptyList()
        val items = JSONObject(raw).optJSONArray("items") ?: return@withContext emptyList()
        val out = ArrayList<SpotifyTrackEntry>(items.length())
        for (i in 0 until items.length()) {
            val wrap = items.optJSONObject(i) ?: continue
            val track = wrap.optJSONObject("track") ?: continue
            val id = track.optString("id").trim()
            val title = track.optString("name").trim()
            if (id.isEmpty() || title.isEmpty()) continue
            val artistsArr = track.optJSONArray("artists")
            val artist = buildString {
                if (artistsArr != null) {
                    for (a in 0 until artistsArr.length()) {
                        val n = artistsArr.optJSONObject(a)?.optString("name")?.trim().orEmpty()
                        if (n.isNotEmpty()) {
                            if (isNotEmpty()) append(", ")
                            append(n)
                        }
                    }
                }
            }.ifEmpty { "Spotify Artist" }
            val albumObj = track.optJSONObject("album")
            val album = albumObj?.optString("name")?.trim().orEmpty()
            val images = albumObj?.optJSONArray("images")
            val artUrl = if (images != null && images.length() > 0) {
                images.optJSONObject(0)?.optString("url")?.takeIf { it.startsWith("https://") }
            } else {
                null
            }
            val durationMs = track.optLong("duration_ms", 0L).coerceAtLeast(0L)
            val previewUrl = track.optString("preview_url").takeIf { it.startsWith("https://") }
            out.add(SpotifyTrackEntry(id, title, artist, album, durationMs, artUrl, previewUrl))
        }
        out
    }

    private fun ensureValidAccessToken(): String? {
        val current = prefs.getString(KEY_ACCESS_TOKEN, null)
        val expiresAt = prefs.getLong(KEY_EXPIRES_AT_MS, 0L)
        if (!current.isNullOrBlank() && System.currentTimeMillis() < expiresAt - 30_000L) {
            return current
        }
        val refresh = prefs.getString(KEY_REFRESH_TOKEN, null) ?: return null
        val clientId = getClientId()
        if (clientId.isBlank()) return null
        val body = "grant_type=refresh_token" +
            "&refresh_token=${URLEncoder.encode(refresh, "UTF-8")}" +
            "&client_id=${URLEncoder.encode(clientId, "UTF-8")}"
        val json = postForm("https://accounts.spotify.com/api/token", body) ?: return null
        saveTokens(json)
        return prefs.getString(KEY_ACCESS_TOKEN, null)
    }

    private fun saveTokens(json: JSONObject) {
        val access = json.optString("access_token").trim()
        val refresh = json.optString("refresh_token").trim()
        val expiresIn = json.optLong("expires_in", 3600L).coerceAtLeast(60L)
        val editor = prefs.edit()
        if (access.isNotEmpty()) editor.putString(KEY_ACCESS_TOKEN, access)
        if (refresh.isNotEmpty()) editor.putString(KEY_REFRESH_TOKEN, refresh)
        editor.putLong(KEY_EXPIRES_AT_MS, System.currentTimeMillis() + expiresIn * 1000L)
        editor.apply()
    }

    private fun fetchAndSaveProfile() {
        val token = prefs.getString(KEY_ACCESS_TOKEN, null) ?: return
        val raw = apiGet("https://api.spotify.com/v1/me", token) ?: return
        runCatching {
            val name = JSONObject(raw).optString("display_name").trim()
            if (name.isNotEmpty()) {
                prefs.edit().putString(KEY_DISPLAY_NAME, name).apply()
            }
        }
    }

    private fun postForm(urlStr: String, body: String): JSONObject? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                doOutput = true
                connectTimeout = 9000
                readTimeout = 9000
                setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
            }
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(body) }
            if (conn.responseCode !in 200..299) return null
            val raw = BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use { it.readText() }
            JSONObject(raw)
        } catch (_: Throwable) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun apiGet(urlStr: String, bearerToken: String): String? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 9000
                readTimeout = 9000
                setRequestProperty("Authorization", "Bearer $bearerToken")
                setRequestProperty("Accept", "application/json")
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
        const val REDIRECT_URI = "aziplayer://spotify-callback"
        private const val SCOPES = "playlist-read-private playlist-read-collaborative user-library-read"
        private const val PREFS_NAME = "azi_spotify_prefs"
        private const val KEY_CLIENT_ID = "spotify_client_id"
        private const val KEY_ACCESS_TOKEN = "access_token"
        private const val KEY_REFRESH_TOKEN = "refresh_token"
        private const val KEY_EXPIRES_AT_MS = "expires_at_ms"
        private const val KEY_DISPLAY_NAME = "display_name"
        private const val KEY_PKCE_VERIFIER = "pkce_verifier"
        private const val KEY_OAUTH_STATE = "oauth_state"
        private const val KEY_IMPORTED_PLAYLISTS = "imported_playlists_v1"
    }
}
