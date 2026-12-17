package com.example.rust

import android.util.Log
import com.example.model.AudioTrack
import org.json.JSONArray
import org.json.JSONObject

object AziNativeCore {
    @Volatile
    var isLoaded: Boolean = false
        private set

    init {
        try {
            System.loadLibrary("azi_core")
            nativeInit()
            isLoaded = true
        } catch (e: UnsatisfiedLinkError) {
            Log.e("AziNativeCore", "Failed to load libazi_core.so", e)
        }
    }

    private external fun nativeInit()
    private external fun nativeSetTracks(tracksJson: String): Int
    private external fun nativeSetFavorites(favoritesJson: String)
    private external fun nativeFilterTracks(query: String, favoritesOnly: Boolean): String
    private external fun nativeFilterAndSortTracks(
        query: String,
        favoritesOnly: Boolean,
        sortOrder: String
    ): String
    private external fun nativeFindTrackByKey(trackKey: String): String
    private external fun nativeFindIndexByKey(trackKey: String): Int
    private external fun nativeFormatDuration(ms: Long): String
    private external fun nativeBuildShuffledOrder(count: Int, anchorIndex: Int, seed: Long): IntArray
    private external fun nativeNextIndex(
        currentIndex: Int,
        count: Int,
        repeatMode: Int,
        shuffleEnabled: Boolean,
        seed: Long
    ): Int
    private external fun nativePrevIndex(
        currentIndex: Int,
        count: Int,
        repeatMode: Int,
        shuffleEnabled: Boolean,
        seed: Long
    ): Int

    fun setTracks(tracks: List<AudioTrack>): Int {
        if (!isLoaded) return tracks.size
        val arr = JSONArray()
        for (track in tracks) {
            arr.put(
                JSONObject().apply {
                    put("id", track.id)
                    put("contentUri", track.contentUri)
                    put("title", track.title)
                    put("artist", track.artist)
                    put("album", track.album)
                    put("durationMs", track.durationMs)
                    put("albumArtUri", track.albumArtUri)
                    put("trackKey", track.trackKey)
                }
            )
        }
        return nativeSetTracks(arr.toString())
    }

    fun setFavorites(keys: Collection<String>) {
        if (!isLoaded) return
        val arr = JSONArray()
        for (k in keys) arr.put(k)
        nativeSetFavorites(arr.toString())
    }

    fun filterTracks(
        query: String,
        favoritesOnly: Boolean,
        sortOrder: String = "title"
    ): List<AudioTrack> {
        if (!isLoaded) return emptyList()
        val json = nativeFilterAndSortTracks(query, favoritesOnly, sortOrder)
        if (json.isBlank()) return emptyList()
        val arr = JSONArray(json)
        val out = ArrayList<AudioTrack>(arr.length())
        for (i in 0 until arr.length()) {
            val obj = arr.getJSONObject(i)
            out.add(
                AudioTrack(
                    id = obj.optLong("id", 0L),
                    contentUri = obj.optString("contentUri", ""),
                    title = obj.optString("title", ""),
                    artist = obj.optString("artist", ""),
                    album = obj.optString("album", ""),
                    durationMs = obj.optLong("durationMs", 0L),
                    albumArtUri = obj.optString("albumArtUri").takeIf { it.isNotBlank() && it != "null" }
                )
            )
        }
        return out
    }

    fun findIndexByKey(trackKey: String): Int {
        if (!isLoaded || trackKey.isBlank()) return -1
        return nativeFindIndexByKey(trackKey)
    }

    fun formatDuration(ms: Long): String {
        if (!isLoaded) {
            val totalSeconds = (ms / 1000L).coerceAtLeast(0L)
            val m = totalSeconds / 60L
            val s = totalSeconds % 60L
            return "$m:${if (s < 10) "0$s" else "$s"}"
        }
        return nativeFormatDuration(ms)
    }

    fun buildShuffledOrder(count: Int, anchorIndex: Int, seed: Long): IntArray {
        if (!isLoaded || count <= 0) return IntArray(count.coerceAtLeast(0)) { it }
        return nativeBuildShuffledOrder(count, anchorIndex, seed)
    }

    fun nextIndex(
        currentIndex: Int,
        count: Int,
        repeatMode: Int,
        shuffleEnabled: Boolean,
        seed: Long
    ): Int {
        if (count <= 0) return -1
        if (!isLoaded) {
            if (repeatMode == 1) return currentIndex.coerceIn(0, count - 1)
            return if (currentIndex + 1 < count) currentIndex + 1 else if (repeatMode == 2) 0 else -1
        }
        return nativeNextIndex(currentIndex, count, repeatMode, shuffleEnabled, seed)
    }

    fun prevIndex(
        currentIndex: Int,
        count: Int,
        repeatMode: Int,
        shuffleEnabled: Boolean,
        seed: Long
    ): Int {
        if (count <= 0) return -1
        if (!isLoaded) {
            if (repeatMode == 1) return currentIndex.coerceIn(0, count - 1)
            return if (currentIndex > 0) currentIndex - 1 else if (repeatMode == 2) count - 1 else 0
        }
        return nativePrevIndex(currentIndex, count, repeatMode, shuffleEnabled, seed)
    }
}
