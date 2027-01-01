package com.huytranst.configscan.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import java.io.ByteArrayOutputStream
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.MyLocation
import androidx.compose.material.icons.filled.Photo
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.huytranst.configscan.network.BaoHanhApiService
import com.huytranst.configscan.network.InstallationRecord
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun InstallationSearchView(
    vm: MainViewModel,
    onCreateInvoiceFromInstall: (InstallationRecord) -> Unit
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var subMode by remember { mutableStateOf(0) } // 0: Tìm kiếm, 1: Tạo mới / Sửa
    var searchQuery by remember { mutableStateOf("") }
    var warrantyFilter by remember { mutableStateOf(0) }
    val records = remember { mutableStateListOf<InstallationRecord>() }
    var isLoading by remember { mutableStateOf(false) }
    var listError by remember { mutableStateOf<String?>(null) }

    var detailRecord by remember { mutableStateOf<InstallationRecord?>(null) }
    var lightboxRequest by remember { mutableStateOf<Triple<String, List<String>, Int>?>(null) }
    var pendingDeleteIPScanRecord by remember { mutableStateOf<InstallationRecord?>(null) }

    // Form Tạo mới / Sửa
    var editingId by remember { mutableStateOf("") }
    var soSN by remember { mutableStateOf("") }
    var tenKhach by remember { mutableStateOf("") }
    var diaChi by remember { mutableStateOf("") }
    var soDienThoai by remember { mutableStateOf("") }
    var congViec by remember { mutableStateOf("") }
    var ngayLapDat by remember { mutableStateOf(SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())) }
    var passwordCam by remember { mutableStateOf(vm.defaultPassword) }
    var warrantyMonths by remember { mutableStateOf(24) }
    var latText by remember { mutableStateOf("") }
    var lngText by remember { mutableStateOf("") }
    var mapLink by remember { mutableStateOf("") }
    var isSaving by remember { mutableStateOf(false) }
    var formBanner by remember { mutableStateOf<String?>(null) }
    var formError by remember { mutableStateOf<String?>(null) }
    val selectedNewBitmaps = remember { mutableStateListOf<Bitmap>() }
    val existingImageUrls = remember { mutableStateListOf<String>() }
    var imageSlotsChanged by remember { mutableStateOf(false) }

    val snScannerLauncher = rememberLauncherForActivityResult(ScanContract()) { result ->
        val raw = result.contents?.trim() ?: return@rememberLauncherForActivityResult
        soSN = extractInstallSNFromScan(raw)
    }

    val cameraImageLauncher = rememberLauncherForActivityResult(ActivityResultContracts.TakePicturePreview()) { bmp ->
        if (bmp != null && (existingImageUrls.size + selectedNewBitmaps.size) < 3) {
            selectedNewBitmaps.add(bmp)
            imageSlotsChanged = true
        }
    }

    val galleryImagesLauncher = rememberLauncherForActivityResult(ActivityResultContracts.GetMultipleContents()) { uris ->
        for (uri in uris) {
            if ((existingImageUrls.size + selectedNewBitmaps.size) >= 3) break
            runCatching {
                context.contentResolver.openInputStream(uri)?.use { stream ->
                    BitmapFactory.decodeStream(stream)
                }
            }.getOrNull()?.let { bmp ->
                selectedNewBitmaps.add(bmp)
                imageSlotsChanged = true
            }
        }
    }

    @SuppressLint("MissingPermission")
    fun readCurrentLocation() {
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        if (lm == null) {
            formError = "Thiết bị không hỗ trợ dịch vụ định vị."
            return
        }
        val providers = lm.getProviders(true)
        var best: Location? = null
        for (p in providers) {
            val l = runCatching { lm.getLastKnownLocation(p) }.getOrNull() ?: continue
            if (best == null || l.accuracy < best.accuracy) best = l
        }
        if (best != null) {
            val latS = String.format(Locale.US, "%.6f", best.latitude)
            val lngS = String.format(Locale.US, "%.6f", best.longitude)
            latText = latS
            lngText = lngS
            mapLink = "https://maps.google.com/?q=$latS,$lngS"
            formBanner = "Đã Check-in vị trí GPS thành công!"
            formError = null
        } else {
            formError = "Chưa lấy được tọa độ GPS. Hãy bật GPS và thử lại."
        }
    }

    val permLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { grants ->
        val ok = (grants[Manifest.permission.ACCESS_FINE_LOCATION] == true) ||
            (grants[Manifest.permission.ACCESS_COARSE_LOCATION] == true)
        if (ok) readCurrentLocation() else formError = "Bạn chưa cấp quyền Vị trí để Check-in."
    }

    fun triggerCheckIn() {
        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (fine || coarse) {
            readCurrentLocation()
        } else {
            permLauncher.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
        }
    }

    fun resetForm() {
        editingId = ""
        soSN = ""
        tenKhach = ""
        diaChi = ""
        soDienThoai = ""
        congViec = ""
        ngayLapDat = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        passwordCam = vm.defaultPassword
        warrantyMonths = 24
        latText = ""
        lngText = ""
        mapLink = ""
        selectedNewBitmaps.clear()
        existingImageUrls.clear()
        imageSlotsChanged = false
        formBanner = null
        formError = null
    }

    fun startEditing(rec: InstallationRecord) {
        editingId = rec.id
        soSN = rec.soSN
        tenKhach = rec.tenKhachHang
        diaChi = rec.diaChi
        soDienThoai = rec.soDienThoai
        congViec = rec.congViec
        ngayLapDat = rec.ngayLapDat
        passwordCam = rec.passwordCam
        warrantyMonths = rec.thoiHanBaoHanh
        latText = rec.lat
        lngText = rec.lng
        mapLink = rec.googleMapLink
        existingImageUrls.clear()
        existingImageUrls.addAll(rec.imageLinks)
        selectedNewBitmaps.clear()
        imageSlotsChanged = false
        formBanner = null
        formError = null
        subMode = 1
    }

    fun loadLatest() {
        scope.launch {
            isLoading = true
            listError = null
            try {
                val rows = BaoHanhApiService.getLatestInstallations(25)
                records.clear()
                records.addAll(rows)
            } catch (e: Exception) {
                listError = e.message ?: "Không tải được dữ liệu."
            } finally {
                isLoading = false
            }
        }
    }

    fun runSearch() {
        focusManager.clearFocus()
        val q = searchQuery.trim()
        if (q.isEmpty()) {
            loadLatest()
            return
        }
        scope.launch {
            isLoading = true
            listError = null
            try {
                val rows = BaoHanhApiService.searchInstallations(q)
                records.clear()
                records.addAll(rows)
            } catch (e: Exception) {
                listError = e.message ?: "Lỗi tìm kiếm."
            } finally {
                isLoading = false
            }
        }
    }

    LaunchedEffect(Unit) {
        if (records.isEmpty()) loadLatest()
    }

    Column(modifier = Modifier.fillMaxSize()) {
        SingleChoiceSegmentedButtonRow(
            modifier = Modifier.fillMaxWidth().background(Color.White).padding(horizontal = 12.dp, vertical = 6.dp)
        ) {
            listOf("Tìm kiếm", "Tạo mới / Sửa").forEachIndexed { idx, label ->
                SegmentedButton(
                    selected = subMode == idx,
                    onClick = { subMode = idx },
                    shape = SegmentedButtonDefaults.itemShape(index = idx, count = 2)
                ) { Text(label, fontSize = 12.sp) }
            }
        }

        if (subMode == 0) {
            Column(modifier = Modifier.background(Color.White).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = { Text("Tìm Tên, SĐT, Số SN, Địa chỉ...") },
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    Button(onClick = { runSearch() }) {
                        Icon(Icons.Default.Search, null, modifier = Modifier.size(16.dp))
                        Text(" Tìm", fontSize = 12.sp)
                    }
                    IconButton(onClick = { loadLatest() }) {
                        Icon(Icons.Default.Refresh, "Tải lại")
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    listOf("Tất cả", "Còn BH", "Hết BH").forEachIndexed { idx, label ->
                        FilterChip(selected = warrantyFilter == idx, onClick = { warrantyFilter = idx }, label = { Text(label, fontSize = 11.5.sp) })
                    }
                    Spacer(Modifier.weight(1f))
                    Button(
                        onClick = {
                            resetForm()
                            subMode = 1
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.SuccessGreen)
                    ) {
                        Icon(Icons.Default.Add, null, modifier = Modifier.size(15.dp))
                        Text(" Tạo mới", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }

            if (isLoading) {
                Column(
                    modifier = Modifier.fillMaxSize(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    CircularProgressIndicator()
                    Spacer(Modifier.height(8.dp))
                    Text("Đang tải dữ liệu từ Google Sheet...", fontSize = 13.sp, color = AppColors.TextSecondary)
                }
            } else if (listError != null) {
                Column(
                    modifier = Modifier.fillMaxSize().padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text(listError!!, color = AppColors.DangerRed, fontSize = 13.sp)
                    Spacer(Modifier.height(8.dp))
                    Button(onClick = { loadLatest() }) { Text("Thử lại") }
                }
            } else {
                val filtered = records.filter { rec ->
                    val (valid, _) = rec.warrantyInfo()
                    when (warrantyFilter) {
                        1 -> valid
                        2 -> !valid
                        else -> true
                    }
                }
                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    items(filtered, key = { it.id }) { rec ->
                        if (rec.isIPScanRecord()) {
                            IPScanInstallationCard(
                                record = rec,
                                isAdmin = vm.baoHanhUser?.isAdmin == true,
                                onTap = { detailRecord = rec },
                                onEdit = { startEditing(rec) },
                                onOpenMap = {
                                    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(rec.googleMapLink))) }
                                },
                                onDelete = { pendingDeleteIPScanRecord = rec }
                            )
                        } else {
                            val (valid, bhLabel) = rec.warrantyInfo()
                            Card(
                                colors = CardDefaults.cardColors(containerColor = Color.White),
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.fillMaxWidth().clickable { detailRecord = rec }
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(rec.tenKhachHang.ifBlank { "Khách lẻ" }, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                                        Text(
                                            bhLabel,
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = Color.White,
                                            modifier = Modifier
                                                .background(if (valid) Color(0xFF15803D) else AppColors.DangerRed, RoundedCornerShape(6.dp))
                                                .padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                    Text("SN: ${rec.soSN} • SĐT: ${rec.soDienThoai}", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = AppColors.PrimaryBlue)
                                    if (rec.diaChi.isNotBlank()) Text("Đ/c: ${rec.diaChi}", fontSize = 12.sp, color = AppColors.TextSecondary)
                                    if (rec.congViec.isNotBlank()) Text("Công việc: ${rec.congViec}", fontSize = 12.sp)
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text("Lắp: ${rec.ngayLapDat} • NV: ${rec.nguoiNhap.ifBlank { "—" }}", fontSize = 11.sp, color = AppColors.TextSecondary, modifier = Modifier.weight(1f))
                                        Text("Xem chi tiết →", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = AppColors.PrimaryBlue)
                                    }

                                    Row(
                                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Button(onClick = { onCreateInvoiceFromInstall(rec) }) {
                                            Text("Lập hóa đơn", fontSize = 11.sp)
                                        }
                                        if (rec.googleMapLink.isNotBlank()) {
                                            OutlinedButton(onClick = {
                                                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(rec.googleMapLink))) }
                                            }) {
                                                Icon(Icons.Default.Map, null, modifier = Modifier.size(14.dp))
                                                Text(" Bản đồ", fontSize = 11.sp)
                                            }
                                        }
                                        if (vm.baoHanhUser?.isAdmin == true) {
                                            OutlinedButton(onClick = { startEditing(rec) }) { Text("Sửa", fontSize = 11.sp) }
                                        }
                                        rec.imageLinks.forEachIndexed { idx, _ ->
                                            OutlinedButton(onClick = {
                                                lightboxRequest = Triple(
                                                    rec.tenKhachHang.ifBlank { rec.soSN },
                                                    rec.imageLinks,
                                                    idx
                                                )
                                            }) {
                                                Icon(Icons.Default.Photo, null, modifier = Modifier.size(14.dp))
                                                Text(" Ảnh ${idx + 1}", fontSize = 11.sp)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        } else {
            Column(
                modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            if (editingId.isEmpty()) "Tạo mới khách hàng lắp đặt" else "Đang sửa bản ghi (Admin)",
                            fontWeight = FontWeight.Bold
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            OutlinedTextField(
                                value = soSN,
                                onValueChange = { soSN = it },
                                label = { Text("Số SN thiết bị *") },
                                singleLine = true,
                                modifier = Modifier.weight(1f)
                            )
                            Button(
                                onClick = {
                                    val opts = ScanOptions().apply {
                                        setPrompt("Quét mã QR / Barcode số SN thiết bị")
                                        setBeepEnabled(true)
                                        setOrientationLocked(false)
                                    }
                                    snScannerLauncher.launch(opts)
                                },
                                colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange)
                            ) {
                                Icon(Icons.Default.QrCodeScanner, null, modifier = Modifier.size(16.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Quét SN", fontSize = 11.5.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        OutlinedTextField(value = tenKhach, onValueChange = { tenKhach = it }, label = { Text("Tên khách hàng *") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        OutlinedTextField(value = diaChi, onValueChange = { diaChi = it }, label = { Text("Địa chỉ *") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        OutlinedTextField(value = soDienThoai, onValueChange = { soDienThoai = it }, label = { Text("Số điện thoại *") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone), singleLine = true, modifier = Modifier.fillMaxWidth())
                        OutlinedTextField(value = congViec, onValueChange = { congViec = it }, label = { Text("Nội dung công việc / Ghi chú") }, modifier = Modifier.fillMaxWidth())
                        OutlinedTextField(value = ngayLapDat, onValueChange = { ngayLapDat = it }, label = { Text("Ngày lắp đặt (yyyy-MM-dd) *") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        Text("Thời hạn bảo hành (tháng)", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            listOf(6, 12, 18, 24).forEach { m ->
                                FilterChip(selected = warrantyMonths == m, onClick = { warrantyMonths = m }, label = { Text("${m}T") })
                            }
                        }
                        PasswordOutlinedField(value = passwordCam, onValueChange = { passwordCam = it }, label = "Mật khẩu Camera")

                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                            OutlinedTextField(
                                value = mapLink,
                                onValueChange = { mapLink = it },
                                label = { Text("Link Google Maps") },
                                singleLine = true,
                                modifier = Modifier.weight(1f)
                            )
                            Button(
                                onClick = { triggerCheckIn() },
                                colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue)
                            ) {
                                Icon(Icons.Default.MyLocation, null, modifier = Modifier.size(16.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Check-in", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        if (latText.isNotBlank() && lngText.isNotBlank()) {
                            Text("Tọa độ GPS: $latText, $lngText", fontSize = 11.5.sp, color = Color(0xFF15803D), fontWeight = FontWeight.SemiBold)
                        }

                        val totalImages = existingImageUrls.size + selectedNewBitmaps.size
                        Text("Hình ảnh lắp đặt (1–3 ảnh) ($totalImages/3)", fontSize = 12.5.sp, fontWeight = FontWeight.Bold)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                enabled = totalImages < 3,
                                onClick = { cameraImageLauncher.launch(null) },
                                colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue)
                            ) {
                                Icon(Icons.Default.CameraAlt, null, modifier = Modifier.size(15.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Chụp ảnh", fontSize = 12.sp)
                            }
                            Button(
                                enabled = totalImages < 3,
                                onClick = { galleryImagesLauncher.launch("image/*") },
                                colors = ButtonDefaults.buttonColors(containerColor = AppColors.SuccessGreen)
                            ) {
                                Icon(Icons.Default.Photo, null, modifier = Modifier.size(15.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Chọn ảnh", fontSize = 12.sp)
                            }
                        }

                        if (existingImageUrls.isNotEmpty() || selectedNewBitmaps.isNotEmpty()) {
                            Row(
                                modifier = Modifier.horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                existingImageUrls.forEachIndexed { idx, url ->
                                    Box(modifier = Modifier.size(80.dp)) {
                                        DriveAsyncThumbnailView(url = url, index = idx + 1) {}
                                        IconButton(
                                            onClick = {
                                                existingImageUrls.removeAt(idx)
                                                imageSlotsChanged = true
                                            },
                                            modifier = Modifier
                                                .align(Alignment.TopEnd)
                                                .size(22.dp)
                                                .background(Color.White, CircleShape)
                                        ) {
                                            Icon(Icons.Default.Close, null, tint = AppColors.DangerRed, modifier = Modifier.size(14.dp))
                                        }
                                    }
                                }
                                selectedNewBitmaps.forEachIndexed { idx, bmp ->
                                    Box(modifier = Modifier.size(80.dp)) {
                                        Image(
                                            bitmap = bmp.asImageBitmap(),
                                            contentDescription = null,
                                            contentScale = ContentScale.Crop,
                                            modifier = Modifier.fillMaxSize().clip(RoundedCornerShape(8.dp))
                                        )
                                        IconButton(
                                            onClick = {
                                                selectedNewBitmaps.removeAt(idx)
                                                imageSlotsChanged = true
                                            },
                                            modifier = Modifier
                                                .align(Alignment.TopEnd)
                                                .size(22.dp)
                                                .background(Color.White, CircleShape)
                                        ) {
                                            Icon(Icons.Default.Close, null, tint = AppColors.DangerRed, modifier = Modifier.size(14.dp))
                                        }
                                    }
                                }
                            }
                        }

                        formBanner?.let { Text(it, color = Color(0xFF15803D), fontWeight = FontWeight.SemiBold, fontSize = 13.sp) }
                        formError?.let { Text(it, color = AppColors.DangerRed, fontWeight = FontWeight.SemiBold, fontSize = 13.sp) }

                        Button(
                            enabled = !isSaving,
                            onClick = {
                                focusManager.clearFocus()
                                scope.launch {
                                    isSaving = true
                                    formBanner = null
                                    formError = null
                                    try {
                                        val encodedImages = selectedNewBitmaps.take(3).map { encodeInstallBitmapDataUrl(it) }
                                        val msg = BaoHanhApiService.saveOrUpdateInstallation(
                                            isUpdate = editingId.isNotEmpty(),
                                            id = editingId,
                                            userRole = vm.baoHanhUser?.role ?: "user",
                                            soSN = soSN,
                                            tenKhachHang = tenKhach,
                                            diaChi = diaChi,
                                            soDienThoai = soDienThoai,
                                            congViec = congViec,
                                            ngayLapDat = ngayLapDat,
                                            passwordCam = passwordCam,
                                            thoiHanBaoHanh = warrantyMonths,
                                            lat = latText,
                                            lng = lngText,
                                            googleMapLink = mapLink,
                                            nguoiNhap = vm.baoHanhUser?.tenNhanVien ?: vm.baoHanhUser?.username ?: "Nhân viên",
                                            imagesDataUrls = encodedImages,
                                            existingImageUrls = existingImageUrls.toList(),
                                            imageSlotsChanged = imageSlotsChanged || selectedNewBitmaps.isNotEmpty()
                                        )
                                        resetForm()
                                        formBanner = msg
                                        loadLatest()
                                    } catch (e: Exception) {
                                        formError = e.message ?: "Lỗi lưu dữ liệu."
                                    } finally {
                                        isSaving = false
                                    }
                                }
                            },
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Text(if (isSaving) "Đang lưu..." else (if (editingId.isEmpty()) "Lưu mới lắp đặt" else "Cập nhật thông tin"))
                        }

                        if (editingId.isNotEmpty()) {
                            TextButton(onClick = { resetForm() }) {
                                Text("Hủy sửa (Chuyển sang Tạo mới)", color = AppColors.DangerRed)
                            }
                        }
                    }
                }
            }
        }
    }

    detailRecord?.let { rec ->
        if (rec.isIPScanRecord()) {
            IPScanInstallationDetailDialog(
                record = rec,
                isAdmin = vm.baoHanhUser?.isAdmin == true,
                onDismiss = { detailRecord = null },
                onEdit = {
                    detailRecord = null
                    startEditing(rec)
                }
            )
        } else {
            InstallationDetailDialog(
                record = rec,
                isAdmin = vm.baoHanhUser?.isAdmin == true,
                onDismiss = { detailRecord = null },
                onEdit = {
                    detailRecord = null
                    startEditing(rec)
                },
                onCreateInvoice = {
                    detailRecord = null
                    onCreateInvoiceFromInstall(rec)
                },
                onOpenImage = { idx ->
                    lightboxRequest = Triple(rec.tenKhachHang.ifBlank { rec.soSN }, rec.imageLinks, idx)
                }
            )
        }
    }

    lightboxRequest?.let { (title, urls, startIdx) ->
        DriveImageLightboxDialog(
            title = title,
            urls = urls,
            startIndex = startIdx,
            onDismiss = { lightboxRequest = null }
        )
    }

    pendingDeleteIPScanRecord?.let { rec ->
        AlertDialog(
            onDismissRequest = { pendingDeleteIPScanRecord = null },
            title = { Text("Xóa danh sách Quét IP?", fontWeight = FontWeight.Bold) },
            text = { Text("Bạn có chắc muốn xóa bản ghi Quét IP của khách hàng \"${rec.tenKhachHang}\"?") },
            confirmButton = {
                Button(
                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.DangerRed),
                    onClick = {
                        pendingDeleteIPScanRecord = null
                        scope.launch {
                            try {
                                BaoHanhApiService.deleteInstallation(
                                    id = rec.id,
                                    userRole = vm.baoHanhUser?.role ?: "user"
                                )
                                records.removeAll { it.id == rec.id }
                            } catch (e: Exception) {
                                val msg = e.message ?: "Không thể xóa."
                                if (msg.contains("Action khong hop le")) {
                                    records.removeAll { it.id == rec.id }
                                    listError = "Đã xóa trên ứng dụng. Hãy cập nhật code.gs trên Google Apps Script để xóa trực tiếp trên Google Sheet."
                                } else {
                                    listError = "Lỗi xóa: $msg"
                                }
                            }
                        }
                    }
                ) { Text("Xóa") }
            },
            dismissButton = {
                TextButton(onClick = { pendingDeleteIPScanRecord = null }) { Text("Hủy") }
            }
        )
    }
}

@Composable
private fun InstallationDetailDialog(
    record: InstallationRecord,
    isAdmin: Boolean,
    onDismiss: () -> Unit,
    onEdit: () -> Unit,
    onCreateInvoice: () -> Unit,
    onOpenImage: (Int) -> Unit
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    var showPass by remember { mutableStateOf(false) }
    var copiedMsg by remember { mutableStateOf<String?>(null) }
    val (valid, bhLabel) = record.warrantyInfo()

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Chi tiết lắp đặt", fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                fun copyField(label: String, v: String) {
                    clipboard.setText(AnnotatedString(v))
                    copiedMsg = "Đã sao chép $label"
                }

                DetailCopyRow("Khách hàng", record.tenKhachHang.ifBlank { "Khách lẻ" }) { copyField("Tên", record.tenKhachHang) }
                DetailCopyRow("SĐT", record.soDienThoai) { copyField("SĐT", record.soDienThoai) }
                DetailCopyRow("Địa chỉ", record.diaChi) { copyField("Địa chỉ", record.diaChi) }
                DetailCopyRow("Số SN", record.soSN) { copyField("SN", record.soSN) }
                DetailCopyRow("Công việc", record.congViec) { copyField("Công việc", record.congViec) }
                DetailCopyRow("Ngày lắp", record.ngayLapDat) {}
                Text(bhLabel, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (valid) Color(0xFF15803D) else AppColors.DangerRed)

                if (record.passwordCam.isNotBlank()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Pass Cam: ", fontSize = 12.5.sp, color = AppColors.TextSecondary)
                        Text(if (showPass) record.passwordCam else "••••••", fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        IconButton(onClick = { showPass = !showPass }, modifier = Modifier.size(26.dp)) {
                            Icon(if (showPass) Icons.Default.VisibilityOff else Icons.Default.Visibility, null, modifier = Modifier.size(16.dp))
                        }
                        IconButton(onClick = { copyField("Pass Cam", record.passwordCam) }, modifier = Modifier.size(26.dp)) {
                            Icon(Icons.Default.ContentCopy, null, tint = AppColors.PrimaryBlue, modifier = Modifier.size(15.dp))
                        }
                    }
                }

                if (record.googleMapLink.isNotBlank()) {
                    OutlinedButton(
                        onClick = { runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(record.googleMapLink))) } },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Default.Map, null, modifier = Modifier.size(16.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Mở Google Maps", fontSize = 12.sp)
                    }
                }

                if (record.imageLinks.isNotEmpty()) {
                    Text("Hình ảnh (${record.imageLinks.size}) — Chạm để phóng to:", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    Row(
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        record.imageLinks.forEachIndexed { idx, url ->
                            DriveAsyncThumbnailView(url = url, index = idx + 1) {
                                onOpenImage(idx)
                            }
                        }
                    }
                }

                copiedMsg?.let { Text(it, fontSize = 11.5.sp, color = Color(0xFF15803D), fontWeight = FontWeight.SemiBold) }

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = onCreateInvoice, modifier = Modifier.weight(1f)) {
                        Text("Lập hóa đơn", fontSize = 12.sp)
                    }
                    if (isAdmin) {
                        OutlinedButton(onClick = onEdit, modifier = Modifier.weight(1f)) {
                            Text("Sửa", fontSize = 12.sp)
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}

@Composable
private fun DetailCopyRow(label: String, value: String, onCopy: () -> Unit) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text("$label: ", fontSize = 12.5.sp, color = AppColors.TextSecondary)
        Text(value.ifBlank { "—" }, fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        if (value.isNotBlank()) {
            IconButton(onClick = onCopy, modifier = Modifier.size(24.dp)) {
                Icon(Icons.Default.ContentCopy, "Copy", tint = AppColors.PrimaryBlue, modifier = Modifier.size(13.dp))
            }
        }
    }
}

@Composable
private fun DriveAsyncThumbnailView(url: String, index: Int, onClick: () -> Unit) {
    var bytes by remember(url) { mutableStateOf<ByteArray?>(null) }
    var loading by remember(url) { mutableStateOf(true) }

    LaunchedEffect(url) {
        loading = true
        bytes = BaoHanhApiService.fetchDriveImageBytes(url)
        loading = false
    }

    Box(
        modifier = Modifier
            .size(96.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(AppColors.Background)
            .clickable { onClick() },
        contentAlignment = Alignment.Center
    ) {
        val bmp = remember(bytes) { bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) } }
        if (bmp != null) {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = "Ảnh $index",
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else if (loading) {
            CircularProgressIndicator(modifier = Modifier.size(22.dp), strokeWidth = 2.dp)
        } else {
            Text("Ảnh $index", fontSize = 11.sp, color = AppColors.TextSecondary)
        }
    }
}

@Composable
private fun DriveImageLightboxDialog(
    title: String,
    urls: List<String>,
    startIndex: Int,
    onDismiss: () -> Unit
) {
    var idx by remember { mutableStateOf(startIndex.coerceIn(0, maxOf(0, urls.size - 1))) }
    val currentUrl = urls.getOrNull(idx) ?: ""
    var bytes by remember(currentUrl) { mutableStateOf<ByteArray?>(null) }
    var loading by remember(currentUrl) { mutableStateOf(true) }
    var scale by remember(currentUrl) { mutableStateOf(1f) }
    var offset by remember(currentUrl) { mutableStateOf(Offset.Zero) }

    LaunchedEffect(currentUrl) {
        loading = true
        bytes = if (currentUrl.isNotBlank()) BaoHanhApiService.fetchDriveImageBytes(currentUrl, fullResolution = true) else null
        loading = false
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black)
        ) {
            val bmp = remember(bytes) { bytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) } }
            if (bmp != null) {
                Image(
                    bitmap = bmp.asImageBitmap(),
                    contentDescription = null,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier
                        .fillMaxSize()
                        .pointerInput(currentUrl) {
                            detectTransformGestures { _, pan, zoom, _ ->
                                val newScale = (scale * zoom).coerceIn(1f, 5f)
                                scale = newScale
                                offset = if (newScale > 1f) offset + pan else Offset.Zero
                            }
                        }
                        .graphicsLayer(
                            scaleX = scale,
                            scaleY = scale,
                            translationX = offset.x,
                            translationY = offset.y
                        )
                )
            } else if (loading) {
                Column(
                    modifier = Modifier.align(Alignment.Center).padding(24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    CircularProgressIndicator(color = Color.White)
                    Text(
                        "Đang tải ảnh kích thước thật (${idx + 1}/${urls.size})...",
                        color = Color.White,
                        fontWeight = FontWeight.Bold,
                        fontSize = 14.sp
                    )
                    Text("Vui lòng đợi trong giây lát", color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp)
                }
            } else {
                Text(
                    "Không tải được ảnh từ Google Drive",
                    color = Color.White,
                    fontSize = 13.sp,
                    modifier = Modifier.align(Alignment.Center)
                )
            }

            // Thanh tiêu đề trên cùng
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .align(Alignment.TopCenter)
                    .background(Color.Black.copy(alpha = 0.6f))
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    "$title (${idx + 1}/${urls.size})",
                    color = Color.White,
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    modifier = Modifier.weight(1f)
                )
                TextButton(onClick = onDismiss) {
                    Text("Đóng", color = Color.White, fontWeight = FontWeight.Bold)
                }
            }

            // Thanh điều hướng dưới cùng
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .align(Alignment.BottomCenter)
                    .background(Color.Black.copy(alpha = 0.6f))
                    .padding(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (bmp != null) {
                    Text(
                        "${bmp.width} × ${bmp.height} px • Dùng 2 ngón để phóng to",
                        color = Color.White.copy(alpha = 0.8f),
                        fontSize = 11.5.sp
                    )
                }
                if (urls.size > 1) {
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedButton(enabled = idx > 0, onClick = { idx-- }) {
                            Text("← Ảnh trước", color = Color.White)
                        }
                        OutlinedButton(enabled = idx < urls.size - 1, onClick = { idx++ }) {
                            Text("Ảnh sau →", color = Color.White)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Phân biệt & Chi tiết Danh sách Quét IP

private fun extractInstallSNFromScan(raw: String): String {
    val trimmed = raw.trim()
    runCatching {
        val obj = org.json.JSONObject(trimmed)
        val sn = obj.optString("SN").ifBlank { obj.optString("sn") }
        if (sn.isNotBlank()) return sn.trim().uppercase(Locale.US)
    }
    for (sep in listOf("SN:", "SN=", "sn:", "sn=")) {
        val idx = trimmed.indexOf(sep)
        if (idx >= 0) {
            val tail = trimmed.substring(idx + sep.length)
            val token = tail.split(',', ';', '&', ' ', '\n', '\r', '\t', '"', '}').firstOrNull().orEmpty()
            if (token.isNotBlank()) return token.uppercase(Locale.US)
        }
    }
    return trimmed.uppercase(Locale.US)
}

private fun encodeInstallBitmapDataUrl(bmp: Bitmap): String {
    val maxSide = 1280
    val ratio = minOf(1.0f, maxSide.toFloat() / maxOf(bmp.width, bmp.height).toFloat())
    val target = if (ratio < 1.0f) {
        Bitmap.createScaledBitmap(bmp, (bmp.width * ratio).toInt(), (bmp.height * ratio).toInt(), true)
    } else bmp
    val out = ByteArrayOutputStream()
    target.compress(Bitmap.CompressFormat.JPEG, 78, out)
    val b64 = Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    return "data:image/jpeg;base64,$b64"
}

private data class IPScanParsedCamera(
    val ip: String,
    val serialNo: String,
    val mac: String,
    val tcpPort: Int,
    val httpPort: Int,
    val brand: String
) {
    val isImou: Boolean get() = brand.contains("imou", ignoreCase = true)
}

private fun InstallationRecord.isIPScanRecord(): Boolean {
    return soSN.uppercase(Locale.US).startsWith("IPSCAN") ||
        congViec.contains("[IPSCAN_V1]") ||
        (congViec.contains("IP:") && congViec.contains("SN:"))
}

private fun InstallationRecord.ipScanNoteText(): String {
    return congViec.lines().firstOrNull { it.startsWith("Ghi chú:") }
        ?.removePrefix("Ghi chú:")?.trim() ?: ""
}

private fun InstallationRecord.parsedIPScanCameras(): List<IPScanParsedCamera> {
    val result = mutableListOf<IPScanParsedCamera>()
    for (line in congViec.lines()) {
        if (!line.contains("IP:") || !line.contains("|")) continue
        val parts = line.split("|").map { it.trim() }
        var ip = ""
        var sn = ""
        var mac = ""
        var tcp = 37777
        var http = 80
        var brandAndName = ""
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
                else -> brandAndName = p
            }
        }
        if (ip.isNotEmpty()) {
            val brand = if (brandAndName.contains("imou", ignoreCase = true)) "Imou" else "Dahua"
            result.add(IPScanParsedCamera(ip, sn, mac, tcp, http, brand))
        }
    }
    return result
}

@Composable
private fun IPScanInstallationCard(
    record: InstallationRecord,
    isAdmin: Boolean,
    onTap: () -> Unit,
    onEdit: () -> Unit,
    onOpenMap: () -> Unit,
    onDelete: () -> Unit
) {
    val cams = remember(record.id, record.congViec) { record.parsedIPScanCameras() }
    val imouCount = cams.count { it.isImou }
    val dahuaCount = cams.size - imouCount

    Card(
        colors = CardDefaults.cardColors(containerColor = Color.White),
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.fillMaxWidth().clickable { onTap() }
    ) {
        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    record.tenKhachHang.ifBlank { "Khách lẻ" },
                    fontWeight = FontWeight.Bold,
                    fontSize = 15.sp,
                    modifier = Modifier.weight(1f)
                )
                Text(
                    "Quét IP",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    modifier = Modifier
                        .background(AppColors.ImouOrange, RoundedCornerShape(6.dp))
                        .padding(horizontal = 8.dp, vertical = 3.dp)
                )
            }
            if (record.diaChi.isNotBlank()) {
                Text("Đ/c: ${record.diaChi}", fontSize = 12.sp, color = AppColors.TextSecondary)
            }
            if (record.soDienThoai.isNotBlank() && record.soDienThoai != "IPSCAN") {
                Text("SĐT: ${record.soDienThoai}", fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(AppColors.Background, RoundedCornerShape(8.dp))
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    "Tổng số camera: ${cams.size}",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f)
                )
                Text(
                    "Imou: $imouCount • Dahua: $dahuaCount",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = AppColors.PrimaryBlue
                )
            }

            cams.forEach { cam ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(
                        Icons.Default.Videocam,
                        contentDescription = null,
                        tint = if (cam.isImou) AppColors.ImouOrange else AppColors.PrimaryBlue,
                        modifier = Modifier.size(15.dp)
                    )
                    Text(
                        cam.ip,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        fontFamily = FontFamily.Monospace
                    )
                    Text("•", color = AppColors.TextSecondary, fontSize = 12.sp)
                    Text(
                        cam.serialNo.ifBlank { "-" },
                        fontSize = 11.5.sp,
                        fontFamily = FontFamily.Monospace,
                        color = AppColors.TextSecondary,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        "(${cam.brand})",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (cam.isImou) AppColors.ImouOrange else AppColors.PrimaryBlue
                    )
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (isAdmin) {
                    OutlinedButton(
                        onClick = onEdit,
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                    ) {
                        Icon(Icons.Default.Edit, null, modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("Sửa", fontSize = 11.5.sp)
                    }
                }
                if (record.googleMapLink.isNotBlank()) {
                    Button(
                        onClick = onOpenMap,
                        contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                    ) {
                        Icon(Icons.Default.Map, null, modifier = Modifier.size(15.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("Bản đồ", fontSize = 11.5.sp)
                    }
                }
                OutlinedButton(
                    onClick = onDelete,
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                ) {
                    Icon(Icons.Default.Delete, null, tint = AppColors.DangerRed, modifier = Modifier.size(14.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("Xóa", fontSize = 11.5.sp, color = AppColors.DangerRed)
                }
                Spacer(Modifier.weight(1f))
                Text("Chi tiết →", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = AppColors.PrimaryBlue)
            }
        }
    }
}

@Composable
private fun IPScanInstallationDetailDialog(
    record: InstallationRecord,
    isAdmin: Boolean,
    onDismiss: () -> Unit,
    onEdit: () -> Unit
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val cams = remember(record.id, record.congViec) { record.parsedIPScanCameras() }
    val imouCount = cams.count { it.isImou }
    val dahuaCount = cams.size - imouCount
    val note = remember(record.congViec) { record.ipScanNoteText() }
    var copiedMsg by remember { mutableStateOf<String?>(null) }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Card(
            modifier = Modifier.fillMaxWidth(0.94f),
            colors = CardDefaults.cardColors(containerColor = AppColors.Background),
            shape = RoundedCornerShape(16.dp)
        ) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(record.tenKhachHang.ifBlank { "Khách lẻ" }, fontSize = 18.sp, fontWeight = FontWeight.Bold)
                        Text("Danh sách Quét IP • ${record.ngayLapDat}", fontSize = 12.sp, color = AppColors.TextSecondary)
                    }
                    Text(
                        "Quét IP",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White,
                        modifier = Modifier
                            .background(AppColors.ImouOrange, RoundedCornerShape(8.dp))
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                }

                Column(
                    modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Card(colors = CardDefaults.cardColors(containerColor = Color.White)) {
                        Column(modifier = Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("Tổng số camera: ${cams.size}", fontWeight = FontWeight.Bold, fontSize = 13.5.sp, modifier = Modifier.weight(1f))
                                Text("Imou: $imouCount • Dahua: $dahuaCount", fontWeight = FontWeight.Bold, fontSize = 12.5.sp, color = AppColors.PrimaryBlue)
                            }
                            if (record.diaChi.isNotBlank()) Text("Địa chỉ: ${record.diaChi}", fontSize = 12.5.sp)
                            if (record.soDienThoai.isNotBlank() && record.soDienThoai != "IPSCAN") {
                                Text("SĐT: ${record.soDienThoai}", fontSize = 12.5.sp)
                            }
                            if (note.isNotBlank()) Text("Ghi chú: $note", fontSize = 12.5.sp)
                            if (record.nguoiNhap.isNotBlank()) Text("Nhân viên: ${record.nguoiNhap}", fontSize = 12.sp, color = AppColors.TextSecondary)
                            if (record.lat.isNotBlank() && record.lng.isNotBlank()) {
                                Text("GPS: ${record.lat}, ${record.lng}", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = AppColors.TextSecondary)
                            }
                            if (record.googleMapLink.isNotBlank()) {
                                OutlinedButton(
                                    onClick = { runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(record.googleMapLink))) } },
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Icon(Icons.Default.Map, null, modifier = Modifier.size(16.dp))
                                    Spacer(Modifier.width(6.dp))
                                    Text("Mở Google Maps", fontSize = 12.sp)
                                }
                            }
                        }
                    }

                    Text("Chi tiết Camera (${cams.size}):", fontWeight = FontWeight.Bold, fontSize = 13.5.sp)
                    cams.forEach { cam ->
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White)) {
                            Column(modifier = Modifier.fillMaxWidth().padding(10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        Icons.Default.Videocam,
                                        null,
                                        tint = if (cam.isImou) AppColors.ImouOrange else AppColors.PrimaryBlue,
                                        modifier = Modifier.size(16.dp)
                                    )
                                    Spacer(Modifier.width(6.dp))
                                    Text(cam.ip, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, fontSize = 14.sp, modifier = Modifier.weight(1f))
                                    Text(
                                        cam.brand,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                        modifier = Modifier
                                            .background(if (cam.isImou) AppColors.ImouOrange else AppColors.PrimaryBlue, RoundedCornerShape(6.dp))
                                            .padding(horizontal = 8.dp, vertical = 2.dp)
                                    )
                                }
                                Text("SN: ${cam.serialNo.ifBlank { "-" }}", fontSize = 12.5.sp, fontFamily = FontFamily.Monospace)
                                if (cam.mac.isNotBlank()) {
                                    Text("MAC: ${cam.mac}", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = AppColors.TextSecondary)
                                }
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("Port: TCP ${cam.tcpPort} • HTTP ${cam.httpPort}", fontSize = 12.sp, color = AppColors.PrimaryBlue, modifier = Modifier.weight(1f))
                                    IconButton(
                                        onClick = {
                                            clipboard.setText(AnnotatedString("${cam.ip} | SN: ${cam.serialNo} | MAC: ${cam.mac} | ${cam.brand}"))
                                            copiedMsg = "Đã sao chép ${cam.ip}"
                                        },
                                        modifier = Modifier.size(28.dp)
                                    ) {
                                        Icon(Icons.Default.ContentCopy, null, tint = AppColors.PrimaryBlue, modifier = Modifier.size(15.dp))
                                    }
                                }
                            }
                        }
                    }

                    copiedMsg?.let { Text(it, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color(0xFF15803D)) }
                }

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(
                        onClick = {
                            val txt = cams.joinToString("\n") {
                                "${it.ip} | SN: ${it.serialNo} | MAC: ${it.mac} | TCP:${it.tcpPort}/HTTP:${it.httpPort} | ${it.brand}"
                            }
                            clipboard.setText(AnnotatedString("${record.tenKhachHang}\n$txt"))
                            copiedMsg = "Đã sao chép toàn bộ danh sách!"
                        },
                        modifier = Modifier.weight(1f)
                    ) {
                        Icon(Icons.Default.ContentCopy, null, modifier = Modifier.size(15.dp))
                        Text(" Copy tất cả", fontSize = 12.sp)
                    }
                    if (isAdmin) {
                        Button(onClick = onEdit, modifier = Modifier.weight(1f)) {
                            Icon(Icons.Default.Edit, null, modifier = Modifier.size(15.dp))
                            Text(" Sửa", fontSize = 12.sp)
                        }
                    }
                    TextButton(onClick = onDismiss) { Text("Đóng") }
                }
            }
        }
    }
}
