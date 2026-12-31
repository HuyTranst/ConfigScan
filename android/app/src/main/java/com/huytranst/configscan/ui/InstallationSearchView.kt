package com.huytranst.configscan.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.Photo
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Search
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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

    var subMode by remember { mutableStateOf(0) } // 0: Tìm kiếm, 1: Lưu lắp đặt
    var searchQuery by remember { mutableStateOf("") }
    var warrantyFilter by remember { mutableStateOf(0) } // 0: Tất cả, 1: Còn BH, 2: Hết BH
    val records = remember { mutableStateListOf<InstallationRecord>() }
    var isLoading by remember { mutableStateOf(false) }
    var listError by remember { mutableStateOf<String?>(null) }

    // Form Tạo / Sửa
    var editingId by remember { mutableStateOf("") }
    var soSN by remember { mutableStateOf("") }
    var tenKhach by remember { mutableStateOf("") }
    var diaChi by remember { mutableStateOf("") }
    var soDienThoai by remember { mutableStateOf("") }
    var congViec by remember { mutableStateOf("") }
    var ngayLapDat by remember { mutableStateOf(SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())) }
    var passwordCam by remember { mutableStateOf(vm.defaultPassword) }
    var warrantyMonths by remember { mutableStateOf(24) }
    var mapLink by remember { mutableStateOf("") }
    var isSaving by remember { mutableStateOf(false) }
    var formBanner by remember { mutableStateOf<String?>(null) }
    var formError by remember { mutableStateOf<String?>(null) }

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
            listOf("Tìm kiếm", "Lưu lắp đặt").forEachIndexed { idx, label ->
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
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("Tất cả", "Còn BH", "Hết BH").forEachIndexed { idx, label ->
                        FilterChip(selected = warrantyFilter == idx, onClick = { warrantyFilter = idx }, label = { Text(label, fontSize = 12.sp) })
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
                        val (valid, bhLabel) = rec.warrantyInfo()
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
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
                                Text("Lắp: ${rec.ngayLapDat} • NV: ${rec.nguoiNhap.ifBlank { "—" }}", fontSize = 11.sp, color = AppColors.TextSecondary)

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
                                        OutlinedButton(onClick = {
                                            editingId = rec.id
                                            soSN = rec.soSN
                                            tenKhach = rec.tenKhachHang
                                            diaChi = rec.diaChi
                                            soDienThoai = rec.soDienThoai
                                            congViec = rec.congViec
                                            ngayLapDat = rec.ngayLapDat
                                            passwordCam = rec.passwordCam
                                            warrantyMonths = rec.thoiHanBaoHanh
                                            mapLink = rec.googleMapLink
                                            subMode = 1
                                        }) { Text("Sửa", fontSize = 11.sp) }
                                    }
                                    rec.imageLinks.forEachIndexed { idx, link ->
                                        OutlinedButton(onClick = {
                                            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link))) }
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
        } else {
            Column(
                modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            if (editingId.isEmpty()) "Thêm khách hàng lắp đặt mới" else "Đang sửa bản ghi (Admin)",
                            fontWeight = FontWeight.Bold
                        )
                        OutlinedTextField(value = soSN, onValueChange = { soSN = it }, label = { Text("Số SN thiết bị *") }, singleLine = true, modifier = Modifier.fillMaxWidth())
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
                        OutlinedTextField(value = mapLink, onValueChange = { mapLink = it }, label = { Text("Link Google Maps (tùy chọn)") }, singleLine = true, modifier = Modifier.fillMaxWidth())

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
                                            googleMapLink = mapLink,
                                            nguoiNhap = vm.baoHanhUser?.tenNhanVien ?: vm.baoHanhUser?.username ?: "Nhân viên"
                                        )
                                        formBanner = msg
                                        editingId = ""
                                        soSN = ""; tenKhach = ""; diaChi = ""; soDienThoai = ""; congViec = ""; mapLink = ""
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
                            Text(if (isSaving) "Đang lưu..." else (if (editingId.isEmpty()) "Lưu thông tin lắp đặt" else "Cập nhật thông tin"))
                        }

                        if (editingId.isNotEmpty()) {
                            TextButton(onClick = { editingId = "" }) {
                                Text("Hủy sửa (Tạo mới)", color = AppColors.DangerRed)
                            }
                        }
                    }
                }
            }
        }
    }
}
