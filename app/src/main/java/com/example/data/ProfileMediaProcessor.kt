package com.example.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

sealed class ProcessedBanner {
    data class Photo(
        val bytes: ByteArray,
        val mimeType: String,
        val width: Int,
        val height: Int
    ) : ProcessedBanner()

    data class VideoLoop(
        val bytes: ByteArray,
        val mimeType: String,
        val width: Int,
        val height: Int,
        val durationMs: Int
    ) : ProcessedBanner()
}

data class ProcessedAvatar(
    val bytes: ByteArray,
    val mimeType: String,
    val width: Int,
    val height: Int
)

data class ProcessedEmoji(
    val bytes: ByteArray,
    val mediaKind: String, // "image" | "gif" | "video"
    val mimeType: String
)

data class ProcessedChatVideo(
    val bytes: ByteArray,
    val mimeType: String,
    val durationMs: Long
)

class ProfileMediaProcessor(private val appContext: Context) {

    suspend fun processAvatar(uri: Uri): Result<ProcessedAvatar> = withContext(Dispatchers.IO) {
        runCatching {
            val mime = appContext.contentResolver.getType(uri)?.lowercase().orEmpty()
            val header = readHeaderBytes(uri, 12)
            val isGif = mime == "image/gif" || (header != null && isGifMagic(header))
            if (isGif) {
                val rawWithin5Mb = readRawUpToLimit(uri, MAX_AVATAR_GIF_INPUT_BYTES)
                    ?: error("GIF-аватар превышает лимит 5 МБ. Выберите файл поменьше.")
                if (rawWithin5Mb.size <= MAX_AVATAR_GIF_BYTES) {
                    return@runCatching ProcessedAvatar(
                        bytes = rawWithin5Mb,
                        mimeType = "image/gif",
                        width = AVATAR_MAX_DIM,
                        height = AVATAR_MAX_DIM
                    )
                }
                // Optimize heavy GIF (<= 5 MB) into a compact animated GIF89a loop
                val optimizedGif = GifAvatarOptimizer.optimizeToBudget(
                    context = appContext,
                    uri = uri,
                    maxOutputBytes = MAX_AVATAR_GIF_BYTES
                )
                if (optimizedGif != null && optimizedGif.size <= MAX_AVATAR_GIF_BYTES) {
                    return@runCatching ProcessedAvatar(
                        bytes = optimizedGif,
                        mimeType = "image/gif",
                        width = 160,
                        height = 160
                    )
                }
                // Guaranteed fallback: save crisp poster frame as WebP so avatar always persists
            }
            val bitmap = decodeScaledBitmap(uri, AVATAR_MAX_DIM)
                ?: error("Не удалось открыть изображение для аватара.")
            try {
                val square = centerSquareBitmap(bitmap, AVATAR_MAX_DIM)
                try {
                    val compressed = compressBitmapWithinBudget(
                        bitmap = square,
                        maxBytes = MAX_AVATAR_BYTES
                    ) ?: error("Не удалось сжать изображение аватара до допустимого размера.")
                    ProcessedAvatar(
                        bytes = compressed.first,
                        mimeType = compressed.second,
                        width = square.width,
                        height = square.height
                    )
                } finally {
                    if (square !== bitmap) square.recycle()
                }
            } finally {
                bitmap.recycle()
            }
        }
    }

    private fun readHeaderBytes(uri: Uri, count: Int): ByteArray? {
        return runCatching {
            appContext.contentResolver.openInputStream(uri)?.use { stream ->
                val buf = ByteArray(count)
                val read = stream.read(buf)
                if (read > 0) buf.copyOf(read) else null
            }
        }.getOrNull()
    }

    private fun readRawUpToLimit(uri: Uri, maxBytes: Int): ByteArray? {
        return runCatching {
            appContext.contentResolver.openInputStream(uri)?.use { stream ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(16 * 1024)
                var total = 0
                while (true) {
                    val read = stream.read(buf)
                    if (read <= 0) break
                    total += read
                    if (total > maxBytes) return@use null
                    out.write(buf, 0, read)
                }
                out.toByteArray()
            }
        }.getOrNull()
    }

    suspend fun processBanner(uri: Uri): Result<ProcessedBanner> = withContext(Dispatchers.IO) {
        runCatching {
            val mime = appContext.contentResolver.getType(uri)?.lowercase().orEmpty()
            if (mime.startsWith("video/")) {
                processVideoBanner(uri)
            } else {
                val maybeGif = readRawIfGif(uri, mime, MAX_BANNER_GIF_BYTES)
                if (maybeGif != null) {
                    ProcessedBanner.Photo(
                        bytes = maybeGif,
                        mimeType = "image/gif",
                        width = BANNER_PHOTO_MAX_WIDTH,
                        height = BANNER_PHOTO_MAX_HEIGHT
                    )
                } else {
                    processPhotoBanner(uri)
                }
            }
        }
    }

    private fun readRawIfGif(uri: Uri, mime: String, maxBytes: Int): ByteArray? {
        val raw = runCatching {
            appContext.contentResolver.openInputStream(uri)?.use { stream ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(8192)
                var total = 0
                while (true) {
                    val read = stream.read(buf)
                    if (read <= 0) break
                    total += read
                    if (total > maxBytes + 1) return@use null
                    out.write(buf, 0, read)
                }
                out.toByteArray()
            }
        }.getOrNull()

        val isGifHeader = raw != null && isGifMagic(raw)
        if (mime == "image/gif" || isGifHeader) {
            if (raw == null || raw.isEmpty()) {
                error("GIF превышает допустимый размер (${maxBytes / 1000} КБ). Выберите более компактный GIF.")
            }
            if (raw.size > maxBytes) {
                error("GIF превышает лимит ${maxBytes / 1000} КБ. Выберите более компактный файл.")
            }
            return raw
        }
        return null
    }

    private fun isGifMagic(bytes: ByteArray): Boolean {
        if (bytes.size < 6) return false
        return bytes[0] == 'G'.code.toByte() &&
            bytes[1] == 'I'.code.toByte() &&
            bytes[2] == 'F'.code.toByte() &&
            bytes[3] == '8'.code.toByte() &&
            (bytes[4] == '7'.code.toByte() || bytes[4] == '9'.code.toByte()) &&
            bytes[5] == 'a'.code.toByte()
    }

    suspend fun processCustomEmoji(uri: Uri): Result<ProcessedEmoji> = withContext(Dispatchers.IO) {
        runCatching {
            val mime = appContext.contentResolver.getType(uri)?.lowercase().orEmpty()
            when {
                mime == "image/gif" -> {
                    val raw = appContext.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        ?: error("Не удалось прочитать GIF-файл.")
                    if (raw.size > MAX_CUSTOM_EMOJI_BYTES) {
                        error("GIF-эмодзи больше 280 КБ. Выберите более компактный GIF.")
                    }
                    ProcessedEmoji(bytes = raw, mediaKind = "gif", mimeType = "image/gif")
                }
                mime.startsWith("video/") -> {
                    val bytes = compressShortVideo(
                        uri = uri,
                        maxDurationMs = 3_500L,
                        width = 192,
                        height = 192,
                        bitrateBps = 420_000,
                        removeAudio = true,
                        maxBytes = MAX_CUSTOM_EMOJI_BYTES.toLong()
                    )
                    ProcessedEmoji(bytes = bytes, mediaKind = "video", mimeType = "video/mp4")
                }
                else -> {
                    val bitmap = decodeScaledBitmap(uri, 192)
                        ?: error("Не удалось открыть изображение для эмодзи.")
                    try {
                        val square = centerSquareBitmap(bitmap, 192)
                        try {
                            val compressed = compressBitmapWithinBudget(
                                bitmap = square,
                                maxBytes = 140_000
                            ) ?: error("Изображение эмодзи превышает допустимый лимит.")
                            ProcessedEmoji(
                                bytes = compressed.first,
                                mediaKind = "image",
                                mimeType = compressed.second
                            )
                        } finally {
                            if (square !== bitmap) square.recycle()
                        }
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        }
    }

    @OptIn(UnstableApi::class)
    suspend fun processChatVideo(uri: Uri): Result<ProcessedChatVideo> = withContext(Dispatchers.IO) {
        runCatching {
            val retriever = MediaMetadataRetriever()
            val durationMs: Long
            try {
                retriever.setDataSource(appContext, uri)
                durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                    ?.toLongOrNull() ?: 0L
            } finally {
                runCatching { retriever.release() }
            }
            if (durationMs <= 0L) error("Не удалось определить длительность видео.")
            val clipped = durationMs.coerceAtMost(MAX_CHAT_VIDEO_DURATION_MS)
            val outDir = File(appContext.cacheDir, "chat_video_export").apply { mkdirs() }
            val pass1 = File(outDir, "cv_p1_${System.currentTimeMillis()}.mp4")
            val pass2 = File(outDir, "cv_p2_${System.currentTimeMillis()}.mp4")
            try {
                transcodeVideoPass(
                    uri = uri,
                    outputFile = pass1,
                    endPositionMs = clipped,
                    targetWidth = 360,
                    targetHeight = 360,
                    bitrateBps = 420_000,
                    removeAudio = false
                )
                var chosen = pass1
                if (!chosen.exists() || chosen.length() > MAX_CHAT_VIDEO_BYTES) {
                    transcodeVideoPass(
                        uri = uri,
                        outputFile = pass2,
                        endPositionMs = clipped.coerceAtMost(8_000L),
                        targetWidth = 288,
                        targetHeight = 288,
                        bitrateBps = 280_000,
                        removeAudio = false
                    )
                    chosen = pass2
                }
                if (!chosen.exists() || chosen.length() == 0L) {
                    error("Не удалось сжать видеосообщение.")
                }
                if (chosen.length() > MAX_CHAT_VIDEO_BYTES) {
                    error("Видео слишком тяжёлое для шифрованной отправки (лимит ~580 КБ). Запишите клип покороче.")
                }
                ProcessedChatVideo(
                    bytes = chosen.readBytes(),
                    mimeType = "video/mp4",
                    durationMs = clipped
                )
            } finally {
                runCatching { pass1.delete() }
                runCatching { pass2.delete() }
            }
        }
    }

    @OptIn(UnstableApi::class)
    private suspend fun compressShortVideo(
        uri: Uri,
        maxDurationMs: Long,
        width: Int,
        height: Int,
        bitrateBps: Int,
        removeAudio: Boolean,
        maxBytes: Long
    ): ByteArray {
        val retriever = MediaMetadataRetriever()
        val durationMs: Long
        try {
            retriever.setDataSource(appContext, uri)
            durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
        } finally {
            runCatching { retriever.release() }
        }
        if (durationMs <= 0L) error("Не удалось определить длительность короткого видео.")
        val clipped = durationMs.coerceAtMost(maxDurationMs)
        val outDir = File(appContext.cacheDir, "emoji_export").apply { mkdirs() }
        val outFile = File(outDir, "emoji_${System.currentTimeMillis()}.mp4")
        return try {
            transcodeVideoPass(
                uri = uri,
                outputFile = outFile,
                endPositionMs = clipped,
                targetWidth = width,
                targetHeight = height,
                bitrateBps = bitrateBps,
                removeAudio = removeAudio
            )
            if (!outFile.exists() || outFile.length() == 0L || outFile.length() > maxBytes) {
                error("Видео-эмодзи превышает лимит 280 КБ после сжатия.")
            }
            outFile.readBytes()
        } finally {
            runCatching { outFile.delete() }
        }
    }

    private fun processPhotoBanner(uri: Uri): ProcessedBanner.Photo {
        val bitmap = decodeScaledBitmap(uri, BANNER_PHOTO_MAX_WIDTH)
            ?: error("Не удалось открыть изображение для баннера.")
        return try {
            val fitted = fitWithinBounds(bitmap, BANNER_PHOTO_MAX_WIDTH, BANNER_PHOTO_MAX_HEIGHT)
            try {
                val compressed = compressBitmapWithinBudget(
                    bitmap = fitted,
                    maxBytes = MAX_BANNER_PHOTO_BYTES
                ) ?: error("Изображение баннера превышает допустимый лимит после сжатия.")
                ProcessedBanner.Photo(
                    bytes = compressed.first,
                    mimeType = compressed.second,
                    width = fitted.width,
                    height = fitted.height
                )
            } finally {
                if (fitted !== bitmap) fitted.recycle()
            }
        } finally {
            bitmap.recycle()
        }
    }

    @OptIn(UnstableApi::class)
    private suspend fun processVideoBanner(uri: Uri): ProcessedBanner.VideoLoop {
        val retriever = MediaMetadataRetriever()
        val durationMs: Long
        try {
            retriever.setDataSource(appContext, uri)
            durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
        } finally {
            runCatching { retriever.release() }
        }

        if (durationMs <= 0L) {
            error("Не удалось определить длительность видео.")
        }
        val clippedDurationMs = durationMs.coerceAtMost(MAX_VIDEO_DURATION_MS)
        val outDir = File(appContext.cacheDir, "banner_export").apply { mkdirs() }
        val pass1File = File(outDir, "banner_p1_${System.currentTimeMillis()}.mp4")
        val pass2File = File(outDir, "banner_p2_${System.currentTimeMillis()}.mp4")

        try {
            transcodeVideoPass(
                uri = uri,
                outputFile = pass1File,
                endPositionMs = clippedDurationMs,
                targetWidth = VIDEO_PASS1_WIDTH,
                targetHeight = VIDEO_PASS1_HEIGHT,
                bitrateBps = VIDEO_PASS1_BITRATE
            )

            var chosenFile = pass1File
            var chosenWidth = VIDEO_PASS1_WIDTH
            var chosenHeight = VIDEO_PASS1_HEIGHT

            if (!chosenFile.exists() || chosenFile.length() > MAX_VIDEO_BYTES) {
                transcodeVideoPass(
                    uri = uri,
                    outputFile = pass2File,
                    endPositionMs = clippedDurationMs.coerceAtMost(4_000L),
                    targetWidth = VIDEO_PASS2_WIDTH,
                    targetHeight = VIDEO_PASS2_HEIGHT,
                    bitrateBps = VIDEO_PASS2_BITRATE
                )
                chosenFile = pass2File
                chosenWidth = VIDEO_PASS2_WIDTH
                chosenHeight = VIDEO_PASS2_HEIGHT
            }

            if (!chosenFile.exists() || chosenFile.length() == 0L) {
                error("Сжатие видео-баннера не создало итоговый файл.")
            }
            if (chosenFile.length() > MAX_VIDEO_BYTES) {
                error("Видео слишком сложное для сжатия до 680 КБ. Выберите более короткий клип.")
            }

            val bytes = chosenFile.readBytes()
            return ProcessedBanner.VideoLoop(
                bytes = bytes,
                mimeType = MimeTypes.VIDEO_H264,
                width = chosenWidth,
                height = chosenHeight,
                durationMs = clippedDurationMs.toInt()
            )
        } finally {
            runCatching { pass1File.delete() }
            runCatching { pass2File.delete() }
        }
    }

    @OptIn(UnstableApi::class)
    private suspend fun transcodeVideoPass(
        uri: Uri,
        outputFile: File,
        endPositionMs: Long,
        targetWidth: Int,
        targetHeight: Int,
        bitrateBps: Int,
        removeAudio: Boolean = true
    ) {
        if (outputFile.exists()) outputFile.delete()
        withContext(Dispatchers.Main) {
            suspendCancellableCoroutine { cont ->
                val mediaItem = MediaItem.Builder()
                    .setUri(uri)
                    .setClippingConfiguration(
                        MediaItem.ClippingConfiguration.Builder()
                            .setStartPositionMs(0L)
                            .setEndPositionMs(endPositionMs)
                            .build()
                    )
                    .build()

                val presentation = Presentation.createForWidthAndHeight(
                    targetWidth,
                    targetHeight,
                    Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
                )
                val editedItem = EditedMediaItem.Builder(mediaItem)
                    .setRemoveAudio(removeAudio)
                    .setEffects(Effects(emptyList(), listOf(presentation)))
                    .build()

                val encoderFactory = DefaultEncoderFactory.Builder(appContext)
                    .setRequestedVideoEncoderSettings(
                        VideoEncoderSettings.Builder()
                            .setBitrate(bitrateBps)
                            .build()
                    )
                    .build()

                var transformer: Transformer? = null
                val listener = object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                        if (cont.isActive) cont.resume(Unit)
                    }

                    override fun onError(
                        composition: Composition,
                        exportResult: ExportResult,
                        exportException: ExportException
                    ) {
                        if (cont.isActive) cont.resumeWithException(exportException)
                    }
                }

                transformer = Transformer.Builder(appContext)
                    .setVideoMimeType(MimeTypes.VIDEO_H264)
                    .setEncoderFactory(encoderFactory)
                    .setLooper(Looper.getMainLooper())
                    .addListener(listener)
                    .build()

                cont.invokeOnCancellation {
                    Handler(Looper.getMainLooper()).post {
                        runCatching { transformer?.cancel() }
                    }
                }

                transformer.start(editedItem, outputFile.absolutePath)
            }
        }
    }

    private fun decodeScaledBitmap(uri: Uri, maxDim: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return runCatching {
                val source = ImageDecoder.createSource(appContext.contentResolver, uri)
                ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    val w = info.size.width.coerceAtLeast(1)
                    val h = info.size.height.coerceAtLeast(1)
                    val scale = minOf(maxDim.toFloat() / w, maxDim.toFloat() / h, 1f)
                    if (scale < 1f) {
                        decoder.setTargetSize(
                            (w * scale).toInt().coerceAtLeast(1),
                            (h * scale).toInt().coerceAtLeast(1)
                        )
                    }
                }
            }.getOrNull()
        }

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        appContext.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, bounds)
        }
        val w = bounds.outWidth
        val h = bounds.outHeight
        if (w <= 0 || h <= 0) return null
        var sample = 1
        while (w / sample > maxDim * 2 || h / sample > maxDim * 2) {
            sample *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        return appContext.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, opts)
        }
    }

    private fun centerSquareBitmap(source: Bitmap, targetMax: Int): Bitmap {
        val side = minOf(source.width, source.height)
        val x = ((source.width - side) / 2).coerceAtLeast(0)
        val y = ((source.height - side) / 2).coerceAtLeast(0)
        val cropped = if (source.width != source.height) {
            Bitmap.createBitmap(source, x, y, side, side)
        } else {
            source
        }
        val finalSide = minOf(cropped.width, targetMax)
        if (cropped.width == finalSide) return cropped
        val scaled = Bitmap.createScaledBitmap(cropped, finalSide, finalSide, true)
        if (cropped !== source) cropped.recycle()
        return scaled
    }

    private fun fitWithinBounds(source: Bitmap, maxWidth: Int, maxHeight: Int): Bitmap {
        val scale = minOf(
            maxWidth.toFloat() / source.width.coerceAtLeast(1),
            maxHeight.toFloat() / source.height.coerceAtLeast(1),
            1f
        )
        if (scale >= 0.99f) return source
        return Bitmap.createScaledBitmap(
            source,
            (source.width * scale).toInt().coerceAtLeast(1),
            (source.height * scale).toInt().coerceAtLeast(1),
            true
        )
    }

    private fun compressBitmapWithinBudget(
        bitmap: Bitmap,
        maxBytes: Int
    ): Pair<ByteArray, String>? {
        val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Bitmap.CompressFormat.WEBP_LOSSY
        } else {
            @Suppress("DEPRECATION")
            Bitmap.CompressFormat.WEBP
        }
        val scales = listOf(1.0f, 0.78f, 0.60f, 0.45f, 0.34f)
        val qualities = listOf(88, 76, 64, 52, 40, 30)
        for (scale in scales) {
            val candidate = if (scale >= 0.99f) {
                bitmap
            } else {
                Bitmap.createScaledBitmap(
                    bitmap,
                    (bitmap.width * scale).toInt().coerceAtLeast(1),
                    (bitmap.height * scale).toInt().coerceAtLeast(1),
                    true
                )
            }
            try {
                for (q in qualities) {
                    val out = ByteArrayOutputStream()
                    candidate.compress(format, q, out)
                    val bytes = out.toByteArray()
                    if (bytes.size <= maxBytes) {
                        return bytes to "image/webp"
                    }
                }
                for (q in listOf(78, 62, 48)) {
                    val out = ByteArrayOutputStream()
                    candidate.compress(Bitmap.CompressFormat.JPEG, q, out)
                    val bytes = out.toByteArray()
                    if (bytes.size <= maxBytes) {
                        return bytes to "image/jpeg"
                    }
                }
            } finally {
                if (candidate !== bitmap) candidate.recycle()
            }
        }
        return null
    }

    companion object {
        const val AVATAR_MAX_DIM = 512
        const val BANNER_PHOTO_MAX_WIDTH = 1280
        const val BANNER_PHOTO_MAX_HEIGHT = 540
        const val MAX_AVATAR_BYTES = 340_000
        const val MAX_AVATAR_GIF_BYTES = 480_000
        const val MAX_AVATAR_GIF_INPUT_BYTES = 5 * 1024 * 1024 // 5 MB input limit
        const val MAX_BANNER_PHOTO_BYTES = 340_000
        const val MAX_BANNER_GIF_BYTES = 800_000
        const val MAX_VIDEO_BYTES = 700_000L
        const val MAX_VIDEO_DURATION_MS = 5_000L

        const val VIDEO_PASS1_WIDTH = 720
        const val VIDEO_PASS1_HEIGHT = 304
        const val VIDEO_PASS1_BITRATE = 850_000

        const val VIDEO_PASS2_WIDTH = 560
        const val VIDEO_PASS2_HEIGHT = 240
        const val VIDEO_PASS2_BITRATE = 520_000

        const val MAX_CUSTOM_EMOJI_BYTES = 280_000
        const val MAX_CHAT_VIDEO_BYTES = 590_000L
        const val MAX_CHAT_VIDEO_DURATION_MS = 14_000L
    }
}
