package com.huytranst.configscan.data

import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID

enum class InvoiceDocumentType(val label: String) {
    RECEIPT("PHIẾU THU"),
    INVOICE("HÓA ĐƠN"),
    QUOTE("BÁO GIÁ")
}

data class CatalogProduct(
    val id: String = UUID.randomUUID().toString(),
    var name: String,
    var descriptionText: String,
    var unit: String,
    var price: Double
)

data class LocalInvoiceItem(
    val id: String = UUID.randomUUID().toString(),
    var name: String,
    var descriptionText: String = "",
    var unit: String = "Cái",
    var quantity: Int = 1,
    var price: Double = 0.0
) {
    val total: Double get() = quantity * price
}

data class LocalInvoiceRecord(
    val id: String = UUID.randomUUID().toString(),
    var documentType: InvoiceDocumentType = InvoiceDocumentType.RECEIPT,
    var dateMs: Long = System.currentTimeMillis(),
    var customerName: String = "",
    var customerPhone: String = "",
    var customerAddress: String = "",
    var jobTitle: String = "",
    var items: List<LocalInvoiceItem> = emptyList(),
    var notes: String = DEFAULT_NOTES,
    var createdAtMs: Long = System.currentTimeMillis()
) {
    val totalAmount: Double get() = items.sumOf { it.total }
    val monthYearKey: String
        get() = SimpleDateFormat("MM/yyyy", Locale.getDefault()).format(Date(dateMs))

    companion object {
        const val DEFAULT_NOTES =
            "Tặng Hộp Chống Nước\nTặng 3m dây điện / 1 camera\nDây cáp camera tính theo thực tế 1m 8.000đ\nBảo hành 2 năm"
    }
}

data class SavedCustomer(
    val id: String = UUID.randomUUID().toString(),
    var name: String,
    var phone: String,
    var address: String = "",
    var lastJobTitle: String = "",
    var updatedAtMs: Long = System.currentTimeMillis()
)

data class DebtRecord(
    val id: String = UUID.randomUUID().toString(),
    var dateMs: Long = System.currentTimeMillis(),
    var customerName: String = "",
    var customerPhone: String = "",
    var customerAddress: String = "",
    var descriptionText: String = "",
    var debtAmount: Double = 0.0,
    var isPaid: Boolean = false,
    var createdAtMs: Long = System.currentTimeMillis()
)

data class InvoiceCompanySettings(
    var name: String = "QUỐC HUY CAMERA",
    var subtitle: String = "Chuyên Lắp Đặt Camera & Hệ Thống Mạng",
    var phone: String = "0909080119"
)

object InvoiceFormatters {
    fun formatCurrency(value: Double): String {
        val symbols = DecimalFormatSymbols(Locale.US).apply {
            groupingSeparator = '.'
        }
        val df = DecimalFormat("#,##0", symbols)
        return df.format(value)
    }

    fun formatDateShort(ms: Long): String {
        return SimpleDateFormat("dd/MM/yyyy", Locale.getDefault()).format(Date(ms))
    }

    fun numberToVietnameseWords(amount: Long): String {
        if (amount <= 0) return "Không đồng."
        val digits = arrayOf("không", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín")
        val units = arrayOf("", "nghìn", "triệu", "tỷ")

        fun readThreeDigits(n: Int, showZeroHundred: Boolean): String {
            val tram = n / 100
            val chuc = (n % 100) / 10
            val donvi = n % 10
            val parts = mutableListOf<String>()
            if (tram > 0 || showZeroHundred) parts.add("${digits[tram]} trăm")
            if (chuc > 1) {
                parts.add("${digits[chuc]} mươi")
                when (donvi) {
                    1 -> parts.add("mốt")
                    5 -> parts.add("lăm")
                    else -> if (donvi > 0) parts.add(digits[donvi])
                }
            } else if (chuc == 1) {
                parts.add("mười")
                when (donvi) {
                    5 -> parts.add("lăm")
                    else -> if (donvi > 0) parts.add(digits[donvi])
                }
            } else if (donvi > 0) {
                if (tram > 0 || showZeroHundred) parts.add("lẻ")
                parts.add(digits[donvi])
            }
            return parts.joinToString(" ")
        }

        var num = amount
        val groups = mutableListOf<Int>()
        while (num > 0) {
            groups.add((num % 1000).toInt())
            num /= 1000
        }
        val words = mutableListOf<String>()
        for (i in groups.size - 1 downTo 0) {
            val g = groups[i]
            if (g == 0) continue
            val showZero = i < groups.size - 1
            val text = readThreeDigits(g, showZero)
            val unit = if (i < units.size) units[i] else ""
            words.add(if (unit.isEmpty()) text else "$text $unit")
        }
        val joined = words.joinToString(" ").trim()
        val cap = joined.replaceFirstChar { it.uppercase() }
        return "$cap đồng chẵn."
    }
}
