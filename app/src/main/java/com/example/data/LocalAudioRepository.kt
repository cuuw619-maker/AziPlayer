package com.example.data

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Size
import com.example.model.AudioTrack
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import kotlin.math.max
import kotlin.math.min

data class ArtworkPalette(
    val dominantArgb: Int,
    val deepBottomArgb: Int,
    val accentArgb: Int
)

class LocalAudioRepository(private val appContext: Context) {

    suspend fun loadLocalTracks(): List<AudioTrack> = withContext(Dispatchers.IO) {
        val tracks = ArrayList<AudioTrack>()
        val projection = buildList {
            add(MediaStore.Audio.Media._ID)
            add(MediaStore.Audio.Media.TITLE)
            add(MediaStore.Audio.Media.ARTIST)
            add(MediaStore.Audio.Media.ALBUM)
            add(MediaStore.Audio.Media.DURATION)
            add(MediaStore.Audio.Media.ALBUM_ID)
            add(MediaStore.Audio.Media.MIME_TYPE)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                add(MediaStore.Audio.Media.BITRATE)
            }
        }.toTypedArray()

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
            val mimeCol = cursor.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
            val bitrateCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                cursor.getColumnIndex(MediaStore.Audio.Media.BITRATE)
            } else {
                -1
            }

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
                val mimeType = if (mimeCol >= 0) cursor.getString(mimeCol).orEmpty() else ""
                val rawBitrate = if (bitrateCol >= 0) cursor.getInt(bitrateCol) else 0
                val bitrateKbps = if (rawBitrate > 0) (rawBitrate / 1000) else 0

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
                        albumArtUri = albumArtUri,
                        mimeType = mimeType,
                        bitrateKbps = bitrateKbps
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

    suspend fun extractPaletteFromBytes(bytes: ByteArray?): ArtworkPalette = withContext(Dispatchers.Default) {
        val defaultPalette = ArtworkPalette(
            dominantArgb = Color.rgb(22, 24, 30),
            deepBottomArgb = Color.rgb(12, 13, 17),
            accentArgb = Color.rgb(198, 204, 214)
        )
        if (bytes == null || bytes.isEmpty()) return@withContext defaultPalette

        val opts = BitmapFactory.Options().apply { inSampleSize = 8 }
        val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
            ?: return@withContext defaultPalette

        return@withContext try {
            val scaled = Bitmap.createScaledBitmap(bmp, 24, 24, true)
            try {
                var sumR = 0L
                var sumG = 0L
                var sumB = 0L
                var count = 0L
                var bestAccent = defaultPalette.accentArgb
                var bestSatScore = -1f
                // Bias lower half of cover where the gradient transition occurs
                for (y in 0 until scaled.height) {
                    val rowWeight = if (y >= scaled.height / 2) 3 else 1
                    for (x in 0 until scaled.width) {
                        val px = scaled.getPixel(x, y)
                        val r = Color.red(px)
                        val g = Color.green(px)
                        val b = Color.blue(px)
                        sumR += r.toLong() * rowWeight
                        sumG += g.toLong() * rowWeight
                        sumB += b.toLong() * rowWeight
                        count += rowWeight

                        val hsv = FloatArray(3)
                        Color.RGBToHSV(r, g, b, hsv)
                        val satScore = hsv[1] * (1f - kotlin.math.abs(hsv[2] - 0.62f))
                        if (satScore > bestSatScore && hsv[2] > 0.25f) {
                            bestSatScore = satScore
                            bestAccent = px
                        }
                    }
                }
                if (count == 0L) return@withContext defaultPalette
                val avgR = (sumR / count).toInt().coerceIn(0, 255)
                val avgG = (sumG / count).toInt().coerceIn(0, 255)
                val avgB = (sumB / count).toInt().coerceIn(0, 255)

                val domHsv = FloatArray(3)
                Color.RGBToHSV(avgR, avgG, avgB, domHsv)
                // Keep white text crisp (~Apple Music rich tone depth)
                val topHsv = floatArrayOf(
                    domHsv[0],
                    (domHsv[1] * 1.12f).coerceIn(0.08f, 0.84f),
                    domHsv[2].coerceIn(0.18f, 0.48f)
                )
                val bottomHsv = floatArrayOf(
                    domHsv[0],
                    (domHsv[1] * 1.05f).coerceIn(0.08f, 0.82f),
                    (topHsv[2] * 0.62f).coerceIn(0.10f, 0.30f)
                )
                val accentHsv = FloatArray(3)
                Color.colorToHSV(bestAccent, accentHsv)
                accentHsv[1] = max(accentHsv[1], 0.32f).coerceAtMost(0.85f)
                accentHsv[2] = min(max(accentHsv[2], 0.72f), 0.96f)

                ArtworkPalette(
                    dominantArgb = Color.HSVToColor(topHsv),
                    deepBottomArgb = Color.HSVToColor(bottomHsv),
                    accentArgb = Color.HSVToColor(accentHsv)
                )
            } finally {
                if (scaled !== bmp) scaled.recycle()
            }
        } finally {
            bmp.recycle()
        }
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
        const val MAX_ART_DIMENSION = 640
        const val MAX_ART_BYTES = 320 * 1024
    }
}
