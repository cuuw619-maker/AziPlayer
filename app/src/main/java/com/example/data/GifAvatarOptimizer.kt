package com.example.data

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Movie
import android.graphics.drawable.AnimatedImageDrawable
import android.net.Uri
import android.os.Build
import android.content.Context
import java.io.ByteArrayOutputStream
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Pure-Kotlin animated GIF optimizer for avatars.
 * Accepts GIFs up to 5 MB and downsamples frames + resolution + palette into
 * a compact, infinitely looping GIF89a file that fits inside Firestore and
 * plays natively inside Flutter's Image.memory() everywhere.
 */
object GifAvatarOptimizer {

    private data class PassConfig(
        val dim: Int,
        val maxFrames: Int,
        val delayCs: Int, // centiseconds (1/100s)
        val bitsPerPixel: Int // 7 = 128 colors, 6 = 64 colors, 5 = 32 colors
    )

    private val PASSES = listOf(
        PassConfig(dim = 160, maxFrames = 16, delayCs = 8, bitsPerPixel = 7),
        PassConfig(dim = 136, maxFrames = 14, delayCs = 9, bitsPerPixel = 6),
        PassConfig(dim = 112, maxFrames = 12, delayCs = 10, bitsPerPixel = 6),
        PassConfig(dim = 96, maxFrames = 10, delayCs = 11, bitsPerPixel = 5)
    )

    fun optimizeToBudget(context: Context, uri: Uri, maxOutputBytes: Int): ByteArray? {
        for (pass in PASSES) {
            val frames = renderFrames(context, uri, pass.dim, pass.maxFrames, pass.delayCs)
            if (frames.isEmpty()) return null
            val encoded = try {
                encodeAnimatedGif(frames, pass.dim, pass.dim, pass.delayCs, pass.bitsPerPixel)
            } finally {
                for (bmp in frames) {
                    if (!bmp.isRecycled) bmp.recycle()
                }
            }
            if (encoded.size <= maxOutputBytes) {
                return encoded
            }
        }
        return null
    }

    private fun renderFrames(
        context: Context,
        uri: Uri,
        dim: Int,
        maxFrames: Int,
        delayCs: Int
    ): List<Bitmap> {
        val out = ArrayList<Bitmap>(maxFrames)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val drawable = runCatching {
                val src = ImageDecoder.createSource(context.contentResolver, uri)
                ImageDecoder.decodeDrawable(src) { decoder, info, _ ->
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    val w = info.size.width.coerceAtLeast(1)
                    val h = info.size.height.coerceAtLeast(1)
                    val scale = min(dim.toFloat() / w, dim.toFloat() / h)
                    decoder.setTargetSize(
                        (w * scale).roundToInt().coerceAtLeast(1),
                        (h * scale).roundToInt().coerceAtLeast(1)
                    )
                }
            }.getOrNull()

            if (drawable is AnimatedImageDrawable) {
                drawable.repeatCount = AnimatedImageDrawable.REPEAT_INFINITE
                drawable.setBounds(0, 0, dim, dim)
                // Advance time via Movie when possible for deterministic frame sampling.
                val movieFrames = renderWithMovie(context, uri, dim, maxFrames, delayCs)
                if (movieFrames.isNotEmpty()) return movieFrames

                val bmp = Bitmap.createBitmap(dim, dim, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                canvas.drawColor(Color.BLACK)
                drawable.draw(canvas)
                out.add(bmp)
                return out
            }
        }
        return renderWithMovie(context, uri, dim, maxFrames, delayCs)
    }

    @Suppress("DEPRECATION")
    private fun renderWithMovie(
        context: Context,
        uri: Uri,
        dim: Int,
        maxFrames: Int,
        delayCs: Int
    ): List<Bitmap> {
        val out = ArrayList<Bitmap>(maxFrames)
        val movie = runCatching {
            context.contentResolver.openInputStream(uri)?.use { Movie.decodeStream(it) }
        }.getOrNull() ?: return out
        val mw = movie.width()
        val mh = movie.height()
        if (mw <= 0 || mh <= 0) return out
        val totalDurMs = movie.duration().let { if (it <= 0) 1500 else it }
        val targetDurMs = min(totalDurMs, maxFrames * delayCs * 10)
        val frameCount = (targetDurMs / (delayCs * 10)).coerceIn(2, maxFrames)
        val side = min(mw, mh).toFloat()
        val scale = dim.toFloat() / side
        val dx = -((mw - side) * 0.5f) * scale
        val dy = -((mh - side) * 0.5f) * scale

        for (i in 0 until frameCount) {
            val tMs = if (frameCount == 1) 0 else ((i.toLong() * totalDurMs) / frameCount).toInt()
            movie.setTime(tMs)
            val bmp = Bitmap.createBitmap(dim, dim, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            canvas.drawColor(Color.rgb(16, 18, 22))
            canvas.save()
            canvas.translate(dx, dy)
            canvas.scale(scale, scale)
            movie.draw(canvas, 0f, 0f)
            canvas.restore()
            out.add(bmp)
        }
        return out
    }

    /**
     * Encodes frames into a valid GIF89a with a compact uniform color table and
     * NETSCAPE2.0 infinite loop extension.
     */
    private fun encodeAnimatedGif(
        frames: List<Bitmap>,
        width: Int,
        height: Int,
        delayCs: Int,
        bitsPerPixel: Int
    ): ByteArray {
        val tableBits = bitsPerPixel.coerceIn(5, 7)
        val colorCount = 1 shl tableBits
        val out = ByteArrayOutputStream(frames.size * width * height / 4)

        // Header
        out.write("GIF89a".toByteArray(Charsets.US_ASCII))
        // Logical Screen Descriptor
        writeShort(out, width)
        writeShort(out, height)
        out.write(0xF0 or (tableBits - 1)) // Global Color Table flag + size
        out.write(0) // Background color index
        out.write(0) // Pixel aspect ratio

        // Uniform RGB palette (fast, predictable quantization across all frames)
        val palette = buildPalette(colorCount)
        out.write(palette)

        // NETSCAPE2.0 infinite loop extension
        out.write(0x21)
        out.write(0xFF)
        out.write(11)
        out.write("NETSCAPE2.0".toByteArray(Charsets.US_ASCII))
        out.write(3)
        out.write(1)
        writeShort(out, 0) // loop forever
        out.write(0)

        val pixels = IntArray(width * height)
        val indexed = ByteArray(width * height)

        for (bmp in frames) {
            // Graphic Control Extension
            out.write(0x21)
            out.write(0xF9)
            out.write(4)
            out.write(0x04) // disposal: leave in place
            writeShort(out, delayCs.coerceAtLeast(2))
            out.write(0) // transparent index (unused)
            out.write(0)

            // Image Descriptor
            out.write(0x2C)
            writeShort(out, 0)
            writeShort(out, 0)
            writeShort(out, width)
            writeShort(out, height)
            out.write(0) // no local color table

            bmp.getPixels(pixels, 0, width, 0, 0, width, height)
            for (i in pixels.indices) {
                indexed[i] = mapPixelToPaletteIndex(pixels[i], colorCount).toByte()
            }
            LzwEncoder(indexed, tableBits).encode(out)
        }

        // Trailer
        out.write(0x3B)
        return out.toByteArray()
    }

    private fun buildPalette(colorCount: Int): ByteArray {
        val table = ByteArray(colorCount * 3)
        val rLevels = when (colorCount) {
            128 -> 6
            64 -> 4
            else -> 4
        }
        val gLevels = when (colorCount) {
            128 -> 6
            64 -> 4
            else -> 4
        }
        val bLevels = when (colorCount) {
            128 -> 3
            64 -> 4
            else -> 2
        }
        var idx = 0
        for (ri in 0 until rLevels) {
            for (gi in 0 until gLevels) {
                for (bi in 0 until bLevels) {
                    if (idx >= colorCount) break
                    val r = (ri * 255) / (rLevels - 1).coerceAtLeast(1)
                    val g = (gi * 255) / (gLevels - 1).coerceAtLeast(1)
                    val b = (bi * 255) / (bLevels - 1).coerceAtLeast(1)
                    table[idx * 3] = r.toByte()
                    table[idx * 3 + 1] = g.toByte()
                    table[idx * 3 + 2] = b.toByte()
                    idx++
                }
            }
        }
        // Fill remaining slots with neutral grays for smooth skin tones / dark UI
        val rem = colorCount - idx
        for (k in 0 until rem) {
            val g = if (rem <= 1) 128 else (k * 255) / (rem - 1)
            table[(idx + k) * 3] = g.toByte()
            table[(idx + k) * 3 + 1] = g.toByte()
            table[(idx + k) * 3 + 2] = g.toByte()
        }
        return table
    }

    private fun mapPixelToPaletteIndex(argb: Int, colorCount: Int): Int {
        val r = (argb shr 16) and 0xFF
        val g = (argb shr 8) and 0xFF
        val b = argb and 0xFF
        val rLevels: Int
        val gLevels: Int
        val bLevels: Int
        when (colorCount) {
            128 -> { rLevels = 6; gLevels = 6; bLevels = 3 }
            64 -> { rLevels = 4; gLevels = 4; bLevels = 4 }
            else -> { rLevels = 4; gLevels = 4; bLevels = 2 }
        }
        val ri = ((r * (rLevels - 1) + 127) / 255).coerceIn(0, rLevels - 1)
        val gi = ((g * (gLevels - 1) + 127) / 255).coerceIn(0, gLevels - 1)
        val bi = ((b * (bLevels - 1) + 127) / 255).coerceIn(0, bLevels - 1)
        return ((ri * gLevels + gi) * bLevels + bi).coerceIn(0, colorCount - 1)
    }

    private fun writeShort(out: ByteArrayOutputStream, v: Int) {
        out.write(v and 0xFF)
        out.write((v shr 8) and 0xFF)
    }

    /** Standard GIF89a LZW variable-length sub-block encoder. */
    private class LzwEncoder(private val pixels: ByteArray, colorDepth: Int) {
        private val initCodeSize = colorDepth.coerceAtLeast(2)
        private val clearCode = 1 shl initCodeSize
        private val eofCode = clearCode + 1
        private val maxBits = 12
        private val maxMaxCode = 1 shl maxBits
        private val hashSize = 5003
        private val htab = IntArray(hashSize) { -1 }
        private val codetab = IntArray(hashSize)
        private val accum = ByteArray(256)
        private var aCount = 0
        private var curAccum = 0
        private var curBits = 0
        private var nBits = initCodeSize + 1
        private var maxCode = (1 shl nBits) - 1
        private var freeEnt = eofCode + 1
        private var clearFlg = false
        private var curPixel = 0

        fun encode(out: ByteArrayOutputStream) {
            out.write(initCodeSize)
            var ent = nextPixel()
            var hshift = 0
            var fcode = hashSize
            while (fcode < 65536) {
                hshift++
                fcode *= 2
            }
            hshift = 8 - hshift
            htab.fill(-1)
            outputCode(clearCode, out)

            var c = nextPixel()
            while (c != -1) {
                fcode = (c shl maxBits) + ent
                var i = (c shl hshift) xor ent
                if (htab[i] == fcode) {
                    ent = codetab[i]
                    c = nextPixel()
                    continue
                }
                if (htab[i] >= 0) {
                    var disp = hashSize - i
                    if (i == 0) disp = 1
                    var matched = false
                    while (true) {
                        i -= disp
                        if (i < 0) i += hashSize
                        if (htab[i] == fcode) {
                            ent = codetab[i]
                            matched = true
                            break
                        }
                        if (htab[i] < 0) break
                    }
                    if (matched) {
                        c = nextPixel()
                        continue
                    }
                }
                outputCode(ent, out)
                ent = c
                if (freeEnt < maxMaxCode) {
                    codetab[i] = freeEnt++
                    htab[i] = fcode
                } else {
                    htab.fill(-1)
                    freeEnt = clearCode + 2
                    clearFlg = true
                    outputCode(clearCode, out)
                }
                c = nextPixel()
            }
            outputCode(ent, out)
            outputCode(eofCode, out)
            flushChar(out)
            out.write(0) // block terminator
        }

        private fun nextPixel(): Int {
            if (curPixel >= pixels.size) return -1
            return pixels[curPixel++].toInt() and 0xFF
        }

        private fun outputCode(code: Int, out: ByteArrayOutputStream) {
            curAccum = curAccum and MASKS[curBits]
            curAccum = if (curBits > 0) curAccum or (code shl curBits) else code
            curBits += nBits
            while (curBits >= 8) {
                charOut((curAccum and 0xFF).toByte(), out)
                curAccum = curAccum shr 8
                curBits -= 8
            }
            if (freeEnt > maxCode || clearFlg) {
                if (clearFlg) {
                    nBits = initCodeSize + 1
                    maxCode = (1 shl nBits) - 1
                    clearFlg = false
                } else {
                    nBits++
                    maxCode = if (nBits == maxBits) maxMaxCode else (1 shl nBits) - 1
                }
            }
            if (code == eofCode) {
                while (curBits > 0) {
                    charOut((curAccum and 0xFF).toByte(), out)
                    curAccum = curAccum shr 8
                    curBits -= 8
                }
                flushChar(out)
            }
        }

        private fun charOut(c: Byte, out: ByteArrayOutputStream) {
            accum[aCount++] = c
            if (aCount >= 254) flushChar(out)
        }

        private fun flushChar(out: ByteArrayOutputStream) {
            if (aCount > 0) {
                out.write(aCount)
                out.write(accum, 0, aCount)
                aCount = 0
            }
        }

        companion object {
            private val MASKS = intArrayOf(
                0x0000, 0x0001, 0x0003, 0x0007, 0x000F, 0x001F, 0x003F, 0x007F,
                0x00FF, 0x01FF, 0x03FF, 0x07FF, 0x0FFF, 0x1FFF, 0x3FFF, 0x7FFF, 0xFFFF
            )
        }
    }
}
