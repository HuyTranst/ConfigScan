package com.huytranst.configscan.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.UUID

data class BaoHanhUser(
    val username: String,
    val tenNhanVien: String,
    val role: String,
    val loginTimestampMs: Long
) {
    val isAdmin: Boolean
        get() = role.equals("admin", true) || username.equals("admin", true)

    val expiresAtMs: Long
        get() = loginTimestampMs + 30L * 86400_000L

    val isExpired: Boolean
        get() = System.currentTimeMillis() >= expiresAtMs
}

data class InstallationRecord(
    val id: String = UUID.randomUUID().toString(),
    val soSN: String,
    val tenKhachHang: String,
    val diaChi: String,
    val soDienThoai: String,
    val congViec: String,
    val passwordCam: String,
    val ngayLapDat: String,
    val lat: String,
    val lng: String,
    val googleMapLink: String,
    val anh1: String,
    val anh2: String,
    val anh3: String,
    val anh4: String,
    val thoiHanBaoHanh: Int,
    val nguoiNhap: String,
    val thoiGianTao: String
) {
    val imageLinks: List<String>
        get() = listOf(anh1, anh2, anh3, anh4).filter { it.isNotBlank() }

    fun warrantyInfo(): Pair<Boolean, String> {
        val f1 = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val f2 = SimpleDateFormat("dd/MM/yyyy", Locale.US)
        val parsed = runCatching { f1.parse(ngayLapDat) }.getOrNull()
            ?: runCatching { f2.parse(ngayLapDat) }.getOrNull()
            ?: return true to "BH $thoiHanBaoHanh tháng"
        val cal = Calendar.getInstance().apply {
            time = parsed
            add(Calendar.MONTH, thoiHanBaoHanh)
        }
        val expStr = f2.format(cal.time)
        return if (System.currentTimeMillis() <= cal.timeInMillis) {
            true to "Còn BH đến $expStr (${thoiHanBaoHanh}T)"
        } else {
            false to "Hết BH từ $expStr (${thoiHanBaoHanh}T)"
        }
    }
}

object BaoHanhApiService {
    const val DEFAULT_API_URL =
        "https://script.google.com/macros/s/AKfycby5NW2LmAup0J0aP8-_wRiwxuaYuirhrXS2LkR9maiJM7TObvTH_-Xot-QOBsmgwO4l/exec"

    suspend fun login(username: String, password: String): BaoHanhUser = withContext(Dispatchers.IO) {
        val u = URLEncoder.encode(username.trim(), "UTF-8")
        val p = URLEncoder.encode(password.trim(), "UTF-8")
        val url = URL("$DEFAULT_API_URL?action=login&username=$u&password=$p")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 20000
            readTimeout = 25000
            instanceFollowRedirects = true
        }
        val text = conn.inputStream.bufferedReader().readText()
        val json = JSONObject(text)
        if (!json.optBoolean("ok", false)) {
            throw IllegalStateException(json.optString("message", "Sai tài khoản hoặc mật khẩu."))
        }
        val userObj = json.optJSONObject("user")
        val uName = userObj?.optString("username", username.trim()) ?: username.trim()
        val fullName = userObj?.optString("ten_nhan_vien", uName) ?: uName
        val role = userObj?.optString("role", "user") ?: "user"
        BaoHanhUser(
            username = uName,
            tenNhanVien = fullName,
            role = role,
            loginTimestampMs = System.currentTimeMillis()
        )
    }

    suspend fun getLatestInstallations(limit: Int = 25): List<InstallationRecord> = withContext(Dispatchers.IO) {
        val url = URL("$DEFAULT_API_URL?action=getLatestInstallations&limit=$limit")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 20000
            readTimeout = 25000
            instanceFollowRedirects = true
        }
        val text = conn.inputStream.bufferedReader().readText()
        parseRows(text)
    }

    suspend fun searchInstallations(query: String): List<InstallationRecord> = withContext(Dispatchers.IO) {
        val q = URLEncoder.encode(query.trim(), "UTF-8")
        val url = URL("$DEFAULT_API_URL?action=searchInstallations&query=$q")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 20000
            readTimeout = 25000
            instanceFollowRedirects = true
        }
        val text = conn.inputStream.bufferedReader().readText()
        parseRows(text)
    }

    suspend fun saveOrUpdateInstallation(
        isUpdate: Boolean,
        id: String,
        userRole: String,
        soSN: String,
        tenKhachHang: String,
        diaChi: String,
        soDienThoai: String,
        congViec: String,
        ngayLapDat: String,
        passwordCam: String,
        thoiHanBaoHanh: Int,
        lat: String,
        lng: String,
        googleMapLink: String,
        nguoiNhap: String,
        imagesDataUrls: List<String> = emptyList(),
        existingImageUrls: List<String> = emptyList(),
        imageSlotsChanged: Boolean = false
    ): String = withContext(Dispatchers.IO) {
        val imgArr = JSONArray()
        existingImageUrls.forEach { url ->
            if (url.isNotBlank()) {
                imgArr.put(JSONObject().apply {
                    put("existingUrl", url)
                })
            }
        }
        imagesDataUrls.forEach { dataUrl ->
            if (dataUrl.isNotBlank()) {
                imgArr.put(JSONObject().apply {
                    put("dataUrl", dataUrl)
                    put("contentType", "image/jpeg")
                })
            }
        }
        val payload = JSONObject().apply {
            put("so_sn", soSN.trim())
            put("ten_khach_hang", tenKhachHang.trim())
            put("dia_chi", diaChi.trim())
            put("so_dien_thoai", soDienThoai.trim())
            put("cong_viec", congViec.trim())
            put("ngay_lap_dat", ngayLapDat.trim())
            put("password_cam", passwordCam.trim())
            put("thoi_han_bao_hanh", thoiHanBaoHanh)
            put("lat", lat.trim())
            put("lng", lng.trim())
            put("google_map_link", googleMapLink.trim())
            put("nguoi_nhap", nguoiNhap)
            put("images", imgArr)
            if (isUpdate) {
                put("id", id)
                put("user_role", userRole)
                if (imageSlotsChanged) {
                    put("imageSlotsChanged", true)
                }
            }
        }
        val body = JSONObject().apply {
            put("action", if (isUpdate) "updateInstallation" else "saveInstallation")
            put("payload", payload)
        }
        val conn = (URL(DEFAULT_API_URL).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 20000
            readTimeout = 25000
            doOutput = true
            instanceFollowRedirects = true
            setRequestProperty("Content-Type", "text/plain;charset=utf-8")
        }
        conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        val text = conn.inputStream.bufferedReader().readText()
        val json = JSONObject(text)
        if (!json.optBoolean("ok", false)) {
            throw IllegalStateException(json.optString("message", "Không thể lưu dữ liệu lắp đặt."))
        }
        json.optString("message", "Đã lưu thông tin lắp đặt thành công!")
    }

    suspend fun deleteInstallation(id: String, userRole: String): String = withContext(Dispatchers.IO) {
        val body = JSONObject().apply {
            put("action", "deleteInstallation")
            put("payload", JSONObject().apply {
                put("id", id)
                put("user_role", userRole)
            })
        }
        val conn = (URL(DEFAULT_API_URL).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 20000
            readTimeout = 25000
            doOutput = true
            instanceFollowRedirects = true
            setRequestProperty("Content-Type", "text/plain;charset=utf-8")
        }
        conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        val text = conn.inputStream.bufferedReader().readText()
        val json = JSONObject(text)
        if (!json.optBoolean("ok", false)) {
            throw IllegalStateException(json.optString("message", "Không thể xóa dữ liệu."))
        }
        json.optString("message", "Đã xóa danh sách Quét IP!")
    }

    private fun parseRows(text: String): List<InstallationRecord> {
        val trimmed = text.trim()
        val arr = when {
            trimmed.startsWith("[") -> JSONArray(trimmed)
            trimmed.startsWith("{") -> JSONObject(trimmed).optJSONArray("rows") ?: JSONArray()
            else -> return emptyList()
        }
        return (0 until arr.length()).map { i ->
            val o = arr.getJSONObject(i)
            InstallationRecord(
                id = o.optString("id", UUID.randomUUID().toString()),
                soSN = o.optString("so_sn", ""),
                tenKhachHang = o.optString("ten_khach_hang", ""),
                diaChi = o.optString("dia_chi", ""),
                soDienThoai = o.optString("so_dien_thoai", ""),
                congViec = o.optString("cong_viec", ""),
                passwordCam = o.optString("password_cam", ""),
                ngayLapDat = o.optString("ngay_lap_dat", ""),
                lat = o.optString("lat", ""),
                lng = o.optString("lng", ""),
                googleMapLink = o.optString("google_map_link", ""),
                anh1 = o.optString("anh_1", ""),
                anh2 = o.optString("anh_2", ""),
                anh3 = o.optString("anh_3", ""),
                anh4 = o.optString("anh_4", ""),
                thoiHanBaoHanh = o.optInt("thoi_han_bao_hanh", 24),
                nguoiNhap = o.optString("nguoi_nhap", ""),
                thoiGianTao = o.optString("thoi_gian_tao", "")
            )
        }
    }

    fun extractGoogleDriveFileId(rawUrl: String): String? {
        val trimmed = rawUrl.trim()
        if (trimmed.isEmpty()) return null
        val p1 = Regex("/d/([a-zA-Z0-9_-]{10,})").find(trimmed)?.groupValues?.getOrNull(1)
        if (!p1.isNullOrBlank()) return p1
        return Regex("[?&]id=([a-zA-Z0-9_-]{10,})").find(trimmed)?.groupValues?.getOrNull(1)
    }

    suspend fun fetchDriveImageBytes(rawUrl: String, fullResolution: Boolean = false): ByteArray? = withContext(Dispatchers.IO) {
        val trimmed = rawUrl.trim()
        if (trimmed.isEmpty()) return@withContext null
        val candidates = mutableListOf<String>()
        val fileId = extractGoogleDriveFileId(trimmed)
        if (fileId != null) {
            if (fullResolution) {
                candidates.add("https://lh3.googleusercontent.com/d/$fileId=s0")
                candidates.add("https://drive.google.com/uc?export=view&id=$fileId")
                candidates.add("https://drive.google.com/uc?export=download&id=$fileId")
                candidates.add("https://drive.google.com/thumbnail?id=$fileId&sz=w2400")
            } else {
                candidates.add("https://drive.google.com/thumbnail?id=$fileId&sz=w600")
                candidates.add("https://lh3.googleusercontent.com/d/$fileId=w600")
            }
        }
        candidates.add(trimmed)

        for (u in candidates) {
            try {
                val conn = (URL(u).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 15000
                    readTimeout = 20000
                    instanceFollowRedirects = true
                    setRequestProperty("User-Agent", "Mozilla/5.0")
                }
                if (conn.responseCode == 200) {
                    val bytes = conn.inputStream.readBytes()
                    if (android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size) != null) {
                        return@withContext bytes
                    }
                }
            } catch (_: Exception) {
            }
        }
        null
    }
}
