package com.example.lumen.mistakes

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.media.ExifInterface
import android.net.Uri
import java.io.File
import java.io.FileOutputStream
import kotlin.math.max

data class ProcessedMistakeImage(
    val path: String,
    val ocrText: String
)

object MistakeImageProcessor {
    suspend fun process(
        context: Context,
        uri: Uri,
        directory: File,
        index: Int
    ): ProcessedMistakeImage? {
        val bitmap = loadBitmap(context, uri) ?: return null
        val cropped = autoCrop(bitmap)
        val enhanced = enhance(cropped)
        if (cropped !== bitmap) bitmap.recycle()
        directory.mkdirs()
        val file = File(directory, "question-${index + 1}.jpg")
        runCatching {
            FileOutputStream(file).use { output ->
                enhanced.compress(Bitmap.CompressFormat.JPEG, 90, output)
            }
        }.onFailure { return null }
        val text = runCatching {
            com.example.lumen.ocr.OcrService.recognize(enhanced)
        }.getOrDefault("")
        enhanced.recycle()
        if (cropped !== enhanced && cropped !== bitmap) cropped.recycle()
        return ProcessedMistakeImage(file.absolutePath, text)
    }

    private fun loadBitmap(context: Context, uri: Uri): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, bounds)
        }
        var sample = 1
        while (max(bounds.outWidth, bounds.outHeight) / sample > 2400) sample *= 2
        val options = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        var bitmap = context.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, options)
        } ?: return null
        val rotation = runCatching {
            context.contentResolver.openInputStream(uri)?.use { stream ->
                val exif = ExifInterface(stream)
                when (
                    exif.getAttributeInt(
                        ExifInterface.TAG_ORIENTATION,
                        ExifInterface.ORIENTATION_NORMAL
                    )
                ) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                    ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                    ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                    else -> 0f
                }
            } ?: 0f
        }.getOrDefault(0f)
        if (rotation != 0f) {
            val matrix = android.graphics.Matrix().apply { postRotate(rotation) }
            val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            if (rotated !== bitmap) bitmap.recycle()
            bitmap = rotated
        }
        return bitmap
    }

    private fun autoCrop(bitmap: Bitmap): Bitmap {
        val width = bitmap.width
        val height = bitmap.height
        if (width < 20 || height < 20) return bitmap
        var left = width
        var right = 0
        var top = height
        var bottom = 0
        val stepX = max(1, width / 160)
        val stepY = max(1, height / 220)
        for (y in 0 until height step stepY) {
            for (x in 0 until width step stepX) {
                val color = bitmap.getPixel(x, y)
                val r = android.graphics.Color.red(color)
                val g = android.graphics.Color.green(color)
                val b = android.graphics.Color.blue(color)
                val luminance = (r * 0.299 + g * 0.587 + b * 0.114).toInt()
                if (luminance < 242) {
                    if (x < left) left = x
                    if (x > right) right = x
                    if (y < top) top = y
                    if (y > bottom) bottom = y
                }
            }
        }
        if (right <= left || bottom <= top) return bitmap
        val paddingX = ((right - left) * 0.025f).toInt().coerceAtLeast(4)
        val paddingY = ((bottom - top) * 0.025f).toInt().coerceAtLeast(4)
        val x = (left - paddingX).coerceAtLeast(0)
        val y = (top - paddingY).coerceAtLeast(0)
        val w = (right - left + paddingX * 2).coerceAtMost(width - x)
        val h = (bottom - top + paddingY * 2).coerceAtMost(height - y)
        if (w < width * 0.35f || h < height * 0.35f) return bitmap
        return Bitmap.createBitmap(bitmap, x, y, w, h)
    }

    private fun enhance(bitmap: Bitmap): Bitmap {
        val output = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            colorFilter = ColorMatrixColorFilter(
                ColorMatrix(
                    floatArrayOf(
                        1.12f, 0f, 0f, 0f, 8f,
                        0f, 1.12f, 0f, 0f, 8f,
                        0f, 0f, 1.12f, 0f, 8f,
                        0f, 0f, 0f, 1f, 0f
                    )
                )
            )
        }
        canvas.drawBitmap(bitmap, 0f, 0f, paint)
        return output
    }

    fun loadThumbnail(path: String, maxSize: Int = 900): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0) return null
        var sample = 1
        while (max(bounds.outWidth, bounds.outHeight) / sample > maxSize) sample *= 2
        return BitmapFactory.decodeFile(
            path,
            BitmapFactory.Options().apply { inSampleSize = sample }
        )
    }
}
