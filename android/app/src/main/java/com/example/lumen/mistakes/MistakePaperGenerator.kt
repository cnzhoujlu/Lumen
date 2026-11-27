package com.example.lumen.mistakes

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import com.example.lumen.data.model.Mistake
import com.example.lumen.domain.MistakeParser
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.min

object MistakePaperGenerator {
    private const val PAGE_WIDTH = 595
    private const val PAGE_HEIGHT = 842
    private const val MARGIN = 44f

    fun generate(
        context: Context,
        mistakes: List<Mistake>,
        includeAnswers: Boolean
    ): File {
        val document = PdfDocument()
        val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = 19f
            isFakeBoldText = true
            color = android.graphics.Color.BLACK
        }
        val bodyPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = 11f
            color = android.graphics.Color.BLACK
        }
        val smallPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = 9f
            color = android.graphics.Color.DKGRAY
        }
        val answerPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = 10f
            color = android.graphics.Color.rgb(11, 143, 122)
        }

        var page = document.startPage(
            PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 1).create()
        )
        var canvas = page.canvas
        var y = MARGIN
        var pageNumber = 1

        fun newPage() {
            document.finishPage(page)
            pageNumber++
            page = document.startPage(
                PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, pageNumber).create()
            )
            canvas = page.canvas
            y = MARGIN
        }

        fun ensure(space: Float) {
            if (y + space > PAGE_HEIGHT - MARGIN) newPage()
        }

        fun drawParagraph(text: String, paint: TextPaint, width: Int = (PAGE_WIDTH - MARGIN * 2).toInt()): Float {
            val layout = StaticLayout.Builder
                .obtain(text, 0, text.length, paint, width)
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setLineSpacing(2f, 1f)
                .build()
            layout.draw(canvas)
            val height = layout.height.toFloat()
            y += height
            return height
        }

        val date = SimpleDateFormat("yyyy年M月d日", Locale.CHINA).format(Date())
        drawParagraph("Lumen 错题卷", titlePaint)
        y += 4f
        drawParagraph("生成于 $date · 共 ${mistakes.size} 题 · ${if (includeAnswers) "含答案" else "不含答案"}", smallPaint)
        y += 14f

        mistakes.forEachIndexed { index, mistake ->
            ensure(80f)
            val label = "${index + 1}. [${MistakeParser.typeLabel(mistake.questionType)}]"
            drawParagraph(
                label,
                TextPaint(bodyPaint).apply { isFakeBoldText = true; textSize = 12f }
            )
            y += 2f
            if (mistake.stem.isNotBlank()) {
                drawParagraph(mistake.stem, bodyPaint)
                y += 4f
            }
            mistake.options.forEach { option ->
                ensure(16f)
                drawParagraph("   $option", bodyPaint)
            }
            mistake.imagePaths.forEach { path ->
                val bitmap = BitmapFactory.decodeFile(path) ?: return@forEach
                val maxWidth = (PAGE_WIDTH - MARGIN * 2).toInt()
                val scale = min(
                    maxWidth.toFloat() / bitmap.width,
                    250f / bitmap.height
                ).coerceAtMost(1.2f)
                val width = (bitmap.width * scale).toInt()
                val height = (bitmap.height * scale).toInt()
                ensure(height + 12f)
                canvas.drawBitmap(
                    bitmap,
                    null,
                    android.graphics.RectF(
                        MARGIN,
                        y,
                        MARGIN + width,
                        y + height
                    ),
                    null
                )
                y += height + 8f
                bitmap.recycle()
            }
            if (includeAnswers && mistake.answer.isNotBlank()) {
                ensure(20f)
                y += 4f
                drawParagraph("答案：${mistake.answer}", answerPaint)
            }
            y += 14f
        }

        document.finishPage(page)
        val directory = File(context.cacheDir, "papers").apply { mkdirs() }
        val file = File(
            directory,
            "Lumen-错题卷-${System.currentTimeMillis()}.pdf"
        )
        FileOutputStream(file).use { document.writeTo(it) }
        document.close()
        return file
    }
}
