package com.huytranst.configscan.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CheckBox
import androidx.compose.material.icons.filled.CheckBoxOutlineBlank
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.QrCode
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.EncodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.UUID
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream

data class KBViewSavedDevice(
    val id: String = UUID.randomUUID().toString(),
    val deviceName: String,
    val sn: String,
    val username: String = "admin",
    val password: String = "",
    val port: Int = 37777,
    val channelCount: Int = 1,
    val cloudStatus: String = "local"
)

private object KBViewQRPrefs {
    fun load(context: Context): List<KBViewSavedDevice> {
        val prefs = context.getSharedPreferences("ConfigScanPrefs", Context.MODE_PRIVATE)
        val raw = prefs.getString("kbview_devices_v1", null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                KBViewSavedDevice(
                    id = o.optString("id"),
                    deviceName = o.optString("deviceName"),
                    sn = o.optString("sn"),
                    username = o.optString("username", "admin"),
                    password = o.optString("password", ""),
                    port = o.optInt("port", 37777),
                    channelCount = o.optInt("channelCount", 1),
                    cloudStatus = o.optString("cloudStatus", "local")
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun save(context: Context, list: List<KBViewSavedDevice>) {
        val arr = JSONArray()
        list.forEach { d ->
            arr.put(JSONObject().apply {
                put("id", d.id)
                put("deviceName", d.deviceName)
                put("sn", d.sn)
                put("username", d.username)
                put("password", d.password)
                put("port", d.port)
                put("channelCount", d.channelCount)
                put("cloudStatus", d.cloudStatus)
            })
        }
        context.getSharedPreferences("ConfigScanPrefs", Context.MODE_PRIVATE)
            .edit().putString("kbview_devices_v1", arr.toString()).apply()
    }
}

private object KBViewQRCodecAndroid {
    fun md5Upper(text: String): String =
        MessageDigest.getInstance("MD5").digest(text.toByteArray()).joinToString("") { "%02X".format(it) }

    fun encodePayload(devices: List<KBViewSavedDevice>, qrPassword: String): String {
        val arr = JSONArray()
        devices.forEach { d ->
            arr.put(JSONObject().apply {
                put("moduleType", 0)
                put("deviceType", 0)
                put("ip", d.sn)
                put("port", if (d.port > 0) d.port else 37777)
                put("deviceName", d.deviceName)
                put("userName", d.username.ifBlank { "admin" })
                put("passWord", d.password)
                put("previewType", 1)
                put("playbackType", 1)
                put("channelCount", maxOf(1, d.channelCount))
                put("isSupportZero", false)
            })
        }
        val baos = ByteArrayOutputStream()
        GZIPOutputStream(baos).use { it.write(arr.toString().toByteArray(Charsets.UTF_8)) }
        val b64 = Base64.encodeToString(baos.toByteArray(), Base64.NO_WRAP)
        val pwd = qrPassword.trim()
        return if (pwd.isEmpty()) b64 else "DMSS:${md5Upper(pwd)}:$b64"
    }

    fun decodePayload(qrText: String, qrPassword: String = ""): JSONArray {
        var payload = qrText.trim()
        if (payload.contains("DMSS:")) {
            val parts = payload.split(":")
            require(parts.size >= 3 && parts[0] == "DMSS") { "Định dạng DMSS không hợp lệ." }
            val pwd = qrPassword.trim()
            if (pwd.isNotEmpty() && md5Upper(pwd) != parts[1]) {
                throw IllegalArgumentException("Sai mật khẩu giải mã QR (-66).")
            }
            payload = parts[2]
        }
        val raw = Base64.decode(payload, Base64.DEFAULT)
        val text = GZIPInputStream(ByteArrayInputStream(raw)).bufferedReader().readText()
        return JSONArray(text)
    }

    data class ParsedLabel(val sn: String, val password: String, val deviceName: String)

    fun parseDeviceLabelQR(qrText: String): ParsedLabel? {
        val text = qrText.trim()
        if (text.isEmpty()) return null

        if (!text.startsWith("{") && !text.contains("DMSS:") && text.length > 40) {
            runCatching {
                val arr = decodePayload(text)
                if (arr.length() > 0) {
                    val o = arr.getJSONObject(0)
                    val sn = o.optString("ip", "").trim().uppercase()
                    if (sn.isNotEmpty()) {
                        return ParsedLabel(sn, o.optString("passWord", ""), o.optString("deviceName", ""))
                    }
                }
            }
        }

        val inner = if (text.startsWith("{") && text.endsWith("}") && text.length >= 2) {
            text.substring(1, text.length - 1)
        } else text

        var sn = ""
        var password = ""
        var deviceName = ""

        if (inner.contains(",") || inner.contains(";")) {
            val sep = if (inner.contains(",")) "," else ";"
            val parts = inner.split(sep).map { it.trim() }.filter { it.isNotEmpty() }
            val kv = mutableMapOf<String, String>()
            parts.forEach { part ->
                val idx = part.indexOf(':')
                if (idx > 0) {
                    kv[part.substring(0, idx).trim().uppercase()] = part.substring(idx + 1).trim()
                }
            }
            sn = kv["SN"] ?: kv["S"] ?: ""
            password = kv["SC"] ?: kv["PWD"] ?: kv["PASSWORD"] ?: kv["RC"] ?: ""
            deviceName = kv["DT"] ?: kv["MODEL"] ?: ""
            if (sn.isEmpty() && parts.size == 4 && !parts[0].contains(":")) {
                sn = parts[0]
                deviceName = parts[1]
            }
        } else if (inner.contains(":")) {
            val idx = inner.indexOf(':')
            val k = inner.substring(0, idx).trim().uppercase()
            val v = inner.substring(idx + 1).trim()
            sn = if (k == "SN") v else k
        } else {
            sn = inner
        }

        val cleanSn = sn.replace(Regex("\\s+"), "").uppercase()
        return if (cleanSn.isNotEmpty()) ParsedLabel(cleanSn, password, deviceName) else null
    }

    fun generateQrBitmap(text: String, size: Int = 720): Bitmap {
        val hints = mapOf(
            EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.L,
            EncodeHintType.CHARACTER_SET to "UTF-8"
        )
        val matrix = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, size, size, hints)
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        for (x in 0 until size) {
            for (y in 0 until size) {
                bmp.setPixel(x, y, if (matrix[x, y]) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
            }
        }
        return bmp
    }

    fun decodeQrFromBitmap(bmp: Bitmap): String? {
        val w = bmp.width
        val h = bmp.height
        val pixels = IntArray(w * h)
        bmp.getPixels(pixels, 0, w, 0, 0, w, h)
        val source = RGBLuminanceSource(w, h, pixels)
        val bitmap = BinaryBitmap(HybridBinarizer(source))
        return runCatching { MultiFormatReader().decode(bitmap).text }.getOrNull()
    }

    suspend fun verifyCloudStatus(sn: String): String = withContext(Dispatchers.IO) {
        try {
            val host = "https://openapi.easy4ip.com:443"
            val appId = "lc25abd8154e3242de"
            val secret = "28da51443e2b4e979715eecdf8e0a1"
            fun md5Lower(s: String) = MessageDigest.getInstance("MD5").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

            val ts = (System.currentTimeMillis() / 1000).toString()
            val nonce = UUID.randomUUID().toString().replace("-", "")
            val req1 = JSONObject().apply {
                put("id", "1001")
                put("system", JSONObject().apply {
                    put("ver", "1.0")
                    put("sign", md5Lower("time:$ts,nonce:$nonce,appSecret:$secret"))
                    put("appId", appId)
                    put("time", ts)
                    put("nonce", nonce)
                })
                put("params", JSONObject())
            }
            val conn1 = (URL("$host/openapi/accessToken").openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"; connectTimeout = 7000; readTimeout = 7000; doOutput = true
                setRequestProperty("Content-Type", "application/json")
            }
            conn1.outputStream.use { it.write(req1.toString().toByteArray()) }
            val j1 = JSONObject(conn1.inputStream.bufferedReader().readText())
            val d1 = j1.getJSONObject("result").getJSONObject("data")
            val token = d1.getString("accessToken")
            val domain = d1.optString("currentDomain", host)

            val ts2 = (System.currentTimeMillis() / 1000).toString()
            val nonce2 = UUID.randomUUID().toString().replace("-", "")
            val req2 = JSONObject().apply {
                put("id", "1002")
                put("system", JSONObject().apply {
                    put("ver", "1.0")
                    put("sign", md5Lower("time:$ts2,nonce:$nonce2,appSecret:$secret"))
                    put("appId", appId)
                    put("time", ts2)
                    put("nonce", nonce2)
                })
                put("params", JSONObject().put("token", token).put("deviceId", sn))
            }
            val conn2 = (URL("$domain/openapi/deviceOnline").openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"; connectTimeout = 7000; readTimeout = 7000; doOutput = true
                setRequestProperty("Content-Type", "application/json")
            }
            conn2.outputStream.use { it.write(req2.toString().toByteArray()) }
            val j2 = JSONObject(conn2.inputStream.bufferedReader().readText())
            val onLine = j2.getJSONObject("result").getJSONObject("data").optString("onLine", "0")
            if (onLine == "1") "online" else "offline"
        } catch (_: Exception) {
            "local"
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QRExportScreen(vm: MainViewModel, onBack: () -> Unit) {
    val context = LocalContext.current
    val devices = remember { mutableStateListOf<KBViewSavedDevice>().apply { addAll(KBViewQRPrefs.load(context)) } }
    val selectedIds = remember { mutableStateListOf<String>() }
    var searchQuery by remember { mutableStateOf("") }
    var qrPassword by remember { mutableStateOf("") }
    var showAddDialog by remember { mutableStateOf(false) }
    var editingDevice by remember { mutableStateOf<KBViewSavedDevice?>(null) }
    var exportedBmp by remember { mutableStateOf<Bitmap?>(null) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    val filtered = devices.filter {
        val q = searchQuery.trim().lowercase()
        q.isEmpty() || it.deviceName.lowercase().contains(q) || it.sn.lowercase().contains(q)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Device Manager & QR Export DMSS-KBPlus", fontWeight = FontWeight.Bold, fontSize = 15.sp) },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Quay lại") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            Column(modifier = Modifier.background(Color.White).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text("Tìm tên hoặc SN...") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    Button(
                        onClick = { editingDevice = null; showAddDialog = true },
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange)
                    ) {
                        Icon(Icons.Default.Add, null, modifier = Modifier.size(16.dp))
                        Text(" Thêm", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
                Text(
                    "Xuất mã QR để thêm vào phần mềm DMSS và KBView Plus",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = AppColors.PrimaryBlue
                )
                if (devices.isNotEmpty()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextButton(onClick = {
                            if (selectedIds.size == filtered.size) selectedIds.clear()
                            else {
                                selectedIds.clear()
                                selectedIds.addAll(filtered.map { it.id })
                            }
                        }) {
                            Text(if (selectedIds.size == filtered.size && filtered.isNotEmpty()) "Bỏ chọn tất cả" else "Chọn tất cả (${filtered.size})")
                        }
                        Spacer(Modifier.weight(1f))
                        Text("Đã chọn: ${selectedIds.size}", fontWeight = FontWeight.Bold, color = AppColors.ImouOrange, fontSize = 12.sp)
                    }
                }
            }

            LazyColumn(
                modifier = Modifier.weight(1f).padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(filtered, key = { it.id }) { dev ->
                    val isSel = selectedIds.contains(dev.id)
                    Card(
                        colors = CardDefaults.cardColors(containerColor = Color.White),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth().clickable {
                            if (isSel) selectedIds.remove(dev.id) else selectedIds.add(dev.id)
                        }
                    ) {
                        Row(modifier = Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                if (isSel) Icons.Default.CheckBox else Icons.Default.CheckBoxOutlineBlank,
                                null,
                                tint = if (isSel) AppColors.ImouOrange else AppColors.TextSecondary
                            )
                            Spacer(Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(dev.deviceName, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text("SN: ${dev.sn} • Port: ${dev.port}", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = AppColors.PrimaryBlue)
                                Text("User: ${dev.username} • Kênh: ${dev.channelCount} • ${dev.cloudStatus}", fontSize = 11.sp, color = AppColors.TextSecondary)
                            }
                            IconButton(onClick = {
                                editingDevice = dev
                                showAddDialog = true
                            }) {
                                Icon(Icons.Default.Edit, "Sửa", tint = AppColors.PrimaryBlue)
                            }
                            IconButton(onClick = {
                                selectedIds.remove(dev.id)
                                devices.remove(dev)
                                KBViewQRPrefs.save(context, devices.toList())
                            }) {
                                Icon(Icons.Default.Delete, "Xóa", tint = AppColors.DangerRed)
                            }
                        }
                    }
                }
            }

            Column(modifier = Modifier.background(Color.White).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                PasswordOutlinedField(value = qrPassword, onValueChange = { qrPassword = it }, label = "Mật khẩu bảo vệ QR (tùy chọn)")
                errorMsg?.let { Text(it, color = AppColors.DangerRed, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
                Button(
                    enabled = selectedIds.isNotEmpty(),
                    onClick = {
                        errorMsg = null
                        val picked = devices.filter { selectedIds.contains(it.id) }
                        runCatching {
                            val text = KBViewQRCodecAndroid.encodePayload(picked, qrPassword)
                            exportedBmp = KBViewQRCodecAndroid.generateQrBitmap(text)
                        }.onFailure { errorMsg = it.message }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Default.QrCode, null)
                    Spacer(Modifier.width(6.dp))
                    Text("Xuất QR Code (${selectedIds.size} thiết bị)", fontWeight = FontWeight.Bold)
                }
            }
        }
    }

    if (showAddDialog) {
        AddKBViewDeviceDialog(
            initialDevice = editingDevice,
            defaultPassword = vm.defaultPassword,
            onDismiss = {
                showAddDialog = false
                editingDevice = null
            },
            onSave = { savedDev ->
                val idx = devices.indexOfFirst { it.id == savedDev.id || it.sn.equals(savedDev.sn, true) }
                if (idx >= 0) devices[idx] = savedDev else devices.add(0, savedDev)
                KBViewQRPrefs.save(context, devices.toList())
                selectedIds.add(savedDev.id)
                showAddDialog = false
                editingDevice = null
            }
        )
    }

    exportedBmp?.let { bmp ->
        var savedBanner by remember { mutableStateOf<String?>(null) }
        AlertDialog(
            onDismissRequest = { exportedBmp = null },
            title = { Text("QR Export (KBView Plus)", fontWeight = FontWeight.Bold) },
            text = {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Image(bitmap = bmp.asImageBitmap(), contentDescription = "QR", modifier = Modifier.size(240.dp))
                    savedBanner?.let { Text(it, color = Color(0xFF15803D), fontSize = 12.sp, fontWeight = FontWeight.Bold) }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = { InvoiceBitmapRenderer.shareBitmap(context, bmp, "KBView Plus QR") }, modifier = Modifier.weight(1f)) {
                            Icon(Icons.Default.Share, null, modifier = Modifier.size(16.dp))
                            Text(" Chia sẻ", fontSize = 12.sp)
                        }
                        Button(
                            onClick = {
                                val ok = InvoiceBitmapRenderer.saveToGallery(context, bmp)
                                savedBanner = if (ok) "Đã lưu ảnh QR vào Thư viện!" else "Lỗi lưu ảnh."
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange),
                            modifier = Modifier.weight(1f)
                        ) {
                            Icon(Icons.Default.Download, null, modifier = Modifier.size(16.dp))
                            Text(" Lưu Ảnh", fontSize = 12.sp)
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { exportedBmp = null }) { Text("Đóng") } }
        )
    }
}

@Composable
private fun AddKBViewDeviceDialog(
    initialDevice: KBViewSavedDevice?,
    defaultPassword: String,
    onDismiss: () -> Unit,
    onSave: (KBViewSavedDevice) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var deviceName by remember { mutableStateOf(initialDevice?.deviceName ?: "") }
    var sn by remember { mutableStateOf(initialDevice?.sn ?: "") }
    var username by remember { mutableStateOf(initialDevice?.username ?: "admin") }
    var password by remember { mutableStateOf(initialDevice?.password ?: defaultPassword) }
    var portText by remember { mutableStateOf((initialDevice?.port ?: 37777).toString()) }
    var channelText by remember { mutableStateOf((initialDevice?.channelCount ?: 1).toString()) }
    var isBusy by remember { mutableStateOf(false) }
    var statusBanner by remember { mutableStateOf<String?>(null) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    fun applyQrString(raw: String) {
        errorMsg = null
        val parsed = KBViewQRCodecAndroid.parseDeviceLabelQR(raw)
        if (parsed != null) {
            sn = parsed.sn
            if (parsed.password.isNotBlank()) password = parsed.password
            if (parsed.deviceName.isNotBlank() && deviceName.isBlank()) deviceName = parsed.deviceName
            if (deviceName.isBlank()) deviceName = "Camera ${parsed.sn.takeLast(4)}"
            statusBanner = "Đã đọc QR: SN ${parsed.sn}"
        } else {
            errorMsg = "Không tìm thấy mã SN trong mã QR."
        }
    }

    val cameraLauncher = rememberLauncherForActivityResult(ScanContract()) { result ->
        val contents = result.contents
        if (!contents.isNullOrBlank()) applyQrString(contents)
    }

    val galleryLauncher = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri: Uri? ->
        if (uri != null) {
            runCatching {
                context.contentResolver.openInputStream(uri)?.use { stream ->
                    BitmapFactory.decodeStream(stream)
                }?.let { bmp ->
                    KBViewQRCodecAndroid.decodeQrFromBitmap(bmp)
                }
            }.getOrNull()?.let { qrStr ->
                applyQrString(qrStr)
            } ?: run {
                errorMsg = "Không nhận diện được mã QR trong ảnh đã chọn."
            }
        }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (initialDevice == null) "Thêm thiết bị" else "Sửa thiết bị", fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(
                        onClick = {
                            val opts = ScanOptions().apply {
                                setPrompt("Đưa camera vào mã QR thiết bị")
                                setBeepEnabled(true)
                                setOrientationLocked(false)
                            }
                            cameraLauncher.launch(opts)
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange),
                        modifier = Modifier.weight(1f)
                    ) {
                        Icon(Icons.Default.QrCodeScanner, null, modifier = Modifier.size(16.dp))
                        Text(" Quét QR", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                    }
                    Button(
                        onClick = { galleryLauncher.launch("image/*") },
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                        modifier = Modifier.weight(1f)
                    ) {
                        Icon(Icons.Default.PhotoLibrary, null, modifier = Modifier.size(16.dp))
                        Text(" Chọn ảnh", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                    }
                }

                OutlinedTextField(value = deviceName, onValueChange = { deviceName = it }, label = { Text("Device Name *") }, singleLine = true)
                OutlinedTextField(value = sn, onValueChange = { sn = it }, label = { Text("Serial Number (SN) *") }, singleLine = true)
                OutlinedTextField(value = username, onValueChange = { username = it }, label = { Text("Username") }, singleLine = true)
                PasswordOutlinedField(value = password, onValueChange = { password = it }, label = "Device Password")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = portText, onValueChange = { portText = it }, label = { Text("Port") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.weight(1f))
                    OutlinedTextField(value = channelText, onValueChange = { channelText = it }, label = { Text("Số kênh") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.weight(1f))
                }
                statusBanner?.let { Text(it, color = Color(0xFF15803D), fontSize = 12.sp, fontWeight = FontWeight.Bold) }
                errorMsg?.let { Text(it, color = AppColors.DangerRed, fontSize = 12.sp, fontWeight = FontWeight.Bold) }
            }
        },
        confirmButton = {
            Button(
                enabled = !isBusy,
                onClick = {
                    val cleanName = deviceName.trim()
                    val cleanSn = sn.trim().uppercase()
                    if (cleanName.isEmpty()) { errorMsg = "Vui lòng nhập Device Name."; return@Button }
                    if (cleanSn.isEmpty()) { errorMsg = "Vui lòng nhập Serial Number."; return@Button }
                    scope.launch {
                        isBusy = true
                        val cloudStatus = KBViewQRCodecAndroid.verifyCloudStatus(cleanSn)
                        onSave(
                            KBViewSavedDevice(
                                id = initialDevice?.id ?: UUID.randomUUID().toString(),
                                deviceName = cleanName,
                                sn = cleanSn,
                                username = username.trim().ifBlank { "admin" },
                                password = password,
                                port = portText.toIntOrNull() ?: 37777,
                                channelCount = maxOf(1, channelText.toIntOrNull() ?: 1),
                                cloudStatus = cloudStatus
                            )
                        )
                        isBusy = false
                    }
                }
            ) { Text(if (isBusy) "Đang lưu..." else "Lưu thiết bị") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Hủy") } }
    )
}
