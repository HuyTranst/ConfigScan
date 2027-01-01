package com.huytranst.configscan.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CloudDone
import androidx.compose.material.icons.filled.CloudDownload
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Photo
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import com.huytranst.configscan.data.LocalStore
import com.huytranst.configscan.network.BaoHanhApiService
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

data class SavedIPScanDeviceItem(
    val ip: String,
    val serialNo: String,
    val mac: String,
    val tcpPort: Int,
    val httpPort: Int,
    val brand: String,
    val deviceName: String
) {
    val key: String get() = "${ip}_${serialNo}"
    val portSummary: String get() = "TCP $tcpPort / HTTP $httpPort"
}

data class SavedIPScanRecord(
    val id: String = UUID.randomUUID().toString(),
    val customerName: String,
    val phone: String,
    val address: String = "",
    val note: String,
    val subnetPrefix: String,
    val createdAtMs: Long,
    val lat: Double?,
    val lng: Double?,
    val googleMapLink: String,
    val devices: List<SavedIPScanDeviceItem>,
    val cloudSnKey: String? = null,
    val cloudImageUrl: String? = null,
    val isSyncedToGoogle: Boolean = false
) {
    val formattedDate: String
        get() = SimpleDateFormat("dd/MM/yyyy HH:mm", Locale.getDefault()).format(Date(createdAtMs))
}

object IPScanArchiveHelper {
    fun distanceMeters(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Double {
        val r = 6_371_000.0
        val dLat = Math.toRadians(lat2 - lat1)
        val dLng = Math.toRadians(lng2 - lng1)
        val a = sin(dLat / 2) * sin(dLat / 2) +
            cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) *
            sin(dLng / 2) * sin(dLng / 2)
        val c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return r * c
    }

    fun formatDistance(meters: Double): String {
        return if (meters < 1000) "${meters.toInt()} m"
        else String.format(Locale.US, "%.2f km", meters / 1000.0)
    }

    fun parseDoubleSafe(raw: String): Double? {
        val cleaned = raw.trim().replace("'", "").replace(",", ".")
        if (cleaned.isEmpty()) return null
        return cleaned.toDoubleOrNull()
    }

    @SuppressLint("MissingPermission")
    fun getBestLastLocation(context: Context): Pair<Double, Double>? {
        val hasFine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val hasCoarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (!hasFine && !hasCoarse) return null

        val lm = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager ?: return null
        val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
        var best: Location? = null
        for (p in providers) {
            val loc = runCatching { lm.getLastKnownLocation(p) }.getOrNull() ?: continue
            if (best == null || loc.accuracy < best.accuracy) {
                best = loc
            }
        }
        return best?.let { it.latitude to it.longitude }
    }

    fun loadLocal(store: LocalStore): List<SavedIPScanRecord> {
        val raw = store.loadSavedIPScansRaw() ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val devArr = o.optJSONArray("devices") ?: JSONArray()
                val devs = (0 until devArr.length()).map { j ->
                    val d = devArr.getJSONObject(j)
                    SavedIPScanDeviceItem(
                        ip = d.optString("ip"),
                        serialNo = d.optString("serialNo"),
                        mac = d.optString("mac"),
                        tcpPort = d.optInt("tcpPort", 37777),
                        httpPort = d.optInt("httpPort", 80),
                        brand = d.optString("brand"),
                        deviceName = d.optString("deviceName")
                    )
                }
                SavedIPScanRecord(
                    id = o.optString("id"),
                    customerName = o.optString("customerName"),
                    phone = o.optString("phone"),
                    address = o.optString("address"),
                    note = o.optString("note"),
                    subnetPrefix = o.optString("subnetPrefix"),
                    createdAtMs = o.optLong("createdAtMs", System.currentTimeMillis()),
                    lat = if (o.has("lat") && !o.isNull("lat")) o.optDouble("lat") else null,
                    lng = if (o.has("lng") && !o.isNull("lng")) o.optDouble("lng") else null,
                    googleMapLink = o.optString("googleMapLink"),
                    devices = devs,
                    cloudSnKey = o.optString("cloudSnKey").ifBlank { null },
                    cloudImageUrl = o.optString("cloudImageUrl").ifBlank { null },
                    isSyncedToGoogle = o.optBoolean("isSyncedToGoogle", false)
                )
            }.sortedByDescending { it.createdAtMs }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveLocalList(store: LocalStore, list: List<SavedIPScanRecord>) {
        val arr = JSONArray()
        list.sortedByDescending { it.createdAtMs }.forEach { r ->
            val devArr = JSONArray()
            r.devices.forEach { d ->
                devArr.put(JSONObject().apply {
                    put("ip", d.ip)
                    put("serialNo", d.serialNo)
                    put("mac", d.mac)
                    put("tcpPort", d.tcpPort)
                    put("httpPort", d.httpPort)
                    put("brand", d.brand)
                    put("deviceName", d.deviceName)
                })
            }
            arr.put(JSONObject().apply {
                put("id", r.id)
                put("customerName", r.customerName)
                put("phone", r.phone)
                put("address", r.address)
                put("note", r.note)
                put("subnetPrefix", r.subnetPrefix)
                put("createdAtMs", r.createdAtMs)
                if (r.lat != null) put("lat", r.lat)
                if (r.lng != null) put("lng", r.lng)
                put("googleMapLink", r.googleMapLink)
                put("devices", devArr)
                put("cloudSnKey", r.cloudSnKey ?: "")
                put("cloudImageUrl", r.cloudImageUrl ?: "")
                put("isSyncedToGoogle", r.isSyncedToGoogle)
            })
        }
        store.saveSavedIPScansRaw(arr.toString())
    }

    fun upsertLocal(store: LocalStore, record: SavedIPScanRecord) {
        val current = loadLocal(store).toMutableList()
        val idx = current.indexOfFirst { it.id == record.id }
        if (idx >= 0) current[idx] = record else current.add(0, record)
        saveLocalList(store, current)
    }

    fun renderIPListSnapshotDataUrl(record: SavedIPScanRecord): String {
        val width = 1000
        val headerHeight = 175
        val rowHeight = 46
        val rowsCount = maxOf(1, record.devices.size)
        val height = headerHeight + rowsCount * rowHeight + 60

        val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        canvas.drawColor(android.graphics.Color.WHITE)

        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.color = android.graphics.Color.rgb(245, 125, 30)
        canvas.drawRect(0f, 0f, width.toFloat(), 64f, paint)

        paint.color = android.graphics.Color.WHITE
        paint.textSize = 24f
        paint.typeface = Typeface.DEFAULT_BOLD
        canvas.drawText("DANH SÁCH QUÉT IP - ${record.customerName.uppercase()}", 24f, 40f, paint)

        paint.color = android.graphics.Color.DKGRAY
        paint.textSize = 16f
        paint.typeface = Typeface.DEFAULT
        val coordText = if (record.lat != null && record.lng != null) {
            String.format(Locale.US, "%.6f, %.6f", record.lat, record.lng)
        } else "Chưa định vị"
        canvas.drawText("Ngày lưu: ${record.formattedDate}   |   Dải mạng: ${record.subnetPrefix}.X   |   GPS: $coordText", 24f, 95f, paint)
        if (record.note.isNotBlank()) {
            canvas.drawText("Ghi chú: ${record.note}", 24f, 122f, paint)
        }

        paint.color = android.graphics.Color.rgb(237, 242, 247)
        canvas.drawRect(20f, 136f, (width - 20).toFloat(), 170f, paint)

        paint.color = android.graphics.Color.BLACK
        paint.textSize = 15f
        paint.typeface = Typeface.DEFAULT_BOLD
        canvas.drawText("STT", 28f, 159f, paint)
        canvas.drawText("IP", 80f, 159f, paint)
        canvas.drawText("Mã SN", 255f, 159f, paint)
        canvas.drawText("MAC", 500f, 159f, paint)
        canvas.drawText("Port (TCP/HTTP)", 720f, 159f, paint)

        paint.textSize = 14f
        paint.typeface = Typeface.DEFAULT
        record.devices.forEachIndexed { idx, item ->
            val top = (headerHeight + idx * rowHeight).toFloat()
            if (idx % 2 == 1) {
                paint.color = android.graphics.Color.rgb(248, 248, 248)
                canvas.drawRect(20f, top, (width - 20).toFloat(), top + rowHeight, paint)
            }
            paint.color = android.graphics.Color.BLACK
            val baseline = top + 28f
            canvas.drawText("${idx + 1}", 28f, baseline, paint)
            canvas.drawText(item.ip, 80f, baseline, paint)
            canvas.drawText(item.serialNo.ifBlank { "-" }, 255f, baseline, paint)
            canvas.drawText(item.mac.ifBlank { "-" }, 500f, baseline, paint)
            canvas.drawText("${item.tcpPort} / ${item.httpPort}", 720f, baseline, paint)
        }

        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.JPEG, 85, out)
        val b64 = Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
        return "data:image/jpeg;base64,$b64"
    }

    suspend fun saveToGoogle(record: SavedIPScanRecord, nguoiNhap: String): SavedIPScanRecord = withContext(Dispatchers.IO) {
        val dateFmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        val snFmt = SimpleDateFormat("yyyyMMddHHmmss", Locale.US)
        val installDate = dateFmt.format(Date(record.createdAtMs))
        val snKey = record.cloudSnKey ?: "IPSCAN-${snFmt.format(Date(record.createdAtMs))}"

        val summaryLines = record.devices.mapIndexed { idx, d ->
            "${idx + 1}. IP: ${d.ip} | SN: ${d.serialNo.ifBlank { "-" }} | MAC: ${d.mac.ifBlank { "-" }} | Port: TCP ${d.tcpPort} / HTTP ${d.httpPort} | ${d.brand} ${d.deviceName}"
        }.joinToString("\n")

        val noteLine = if (record.note.isNotBlank()) "Ghi chú: ${record.note}\n" else ""
        val workText = "[IPSCAN_V1]\n${noteLine}Dải mạng: ${record.subnetPrefix}.X • Số thiết bị: ${record.devices.size}\n$summaryLines"

        val latStr = record.lat?.let { String.format(Locale.US, "%.6f", it) } ?: ""
        val lngStr = record.lng?.let { String.format(Locale.US, "%.6f", it) } ?: ""
        val mapLink = if (latStr.isNotEmpty() && lngStr.isNotEmpty()) {
            "https://www.google.com/maps?q=$latStr,$lngStr"
        } else record.googleMapLink
        val addrValue = record.address.trim().ifBlank {
            "Quét IP LAN (${record.devices.size} cam) - ${record.subnetPrefix}.X"
        }

        BaoHanhApiService.saveOrUpdateInstallation(
            isUpdate = false,
            id = "",
            userRole = "user",
            soSN = snKey,
            tenKhachHang = record.customerName,
            diaChi = addrValue,
            soDienThoai = record.phone.ifBlank { "IPSCAN" },
            congViec = workText,
            ngayLapDat = installDate,
            passwordCam = "",
            thoiHanBaoHanh = 24,
            lat = latStr,
            lng = lngStr,
            googleMapLink = mapLink,
            nguoiNhap = nguoiNhap,
            imagesDataUrls = emptyList()
        )

        record.copy(
            cloudSnKey = snKey,
            googleMapLink = mapLink,
            isSyncedToGoogle = true
        )
    }

    suspend fun fetchFromGoogle(query: String): List<SavedIPScanRecord> {
        val rows = if (query.isBlank()) {
            BaoHanhApiService.getLatestInstallations(100)
        } else {
            BaoHanhApiService.searchInstallations(query)
        }
        return rows.filter {
            it.soSN.uppercase(Locale.US).startsWith("IPSCAN") || it.congViec.contains("[IPSCAN_V1]")
        }.map { r ->
            val devs = parseDevicesFromWorkText(r.congViec)
            val dateMs = runCatching { SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(r.ngayLapDat)?.time }.getOrNull()
                ?: System.currentTimeMillis()
            SavedIPScanRecord(
                id = r.id,
                customerName = r.tenKhachHang,
                phone = if (r.soDienThoai == "IPSCAN") "" else r.soDienThoai,
                note = extractNote(r.congViec),
                subnetPrefix = extractSubnet(r.congViec),
                createdAtMs = dateMs,
                lat = parseDoubleSafe(r.lat),
                lng = parseDoubleSafe(r.lng),
                googleMapLink = r.googleMapLink,
                devices = devs,
                cloudSnKey = r.soSN,
                cloudImageUrl = r.anh1.ifBlank { null },
                isSyncedToGoogle = true
            )
        }.sortedByDescending { it.createdAtMs }
    }

    private fun extractNote(text: String): String {
        return text.lines().firstOrNull { it.startsWith("Ghi chú:") }
            ?.removePrefix("Ghi chú:")?.trim() ?: ""
    }

    private fun extractSubnet(text: String): String {
        val line = text.lines().firstOrNull { it.contains("Dải mạng: ") } ?: return ""
        return line.substringAfter("Dải mạng: ").substringBefore(".X").trim()
    }

    private fun parseDevicesFromWorkText(text: String): List<SavedIPScanDeviceItem> {
        val out = mutableListOf<SavedIPScanDeviceItem>()
        for (line in text.lines()) {
            if (!line.contains("IP:") || !line.contains("|")) continue
            val parts = line.split("|").map { it.trim() }
            var ip = ""
            var sn = ""
            var mac = ""
            var tcp = 37777
            var http = 80
            var brandName = ""
            for (p in parts) {
                when {
                    p.contains("IP:") -> ip = p.substringAfter("IP:").trim()
                    p.startsWith("SN:") -> sn = p.removePrefix("SN:").trim().let { if (it == "-") "" else it }
                    p.startsWith("MAC:") -> mac = p.removePrefix("MAC:").trim().let { if (it == "-") "" else it }
                    p.startsWith("Port:") -> {
                        val nums = Regex("\\d+").findAll(p).mapNotNull { it.value.toIntOrNull() }.toList()
                        if (nums.isNotEmpty()) tcp = nums[0]
                        if (nums.size >= 2) http = nums[1]
                    }
                    else -> brandName = p
                }
            }
            if (ip.isNotEmpty()) {
                val brand = when {
                    brandName.contains("imou", true) -> "Imou"
                    brandName.contains("dahua", true) -> "Dahua"
                    else -> "Thiết bị"
                }
                out.add(SavedIPScanDeviceItem(ip, sn, mac, tcp, http, brand, brandName))
            }
        }
        return out
    }
}

@Composable
fun SaveIPScanDialog(
    vm: MainViewModel,
    prefix: String,
    items: List<SavedIPScanDeviceItem>,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var customerName by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var address by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var syncToGoogle by remember { mutableStateOf(true) }

    var lat by remember { mutableStateOf<Double?>(null) }
    var lng by remember { mutableStateOf<Double?>(null) }
    var gpsStatus by remember { mutableStateOf("Đang tự động định vị GPS...") }

    val selectedKeys = remember { mutableStateListOf<String>().apply { addAll(items.map { it.key }) } }
    var isSaving by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    fun refreshLocation() {
        val loc = IPScanArchiveHelper.getBestLastLocation(context)
        if (loc != null) {
            lat = loc.first
            lng = loc.second
            gpsStatus = "Đã định vị tự động thành công"
        } else {
            gpsStatus = "Chưa lấy được GPS (vui lòng cấp quyền hoặc bật Vị trí)"
        }
    }

    val permLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        refreshLocation()
    }

    LaunchedEffect(Unit) {
        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (fine) refreshLocation()
        else permLauncher.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
    }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Card(
            modifier = Modifier.fillMaxWidth(0.94f).fillMaxHeight(0.88f),
            colors = CardDefaults.cardColors(containerColor = AppColors.Background),
            shape = RoundedCornerShape(14.dp)
        ) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("Lưu danh sách IP", fontSize = 18.sp, fontWeight = FontWeight.Bold)

                Column(
                    modifier = Modifier.weight(1f).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OutlinedTextField(
                        value = customerName,
                        onValueChange = { customerName = it },
                        label = { Text("Tên khách hàng (bắt buộc)") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = phone,
                        onValueChange = { phone = it },
                        label = { Text("Số điện thoại (tuỳ chọn)") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = address,
                        onValueChange = { address = it },
                        label = { Text("Địa chỉ (tuỳ chọn)") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = note,
                        onValueChange = { note = it },
                        label = { Text("Ghi chú (tuỳ chọn)") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )

                    Card(colors = CardDefaults.cardColors(containerColor = Color.White)) {
                        Row(modifier = Modifier.fillMaxWidth().padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Định vị GPS tự động", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                Text(
                                    if (lat != null && lng != null) String.format(Locale.US, "%.6f, %.6f", lat, lng) else gpsStatus,
                                    fontSize = 12.sp,
                                    fontFamily = FontFamily.Monospace,
                                    color = if (lat != null) AppColors.SuccessGreen else AppColors.TextSecondary
                                )
                            }
                            OutlinedButton(onClick = { refreshLocation() }) {
                                Icon(Icons.Default.MyLocation, null, modifier = Modifier.size(16.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Lấy lại", fontSize = 12.sp)
                            }
                        }
                    }

                    Card(colors = CardDefaults.cardColors(containerColor = Color.White)) {
                        Row(modifier = Modifier.fillMaxWidth().padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Lưu lên Google Sheet", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                Text("Lưu camera có SN (Imou/Dahua) & GPS (không lưu ảnh để tiết kiệm Google)", fontSize = 11.sp, color = AppColors.TextSecondary)
                            }
                            Switch(
                                checked = syncToGoogle,
                                onCheckedChange = { syncToGoogle = it },
                                colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = AppColors.ImouOrange)
                            )
                        }
                    }

                    Text("Camera có số SN (${selectedKeys.size}/${items.size})", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                    if (items.isEmpty()) {
                        Text("Không có IP nào có số SN (Imou / Dahua) trong lần quét này.", fontSize = 12.5.sp, color = AppColors.TextSecondary)
                    }
                    items.forEach { dev ->
                        val checked = selectedKeys.contains(dev.key)
                        Card(
                            colors = CardDefaults.cardColors(containerColor = Color.White),
                            modifier = Modifier.fillMaxWidth().clickable {
                                if (checked) selectedKeys.remove(dev.key) else selectedKeys.add(dev.key)
                            }
                        ) {
                            Row(modifier = Modifier.padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                Checkbox(checked = checked, onCheckedChange = {
                                    if (checked) selectedKeys.remove(dev.key) else selectedKeys.add(dev.key)
                                })
                                Column(modifier = Modifier.weight(1f)) {
                                    Text("${dev.ip} (${dev.brand})", fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, fontSize = 13.sp)
                                    Text("SN: ${dev.serialNo.ifBlank { "Chưa có" }} • MAC: ${dev.mac.ifBlank { "Chưa có" }}", fontSize = 11.5.sp, color = AppColors.TextSecondary)
                                    Text("Port: ${dev.portSummary}", fontSize = 11.5.sp, color = AppColors.PrimaryBlue)
                                }
                            }
                        }
                    }

                    errorMsg?.let { Text(it, color = AppColors.DangerRed, fontSize = 12.sp) }
                }

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(onClick = onDismiss) { Text("Đóng") }
                    Spacer(Modifier.width(8.dp))
                    Button(
                        enabled = !isSaving && customerName.isNotBlank() && selectedKeys.isNotEmpty(),
                        onClick = {
                            focusManager.clearFocus()
                            val chosen = items.filter { selectedKeys.contains(it.key) }
                            val mapLink = if (lat != null && lng != null) {
                                String.format(Locale.US, "https://www.google.com/maps?q=%.6f,%.6f", lat, lng)
                            } else ""
                            var rec = SavedIPScanRecord(
                                customerName = customerName.trim(),
                                phone = phone.trim(),
                                address = address.trim(),
                                note = note.trim(),
                                subnetPrefix = prefix,
                                createdAtMs = System.currentTimeMillis(),
                                lat = lat,
                                lng = lng,
                                googleMapLink = mapLink,
                                devices = chosen
                            )
                            IPScanArchiveHelper.upsertLocal(vm.store, rec)

                            if (!syncToGoogle) {
                                onDismiss()
                                return@Button
                            }
                            isSaving = true
                            errorMsg = null
                            scope.launch {
                                try {
                                    val user = vm.baoHanhUser?.tenNhanVien ?: "App Android"
                                    rec = IPScanArchiveHelper.saveToGoogle(rec, user)
                                    IPScanArchiveHelper.upsertLocal(vm.store, rec)
                                    isSaving = false
                                    onDismiss()
                                } catch (e: Exception) {
                                    isSaving = false
                                    errorMsg = "Đã lưu ở máy, lỗi đồng bộ Google: ${e.message}"
                                }
                            }
                        }
                    ) {
                        if (isSaving) CircularProgressIndicator(modifier = Modifier.size(16.dp), color = Color.White, strokeWidth = 2.dp)
                        else Text("Lưu thông tin")
                    }
                }
            }
        }
    }
}

private enum class AndroidIPGeoFilter(val label: String) {
    ALL("Tất cả"),
    NEAREST("Gần nhất"),
    M200("< 200m"),
    KM1("< 1km"),
    KM5("< 5km")
}

@Composable
fun SearchIPScanDialog(vm: MainViewModel, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var query by remember { mutableStateOf("") }
    var geoFilter by remember { mutableStateOf(AndroidIPGeoFilter.ALL) }
    var myLat by remember { mutableStateOf<Double?>(null) }
    var myLng by remember { mutableStateOf<Double?>(null) }

    val localRecords = remember { mutableStateListOf<SavedIPScanRecord>() }
    val cloudRecords = remember { mutableStateListOf<SavedIPScanRecord>() }
    var isLoadingCloud by remember { mutableStateOf(false) }
    var cloudError by remember { mutableStateOf<String?>(null) }
    var selectedDetail by remember { mutableStateOf<SavedIPScanRecord?>(null) }

    fun loadAll() {
        localRecords.clear()
        localRecords.addAll(IPScanArchiveHelper.loadLocal(vm.store))
        IPScanArchiveHelper.getBestLastLocation(context)?.let {
            myLat = it.first
            myLng = it.second
        }
        isLoadingCloud = true
        cloudError = null
        scope.launch {
            try {
                val res = IPScanArchiveHelper.fetchFromGoogle(query)
                cloudRecords.clear()
                cloudRecords.addAll(res)
                isLoadingCloud = false
            } catch (e: Exception) {
                isLoadingCloud = false
                cloudError = "Không tải được từ Google: ${e.message}"
            }
        }
    }

    LaunchedEffect(Unit) { loadAll() }

    fun distTo(r: SavedIPScanRecord): Double? {
        val la1 = myLat ?: return null
        val ln1 = myLng ?: return null
        val la2 = r.lat ?: return null
        val ln2 = r.lng ?: return null
        return IPScanArchiveHelper.distanceMeters(la1, ln1, la2, ln2)
    }

    val combined = remember(localRecords.size, cloudRecords.size, query, geoFilter, myLat, myLng) {
        val map = LinkedHashMap<String, SavedIPScanRecord>()
        cloudRecords.forEach { map[it.cloudSnKey ?: it.id] = it }
        localRecords.forEach { item ->
            val key = item.cloudSnKey ?: item.id
            val ex = map[key]
            map[key] = if (ex != null) {
                item.copy(
                    cloudImageUrl = item.cloudImageUrl ?: ex.cloudImageUrl,
                    devices = if (item.devices.isNotEmpty()) item.devices else ex.devices
                )
            } else item
        }
        val q = query.trim().lowercase()
        val filtered = map.values.filter { r ->
            val matchQ = if (q.isEmpty()) true else {
                r.customerName.lowercase().contains(q) ||
                    r.phone.lowercase().contains(q) ||
                    r.note.lowercase().contains(q) ||
                    r.devices.any {
                        it.ip.lowercase().contains(q) || it.serialNo.lowercase().contains(q) || it.mac.lowercase().contains(q)
                    }
            }
            if (!matchQ) return@filter false
            when (geoFilter) {
                AndroidIPGeoFilter.ALL, AndroidIPGeoFilter.NEAREST -> true
                AndroidIPGeoFilter.M200 -> (distTo(r) ?: Double.MAX_VALUE) <= 200.0
                AndroidIPGeoFilter.KM1 -> (distTo(r) ?: Double.MAX_VALUE) <= 1000.0
                AndroidIPGeoFilter.KM5 -> (distTo(r) ?: Double.MAX_VALUE) <= 5000.0
            }
        }
        if (geoFilter != AndroidIPGeoFilter.ALL && myLat != null && myLng != null) {
            filtered.sortedBy { distTo(it) ?: Double.MAX_VALUE }
        } else {
            filtered.sortedByDescending { it.createdAtMs }
        }
    }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Card(
            modifier = Modifier.fillMaxWidth(0.95f).fillMaxHeight(0.90f),
            colors = CardDefaults.cardColors(containerColor = AppColors.Background),
            shape = RoundedCornerShape(14.dp)
        ) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Tìm kiếm danh sách IP", fontSize = 18.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    TextButton(onClick = onDismiss) { Text("Đóng") }
                }

                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = query,
                        onValueChange = { query = it },
                        placeholder = { Text("Tìm tên khách, SN, IP, MAC...") },
                        leadingIcon = { Icon(Icons.Default.Search, null) },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    Button(onClick = { loadAll() }) {
                        if (isLoadingCloud) CircularProgressIndicator(modifier = Modifier.size(16.dp), color = Color.White, strokeWidth = 2.dp)
                        else Icon(Icons.Default.CloudDownload, null)
                    }
                }

                Row(
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    AndroidIPGeoFilter.entries.forEach { mode ->
                        FilterChip(
                            selected = geoFilter == mode,
                            onClick = { geoFilter = mode },
                            label = { Text(mode.label, fontSize = 11.5.sp) }
                        )
                    }
                }

                cloudError?.let { Text(it, color = AppColors.DangerRed, fontSize = 12.sp) }

                LazyColumn(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    if (combined.isEmpty()) {
                        item {
                            Text("Không tìm thấy danh sách nào phù hợp.", color = AppColors.TextSecondary, modifier = Modifier.padding(16.dp))
                        }
                    } else {
                        items(combined, key = { it.id }) { rec ->
                            val dist = distTo(rec)
                            Card(
                                colors = CardDefaults.cardColors(containerColor = Color.White),
                                modifier = Modifier.fillMaxWidth().clickable { selectedDetail = rec }
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(rec.customerName, fontWeight = FontWeight.Bold, fontSize = 15.sp, modifier = Modifier.weight(1f))
                                        if (dist != null) {
                                            Text(
                                                "~${IPScanArchiveHelper.formatDistance(dist)}",
                                                fontSize = 11.5.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = Color.White,
                                                modifier = Modifier
                                                    .background(if (dist <= 300) AppColors.SuccessGreen else AppColors.PrimaryBlue, RoundedCornerShape(12.dp))
                                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                                            )
                                        }
                                    }
                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                        Text("${rec.devices.size} thiết bị", fontSize = 12.sp, color = AppColors.ImouOrange, fontWeight = FontWeight.SemiBold)
                                        Text("• ${rec.formattedDate}", fontSize = 12.sp, color = AppColors.TextSecondary)
                                        Spacer(Modifier.weight(1f))
                                        Icon(
                                            if (rec.isSyncedToGoogle) Icons.Default.CloudDone else Icons.Default.CloudUpload,
                                            null,
                                            tint = if (rec.isSyncedToGoogle) AppColors.PrimaryBlue else Color.Gray,
                                            modifier = Modifier.size(16.dp)
                                        )
                                    }
                                    rec.devices.firstOrNull()?.let { f ->
                                        Text("IP: ${f.ip} • SN: ${f.serialNo.ifBlank { "-" }}", fontSize = 11.5.sp, fontFamily = FontFamily.Monospace, color = AppColors.TextSecondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    selectedDetail?.let { rec ->
        SavedIPScanDetailDialog(
            record = rec,
            distance = distTo(rec),
            onDismiss = { selectedDetail = null }
        )
    }
}

@Composable
private fun SavedIPScanDetailDialog(
    record: SavedIPScanRecord,
    distance: Double?,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    var copiedMsg by remember { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(record.customerName, fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (record.phone.isNotBlank()) Text("SĐT: ${record.phone}", fontSize = 13.sp)
                if (record.note.isNotBlank()) Text("Ghi chú: ${record.note}", fontSize = 13.sp)
                Text("Thời gian lưu: ${record.formattedDate}", fontSize = 12.sp, color = AppColors.TextSecondary)
                if (record.lat != null && record.lng != null) {
                    Text(String.format(Locale.US, "GPS: %.6f, %.6f", record.lat, record.lng), fontSize = 12.sp, fontFamily = FontFamily.Monospace)
                }
                if (distance != null) {
                    Text("Khoảng cách hiện tại: ~${IPScanArchiveHelper.formatDistance(distance)}", fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = AppColors.SuccessGreen)
                }

                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    if (record.googleMapLink.isNotBlank()) {
                        OutlinedButton(onClick = {
                            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(record.googleMapLink))) }
                        }) {
                            Icon(Icons.Default.Map, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(4.dp))
                            Text("Google Maps", fontSize = 11.5.sp)
                        }
                    }
                    record.cloudImageUrl?.let { imgUrl ->
                        OutlinedButton(onClick = {
                            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(imgUrl))) }
                        }) {
                            Icon(Icons.Default.Photo, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(4.dp))
                            Text("Ảnh Drive", fontSize = 11.5.sp)
                        }
                    }
                }

                Spacer(Modifier.height(4.dp))
                Text("Danh sách IP (${record.devices.size}):", fontWeight = FontWeight.Bold, fontSize = 13.sp)
                record.devices.forEach { d ->
                    Card(colors = CardDefaults.cardColors(containerColor = AppColors.Background)) {
                        Column(modifier = Modifier.fillMaxWidth().padding(8.dp)) {
                            Text("${d.ip} (${d.brand})", fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, fontSize = 13.sp)
                            Text("SN: ${d.serialNo.ifBlank { "Chưa có" }}", fontSize = 12.sp)
                            Text("MAC: ${d.mac.ifBlank { "Chưa có" }}", fontSize = 12.sp)
                            Text("Port: TCP ${d.tcpPort} • HTTP ${d.httpPort}", fontSize = 12.sp, color = AppColors.PrimaryBlue)
                        }
                    }
                }
                copiedMsg?.let { Text(it, color = AppColors.SuccessGreen, fontSize = 12.sp, fontWeight = FontWeight.Bold) }
            }
        },
        confirmButton = {
            Button(onClick = {
                val txt = record.devices.joinToString("\n") {
                    "${it.ip} | SN: ${it.serialNo} | MAC: ${it.mac} | TCP:${it.tcpPort}/HTTP:${it.httpPort}"
                }
                clipboard.setText(AnnotatedString("${record.customerName}\n$txt"))
                copiedMsg = "Đã copy toàn bộ danh sách IP!"
            }) {
                Icon(Icons.Default.ContentCopy, null, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(4.dp))
                Text("Copy tất cả")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Đóng") }
        }
    )
}
