package com.huytranst.configscan.network

import com.huytranst.configscan.data.WarrantyResultItem
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.Locale

object WarrantyService {
    suspend fun checkWarranty(sn: String): List<WarrantyResultItem> = coroutineScope {
        val clean = sn.trim().uppercase(Locale.US)
        if (clean.isEmpty()) return@coroutineScope emptyList()
        val a = async(Dispatchers.IO) { queryDss(clean) }
        val b = async(Dispatchers.IO) { queryKbt(clean) }
        val c = async(Dispatchers.IO) { queryVinago(clean) }
        val d = async(Dispatchers.IO) { queryDahuaGlobal(clean) }
        a.await() + b.await() + c.await() + d.await()
    }

    private fun queryDss(sn: String): List<WarrantyResultItem> {
        return try {
            val conn = (URL("https://app.dahua.vn:7778/Api.svc/Web/TraCuuBaoHanhTheoSeria?seria=$sn").openConnection() as HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 8000
                setRequestProperty("Accept", "application/json, text/plain, */*")
            }
            val root = JSONObject(conn.inputStream.bufferedReader().readText())
            val dRaw = root.opt("d") ?: return emptyList()
            val arr = if (dRaw is String) JSONArray(dRaw) else (dRaw as? JSONArray ?: return emptyList())
            (0 until arr.length()).map { i ->
                val it = arr.getJSONObject(i)
                val remDays = if (it.has("SoNgayBaoHanhConLai")) it.optInt("SoNgayBaoHanhConLai") else null
                val exportDate = it.optString("NgayXuat", "")
                val thang = it.optInt("SoThangBaoHanh", 24)
                WarrantyResultItem(
                    supplier = "DSS TECH.,JSC (Dahua Vietnam)",
                    productCode = it.optString("MaHangHoa", ""),
                    productName = it.optString("TenHangHoa", "Camera IPC Dahua/Imou"),
                    serialNumber = it.optString("SoSeria", sn),
                    exportDate = exportDate,
                    warrantyMonths = "$thang tháng",
                    expireDate = "",
                    remainingDays = remDays,
                    dealer = it.optString("TenMD", "").replace("Cng Ty", "Công Ty"),
                    warehouse = it.optString("TenKho", "").replace("Kho hng", "Kho hàng"),
                    isValid = (remDays ?: -1) > 0,
                    isProductOnly = false
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun queryDahuaGlobal(sn: String): List<WarrantyResultItem> {
        return try {
            val conn = (URL("https://supportapi.dahuasecurity.com/support/api/doc/docOverseasProduct/selectInfoBtSN?serialNumber=$sn").openConnection() as HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 8000
                setRequestProperty("Referer", "https://support.dahuasecurity.com/")
            }
            val root = JSONObject(conn.inputStream.bufferedReader().readText())
            val obj = root.optJSONObject("data") ?: return emptyList()
            val inModel = obj.optString("inModel", "")
            val prodName = obj.optString("prodName", "")
            if (inModel.isBlank() && prodName.isBlank()) return emptyList()
            listOf(
                WarrantyResultItem(
                    supplier = "Dahua Global Official Support",
                    productCode = inModel,
                    productName = prodName.ifBlank { "Thiết bị Dahua / Imou" },
                    serialNumber = obj.optString("serialNumber", sn),
                    exportDate = "",
                    warrantyMonths = "",
                    expireDate = "",
                    remainingDays = null,
                    dealer = "Dahua Overseas",
                    warehouse = "",
                    isValid = true,
                    isProductOnly = true
                )
            )
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun queryKbt(sn: String): List<WarrantyResultItem> {
        return try {
            val conn1 = (URL("https://kabegroup.vn/kabet/online/").openConnection() as HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 8000
            }
            val html1 = conn1.inputStream.bufferedReader().readText()
            val tokenMatch = Regex("name=[\"']_token[\"']\\s+value=[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE).find(html1)
            val token = tokenMatch?.groupValues?.getOrNull(1) ?: return emptyList()

            val conn2 = (URL("https://kabegroup.vn/kabet/online/").openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 8000
                readTimeout = 8000
                doOutput = true
                setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
            }
            val body = "_token=${URLEncoder.encode(token, "UTF-8")}&txtSN=${URLEncoder.encode(sn, "UTF-8")}"
            conn2.outputStream.use { it.write(body.toByteArray()) }
            val html2 = conn2.inputStream.bufferedReader().readText()
            val lower = html2.lowercase()
            if (!lower.contains("không tìm thấy") && !lower.contains("khong tim thay") &&
                (lower.contains("bảo hành") || lower.contains("serial") || lower.contains(sn.lowercase()))
            ) {
                val expire = Regex("(\\d{2}/\\d{2}/\\d{4}|\\d{4}-\\d{2}-\\d{2})").find(html2)?.value ?: "Còn hạn bảo hành"
                listOf(
                    WarrantyResultItem(
                        supplier = "KBT / KABE T DISTRIBUTION (KBVISION)",
                        productCode = "Thiết bị KBVISION / KBT",
                        productName = "Camera / Đầu ghi KBVISION",
                        serialNumber = sn,
                        exportDate = "--",
                        warrantyMonths = "--",
                        expireDate = expire,
                        remainingDays = null,
                        dealer = "KBT / KBVISION Group",
                        warehouse = "Kho KBT Việt Nam",
                        isValid = true,
                        isProductOnly = false
                    )
                )
            } else emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun queryVinago(sn: String): List<WarrantyResultItem> {
        return try {
            val conn = (URL("https://baohanh.vinagoco.vn/?code=$sn").openConnection() as HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 8000
            }
            val html = conn.inputStream.bufferedReader().readText()
            val lower = html.lowercase()
            if (lower.contains(sn.lowercase()) && !lower.contains("không tìm thấy") && !lower.contains("khong tim thay")) {
                val model = Regex("Model\\s*[:\\s]+([^\\r\\n<]+)", RegexOption.IGNORE_CASE).find(html)?.groupValues?.getOrNull(1)?.trim() ?: ""
                val expire = Regex("(\\d{4}-\\d{2}-\\d{2}|\\d{2}/\\d{2}/\\d{4})").find(html)?.value ?: ""
                if (model.isNotEmpty() || expire.isNotEmpty()) {
                    listOf(
                        WarrantyResultItem(
                            supplier = "VINAGO CO., LTD (Phân Phối Dahua/Imou)",
                            productCode = model.ifBlank { "Thiết bị Vinago" },
                            productName = "Thiết bị phân phối Vinago",
                            serialNumber = sn,
                            exportDate = "--",
                            warrantyMonths = "--",
                            expireDate = expire.ifBlank { "Còn hạn bảo hành" },
                            remainingDays = null,
                            dealer = "VINAGO Co., Ltd",
                            warehouse = "Kho Vinago",
                            isValid = true,
                            isProductOnly = false
                        )
                    )
                } else emptyList()
            } else emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }
}
