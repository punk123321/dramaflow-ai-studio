package com.dramaflow.aistudio

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.media.MediaMetadataRetriever
import android.net.Uri
import java.io.File
import java.io.FileOutputStream

/** A grid of frames of a video (a contact sheet) with the time on every tile, saved as a JPEG in the app's cache. The video is only read. */
object ContactSheetHelper {
    private const val TILE_W = 480
    private const val TILE_H = 270

    /** [video] is a content:// or file:// link, or a plain file path. */
    fun generate(context: Context, video: String, cols: Int = 4, rows: Int = 4): String {
        val c = cols.coerceIn(1, 6)
        val r = rows.coerceIn(1, 6)
        val retriever = MediaMetadataRetriever()
        try {
            if (video.startsWith("content://") || video.startsWith("file://")) {
                retriever.setDataSource(context, Uri.parse(video))
            } else {
                retriever.setDataSource(video)
            }
            val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 60000L
            val total = c * r
            val sheet = Bitmap.createBitmap(TILE_W * c, TILE_H * r, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(sheet)
            canvas.drawColor(Color.BLACK)
            val bgPaint = Paint().apply { color = Color.argb(170, 0, 0, 0) }
            val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.WHITE
                textSize = 26f
                typeface = Typeface.DEFAULT_BOLD
            }
            val bitmapPaint = Paint(Paint.FILTER_BITMAP_FLAG)
            for (i in 0 until total) {
                val timeMs = (durationMs * (i + 0.5) / total).toLong()
                val left = (i % c) * TILE_W
                val top = (i / c) * TILE_H
                val frame = try {
                    retriever.getFrameAtTime(timeMs * 1000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                } catch (e: Exception) {
                    null
                }
                if (frame != null) {
                    // The whole frame, kept in shape, centred in its tile (a vertical video gets black sides).
                    val scale = minOf(TILE_W.toFloat() / frame.width, TILE_H.toFloat() / frame.height)
                    val w = frame.width * scale
                    val h = frame.height * scale
                    val x = left + (TILE_W - w) / 2f
                    val y = top + (TILE_H - h) / 2f
                    canvas.drawBitmap(frame, null, RectF(x, y, x + w, y + h), bitmapPaint)
                    frame.recycle()
                }
                val sec = (timeMs / 1000L).toInt()
                val label = if (sec >= 3600) String.format("%d:%02d:%02d", sec / 3600, (sec % 3600) / 60, sec % 60) else String.format("%02d:%02d", sec / 60, sec % 60)
                val tw = textPaint.measureText(label)
                canvas.drawRect(left + 6f, top + 6f, left + 18f + tw, top + 40f, bgPaint)
                canvas.drawText(label, left + 12f, top + 33f, textPaint)
            }
            val outDir = File(context.cacheDir, "contact_sheets").apply { mkdirs() }
            outDir.listFiles()?.filter { it.name.startsWith("sheet_") }?.sortedBy { it.lastModified() }?.dropLast(5)?.forEach { it.delete() }
            val outFile = File(outDir, "sheet_${System.currentTimeMillis()}.jpg")
            FileOutputStream(outFile).use { out -> sheet.compress(Bitmap.CompressFormat.JPEG, 85, out) }
            sheet.recycle()
            return outFile.absolutePath
        } finally {
            retriever.release()
        }
    }
}
