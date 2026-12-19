package com.example.data

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Base64
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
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
        !prefs.getString(KEY_REFRESH_TOKEN, null).isNullOrBlank()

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

    suspend fun getPlaylists(): List<SpotifyPlaylistSummary> = withContext(Dispatchers.IO) {
        val token = ensureValidAccessToken() ?: return@withContext emptyList()
        val raw = apiGet("https://api.spotify.com/v1/me/playlists?limit=30", token)
            ?: return@withContext emptyList()
        val items = JSONObject(raw).optJSONArray("items") ?: return@withContext emptyList()
        val out = ArrayList<SpotifyPlaylistSummary>(items.length())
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
    }
}
