package com.huytranst.configscan.ui

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Environment
import android.provider.MediaStore
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import androidx.core.content.FileProvider
import com.huytranst.configscan.data.InvoiceCompanySettings
import com.huytranst.configscan.data.InvoiceFormatters
import com.huytranst.configscan.data.LocalInvoiceRecord
import java.io.File
import java.io.FileOutputStream
import java.util.Calendar
import java.util.Date

object InvoiceBitmapRenderer {
    fun render(record: LocalInvoiceRecord, company: InvoiceCompanySettings): Bitmap {
        val width = 1080
        val pad = 48f
        val navy = Color.rgb(27, 54, 93)
        val lightBg = Color.rgb(244, 247, 250)
        val totalBg = Color.rgb(229, 235, 242)
        val borderGray = Color.rgb(215, 222, 230)

        val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = navy; textSize = 36f; typeface = Typeface.DEFAULT_BOLD
        }
        val subPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.DKGRAY; textSize = 24f
        }
        val docTitlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = navy; textSize = 54f; typeface = Typeface.DEFAULT_BOLD; textAlign = Paint.Align.CENTER
        }
        val datePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.GRAY; textSize = 24f; typeface = Typeface.create(Typeface.DEFAULT, Typeface.ITALIC); textAlign = Paint.Align.CENTER
        }
        val labelPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = navy; textSize = 25f; typeface = Typeface.DEFAULT_BOLD
        }
        val bodyPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.BLACK; textSize = 25f
        }
        val descPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(90, 100, 115); textSize = 21f
        }
        val thPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE; textSize = 22f; typeface = Typeface.DEFAULT_BOLD
        }
        val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = borderGray; strokeWidth = 2f }
        val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)

        // Tính chiều cao động
        var yEst = 60f
        yEst += 140f // Header công ty
        yEst += 130f // Tiêu đề chứng từ
        yEst += 190f // Khung thông tin khách hàng
        yEst += 70f  // Header bảng

        val itemColWidth = (width - pad * 2 - 70f - 140f - 150f - 180f).toInt()
        val rowLayouts = record.items.map { item ->
            val titleLayout = StaticLayout.Builder.obtain(item.name, 0, item.name.length, bodyPaint, itemColWidth).build()
            val descLayout = if (item.descriptionText.isNotBlank()) {
                StaticLayout.Builder.obtain(item.descriptionText, 0, item.descriptionText.length, descPaint, itemColWidth).build()
            } else null
            val h = maxOf(68f, titleLayout.height + (descLayout?.height ?: 0) + 28f)
            Triple(titleLayout, descLayout, h)
        }
        yEst += rowLayouts.sumOf { it.third.toDouble() }.toFloat()
        yEst += 85f // Tổng cộng
        yEst += 70f // Bằng chữ
        val noteLines = record.notes.lines().map { it.trim() }.filter { it.isNotEmpty() }
        if (noteLines.isNotEmpty()) {
            yEst += 50f + noteLines.size * 34f
        }
        yEst += 210f // Chữ ký

        val bitmap = Bitmap.createBitmap(width, maxOf(1200, yEst.toInt()), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.WHITE)

        var y = 60f
        val compName = company.name.ifBlank { "QUỐC HUY CAMERA" }.uppercase()
        canvas.drawText(compName, pad, y + 32f, titlePaint)
        y += 42f
        if (company.subtitle.isNotBlank()) {
            canvas.drawText(company.subtitle, pad, y + 24f, subPaint)
            y += 32f
        }
        if (company.phone.isNotBlank()) {
            canvas.drawText("SĐT / Hotline: ${company.phone}", pad, y + 24f, labelPaint)
            y += 34f
        }
        y += 14f
        canvas.drawLine(pad, y, width - pad, y, Paint().apply { color = navy; strokeWidth = 3f })
        y += 58f

        canvas.drawText(record.documentType.label, width / 2f, y, docTitlePaint)
        y += 34f
        val cal = Calendar.getInstance().apply { time = Date(record.dateMs) }
        val dateStr = "Ngày ${cal.get(Calendar.DAY_OF_MONTH)} tháng ${cal.get(Calendar.MONTH) + 1} năm ${cal.get(Calendar.YEAR)}"
        canvas.drawText(dateStr, width / 2f, y, datePaint)
        y += 38f

        // Khung thông tin khách hàng
        val boxTop = y
        val boxLines = mutableListOf<Pair<String, String>>()
        val custDisplay = buildString {
            append(record.customerName.ifBlank { "Khách lẻ" })
            if (record.customerPhone.isNotBlank()) append("  •  SĐT: ${record.customerPhone}")
        }
        boxLines.add("Tên khách hàng:" to custDisplay)
        if (record.customerAddress.isNotBlank()) {
            boxLines.add("Địa chỉ:" to record.customerAddress)
        }
        boxLines.add("Nội dung công việc:" to record.jobTitle.ifBlank { "Lắp đặt & cấu hình hệ thống Camera" })
        val boxHeight = 32f + boxLines.size * 42f
        fillPaint.color = lightBg
        canvas.drawRoundRect(RectF(pad, boxTop, width - pad, boxTop + boxHeight), 10f, 10f, fillPaint)
        fillPaint.color = navy
        canvas.drawRect(pad, boxTop, pad + 10f, boxTop + boxHeight, fillPaint)
        var by = boxTop + 42f
        boxLines.forEach { (k, v) ->
            canvas.drawText(k, pad + 26f, by, labelPaint)
            canvas.drawText(v, pad + 280f, by, bodyPaint)
            by += 42f
        }
        y = boxTop + boxHeight + 30f

        // Bảng hạng mục
        val tableLeft = pad
        val tableRight = width - pad
        val colStt = tableLeft + 65f
        val colQty = tableRight - 460f
        val colPrice = tableRight - 310f
        val colTotal = tableRight - 160f

        fillPaint.color = navy
        canvas.drawRect(tableLeft, y, tableRight, y + 64f, fillPaint)
        canvas.drawText("STT", tableLeft + 14f, y + 40f, thPaint)
        canvas.drawText("HẠNG MỤC / NỘI DUNG", colStt + 10f, y + 40f, thPaint)
        canvas.drawText("SL", colQty + 28f, y + 40f, thPaint)
        canvas.drawText("ĐƠN GIÁ", colPrice + 10f, y + 40f, thPaint)
        canvas.drawText("THÀNH TIỀN", colTotal + 6f, y + 40f, thPaint)
        y += 64f

        record.items.forEachIndexed { idx, item ->
            val (tLay, dLay, rowH) = rowLayouts[idx]
            fillPaint.color = if (idx % 2 == 1) Color.rgb(250, 251, 253) else Color.WHITE
            canvas.drawRect(tableLeft, y, tableRight, y + rowH, fillPaint)
            canvas.drawText("${idx + 1}", tableLeft + 24f, y + 40f, bodyPaint)

            canvas.save()
            canvas.translate(colStt + 10f, y + 14f)
            tLay.draw(canvas)
            if (dLay != null) {
                canvas.translate(0f, tLay.height + 4f)
                dLay.draw(canvas)
            }
            canvas.restore()

            canvas.drawText("${item.quantity} ${item.unit}", colQty + 10f, y + 40f, bodyPaint)
            canvas.drawText(InvoiceFormatters.formatCurrency(item.price), colPrice + 10f, y + 40f, bodyPaint)
            canvas.drawText(InvoiceFormatters.formatCurrency(item.total), colTotal + 10f, y + 40f, labelPaint)
            y += rowH
            canvas.drawLine(tableLeft, y, tableRight, y, linePaint)
        }

        // Tổng cộng
        fillPaint.color = totalBg
        canvas.drawRect(tableLeft, y, tableRight, y + 72f, fillPaint)
        canvas.drawText("TỔNG CỘNG:", colPrice - 60f, y + 46f, labelPaint)
        val totalStr = "${InvoiceFormatters.formatCurrency(record.totalAmount)} đ"
        canvas.drawText(totalStr, colTotal + 6f, y + 46f, TextPaint(labelPaint).apply { color = Color.rgb(185, 28, 28); textSize = 28f })
        y += 108f

        val words = "Số tiền bằng chữ: ${InvoiceFormatters.numberToVietnameseWords(record.totalAmount.toLong())}"
        canvas.drawText(words, pad, y, subPaint)
        y += 42f

        if (noteLines.isNotEmpty()) {
            canvas.drawText("Ghi chú:", pad, y, labelPaint)
            y += 32f
            noteLines.forEach { line ->
                canvas.drawText("• $line", pad + 16f, y, descPaint.apply { textSize = 23f })
                y += 32f
            }
            y += 16f
        }

        y += 36f
        canvas.drawText("Khách hàng", pad + 120f, y, labelPaint)
        canvas.drawText("Người lập phiếu", width - pad - 240f, y, labelPaint)
        y += 32f
        canvas.drawText("(Ký, ghi rõ họ tên)", pad + 100f, y, descPaint)
        canvas.drawText("(Ký, ghi rõ họ tên)", width - pad - 250f, y, descPaint)
        y += 50f
        canvas.drawText(company.name.ifBlank { "Quốc Huy Camera" }, width - pad - 260f, y, labelPaint)

        return bitmap
    }

    fun shareBitmap(context: Context, bitmap: Bitmap, title: String) {
        val dir = File(context.cacheDir, "invoices").apply { mkdirs() }
        val file = File(dir, "invoice_${System.currentTimeMillis()}.png")
        FileOutputStream(file).use { out -> bitmap.compress(Bitmap.CompressFormat.PNG, 100, out) }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, title)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, "Chia sẻ hình ảnh"))
    }

    fun saveToGallery(context: Context, bitmap: Bitmap): Boolean {
        return try {
            val cv = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "ConfigScan_${System.currentTimeMillis()}.png")
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/ConfigScan")
            }
            val uri = context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, cv) ?: return false
            context.contentResolver.openOutputStream(uri)?.use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            }
            true
        } catch (_: Exception) {
            false
        }
    }
}
