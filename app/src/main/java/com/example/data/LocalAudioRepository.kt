package com.example.data

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import com.example.model.AudioTrack
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream

class LocalAudioRepository(private val appContext: Context) {

    suspend fun loadLocalTracks(): List<AudioTrack> = withContext(Dispatchers.IO) {
        val tracks = ArrayList<AudioTrack>()
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.ALBUM_ID
        )
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} > 1000"
        val sortOrder = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"

        appContext.contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            null,
            sortOrder
        )?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)

            val albumArtBase = Uri.parse("content://media/external/audio/albumart")
            while (cursor.moveToNext()) {
                val id = cursor.getLong(idCol)
                val title = cursor.getString(titleCol)?.takeIf { it.isNotBlank() } ?: "Unknown Track"
                val rawArtist = cursor.getString(artistCol)
                val artist = if (rawArtist.isNullOrBlank() || rawArtist == "<unknown>") {
                    "Unknown Artist"
                } else {
                    rawArtist
                }
                val rawAlbum = cursor.getString(albumCol)
                val album = if (rawAlbum.isNullOrBlank() || rawAlbum == "<unknown>") "" else rawAlbum
                val durationMs = cursor.getLong(durationCol).coerceAtLeast(0L)
                val albumId = cursor.getLong(albumIdCol)

                val contentUri = ContentUris.withAppendedId(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    id
                ).toString()
                val albumArtUri = if (albumId > 0L) {
                    ContentUris.withAppendedId(albumArtBase, albumId).toString()
                } else {
                    null
                }

                tracks.add(
                    AudioTrack(
                        id = id,
                        contentUri = contentUri,
                        title = title,
                        artist = artist,
                        album = album,
                        durationMs = durationMs,
                        albumArtUri = albumArtUri
                    )
                )
            }
        }
        tracks
    }

    /**
     * Resolves artwork strictly for a single track first (embedded audio file picture),
     * preventing MediaStore synthetic folder album IDs from assigning one random cover
     * across unrelated singles in the same directory.
     */
    suspend fun loadTrackArtwork(
        contentUri: String?,
        fallbackAlbumArtUri: String?,
        albumTitle: String?
    ): ByteArray? = withContext(Dispatchers.IO) {
        if (!contentUri.isNullOrBlank()) {
            val embedded = extractEmbeddedPicture(Uri.parse(contentUri))
            if (embedded != null && embedded.isNotEmpty()) {
                return@withContext downscaleIfNeeded(embedded)
            }
        }

        if (isGenericFolderAlbum(albumTitle)) {
            return@withContext null
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && !contentUri.isNullOrBlank()) {
            val thumb = runCatching {
                val bmp = appContext.contentResolver.loadThumbnail(
                    Uri.parse(contentUri),
                    Size(MAX_ART_DIMENSION, MAX_ART_DIMENSION),
                    null
                )
                compressBitmap(bmp)
            }.getOrNull()
            if (thumb != null && thumb.isNotEmpty()) {
                return@withContext thumb
            }
        }

        if (!fallbackAlbumArtUri.isNullOrBlank()) {
            val raw = runCatching {
                appContext.contentResolver.openInputStream(Uri.parse(fallbackAlbumArtUri))?.use {
                    it.readBytes()
                }
            }.getOrNull()
            if (raw != null && raw.isNotEmpty()) {
                return@withContext downscaleIfNeeded(raw)
            }
        }

        null
    }

    private fun extractEmbeddedPicture(uri: Uri): ByteArray? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(appContext, uri)
            retriever.embeddedPicture
        } catch (_: Exception) {
            null
        } finally {
            runCatching { retriever.release() }
        }
    }

    private fun isGenericFolderAlbum(albumTitle: String?): Boolean {
        val normalized = albumTitle?.trim()?.lowercase().orEmpty()
        return normalized.isEmpty() ||
            normalized == "<unknown>" ||
            normalized == "unknown" ||
            normalized == "download" ||
            normalized == "downloads" ||
            normalized == "music" ||
            normalized == "audio" ||
            normalized == "telegram audio" ||
            normalized == "whatsapp audio" ||
            normalized == "recordings" ||
            normalized == "sound"
    }

    private fun downscaleIfNeeded(raw: ByteArray): ByteArray {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)
        val w = bounds.outWidth
        val h = bounds.outHeight
        if (w <= 0 || h <= 0) return raw
        if (w <= MAX_ART_DIMENSION && h <= MAX_ART_DIMENSION && raw.size <= MAX_ART_BYTES) {
            return raw
        }
        var sampleSize = 1
        while ((w / sampleSize) > MAX_ART_DIMENSION * 2 || (h / sampleSize) > MAX_ART_DIMENSION * 2) {
            sampleSize *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
        val decoded = BitmapFactory.decodeByteArray(raw, 0, raw.size, opts) ?: return raw
        return try {
            val scale = minOf(
                MAX_ART_DIMENSION.toFloat() / decoded.width,
                MAX_ART_DIMENSION.toFloat() / decoded.height,
                1.0f
            )
            val target = if (scale < 0.99f) {
                Bitmap.createScaledBitmap(
                    decoded,
                    (decoded.width * scale).toInt().coerceAtLeast(1),
                    (decoded.height * scale).toInt().coerceAtLeast(1),
                    true
                )
            } else {
                decoded
            }
            compressBitmap(target).also {
                if (target !== decoded) target.recycle()
            }
        } finally {
            decoded.recycle()
        }
    }

    private fun compressBitmap(bitmap: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
        return out.toByteArray()
    }

    private companion object {
        const val MAX_ART_DIMENSION = 512
        const val MAX_ART_BYTES = 260 * 1024
    }
}
