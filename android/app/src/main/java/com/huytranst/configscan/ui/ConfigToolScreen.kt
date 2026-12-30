package com.huytranst.configscan.ui

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.AccessTime
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Key
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.NetworkPing
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Restore
import androidx.compose.material.icons.filled.Router
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SettingsEthernet
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.data.DeviceCategory
import com.huytranst.configscan.data.LANDevice
import com.huytranst.configscan.network.DahuaRpc2Client
import com.huytranst.configscan.network.DhipClient
import kotlinx.coroutines.launch
import java.util.Date

private enum class ConfigToolModal {
    MANUAL_ADD, MODIFY_IP, MODIFY_PASS, TIME_SYNC, PORT_CONFIG, WARRANTY, PING
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConfigToolScreen(vm: MainViewModel) {
    var selectedDevice by remember { mutableStateOf<LANDevice?>(null) }
    var searchText by remember { mutableStateOf("") }
    var selectedCategory by remember { mutableStateOf(DeviceCategory.ALL) }
    var activeModal by remember { mutableStateOf<ConfigToolModal?>(null) }

    LaunchedEffect(Unit) {
        if (vm.devices.isEmpty()) vm.scanLanDevices()
    }

    if (selectedDevice != null) {
        val current = vm.devices.firstOrNull { it.id == selectedDevice!!.id } ?: selectedDevice!!
        ConfigToolDeviceDetailScreen(
            vm = vm,
            device = current,
            onBack = { selectedDevice = null }
        )
        return
    }

    val filtered = vm.devices.filter { dev ->
        val catOk = when (selectedCategory) {
            DeviceCategory.ALL -> true
            DeviceCategory.CAMERA -> !dev.isRecorder
            DeviceCategory.RECORDER -> dev.isRecorder
            DeviceCategory.UNINITIALIZED -> !dev.isInitialized
            DeviceCategory.CONFLICT -> dev.ipConflict
        }
        val q = searchText.trim().lowercase()
        val searchOk = q.isEmpty() || dev.ip.lowercase().contains(q) ||
            dev.serialNo.lowercase().contains(q) || dev.displayName.lowercase().contains(q)
        catOk && searchOk
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("ConfigTool", fontWeight = FontWeight.Bold, fontSize = 18.sp) },
                actions = {
                    IconButton(onClick = { activeModal = ConfigToolModal.MANUAL_ADD }) {
                        Icon(Icons.Default.AddCircle, "Thêm thủ công", tint = AppColors.PrimaryBlue)
                    }
                    IconButton(onClick = { vm.clearAndRescan() }) {
                        Icon(Icons.Default.Refresh, "Quét lại", tint = AppColors.PrimaryBlue)
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            if (vm.isScanning) {
                LinearProgressIndicator(modifier = Modifier.fillMaxWidth(), color = AppColors.PrimaryBlue)
            }

            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(horizontal = 14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                item { Spacer(Modifier.height(4.dp)) }

                item {
                    Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.Router, null, tint = AppColors.PrimaryBlue)
                            Spacer(Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Mạng LAN: ${vm.networkPrefix}.0/24", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text("Đã tìm thấy ${vm.devices.size} thiết bị", fontSize = 12.sp, color = AppColors.TextSecondary)
                            }
                            Button(
                                onClick = { vm.clearAndRescan() },
                                enabled = !vm.isScanning,
                                colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue)
                            ) {
                                Text(if (vm.isScanning) "Đang quét..." else "Quét LAN", fontSize = 12.sp)
                            }
                        }
                    }
                }

                item {
                    OutlinedTextField(
                        value = searchText,
                        onValueChange = { searchText = it },
                        leadingIcon = { Icon(Icons.Default.Search, null) },
                        placeholder = { Text("Tìm IP, Serial, Tên thiết bị...") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                }

                item {
                    Row(
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        DeviceCategory.entries.forEach { cat ->
                            FilterChip(
                                selected = selectedCategory == cat,
                                onClick = { selectedCategory = cat },
                                label = { Text(cat.label, fontSize = 12.sp) }
                            )
                        }
                    }
                }

                item {
                    Row(
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        QuickPill("Ping", Icons.Default.NetworkPing) { activeModal = ConfigToolModal.PING }
                        QuickPill("Check BH", Icons.Default.VerifiedUser) { activeModal = ConfigToolModal.WARRANTY }
                        QuickPill("Set DDNS", Icons.Default.Language) { vm.selectedTab = MainTab.SET_DDNS }
                    }
                }

                if (filtered.isEmpty()) {
                    item {
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                            Column(
                                modifier = Modifier.fillMaxWidth().padding(32.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(Icons.Default.Videocam, null, tint = AppColors.TextSecondary, modifier = Modifier.size(40.dp))
                                Text("Chưa tìm thấy thiết bị nào", fontWeight = FontWeight.Bold)
                                Text("Đảm bảo điện thoại đang kết nối cùng Wi-Fi với camera/đầu ghi.", fontSize = 12.sp, color = AppColors.TextSecondary)
                            }
                        }
                    }
                } else {
                    items(filtered, key = { it.id }) { dev ->
                        Card(
                            colors = CardDefaults.cardColors(containerColor = Color.White),
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth().clickable { selectedDevice = dev }
                        ) {
                            Row(
                                modifier = Modifier.padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(44.dp)
                                        .background(AppColors.PrimaryBlue.copy(alpha = 0.1f), RoundedCornerShape(10.dp)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(Icons.Default.Videocam, null, tint = AppColors.PrimaryBlue)
                                }
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        Text(dev.displayName, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                        Text(
                                            dev.brand.label,
                                            fontSize = 10.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = AppColors.PrimaryBlue,
                                            modifier = Modifier
                                                .background(AppColors.PrimaryBlue.copy(alpha = 0.1f), RoundedCornerShape(6.dp))
                                                .padding(horizontal = 6.dp, vertical = 2.dp)
                                        )
                                    }
                                    Text("IP: ${dev.ip} • SN: ${dev.serialNo}", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = AppColors.TextSecondary)
                                    Text(
                                        if (dev.isInitialized) "Đã kích hoạt • HTTP ${dev.httpPort}" else "Chưa kích hoạt",
                                        fontSize = 11.sp,
                                        color = if (dev.isInitialized) AppColors.SuccessGreen else AppColors.WarningOrange
                                    )
                                }
                            }
                        }
                    }
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }

    if (activeModal == ConfigToolModal.MANUAL_ADD) {
        ManualAddDialog(
            defaultUser = vm.defaultUsername,
            defaultPass = vm.defaultPassword,
            onDismiss = { activeModal = null },
            onAdd = { ip, port, u, p ->
                vm.addManualDevice(ip, port, u, p)
                activeModal = null
            }
        )
    } else if (activeModal == ConfigToolModal.WARRANTY) {
        ModalSheetDialog(title = "Check Bảo Hành (4 nhà phân phối)", onDismiss = { activeModal = null }) {
            WarrantyCheckPanel(initialSn = "")
        }
    } else if (activeModal == ConfigToolModal.PING) {
        PingDialog(initialHost = "${vm.networkPrefix}.1", onDismiss = { activeModal = null })
    }
}

@Composable
private fun QuickPill(title: String, icon: ImageVector, onClick: () -> Unit) {
    OutlinedButton(onClick = onClick, shape = RoundedCornerShape(20.dp)) {
        Icon(icon, null, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(6.dp))
        Text(title, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConfigToolDeviceDetailScreen(
    vm: MainViewModel,
    device: LANDevice,
    onBack: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val clipboard = LocalClipboardManager.current

    var username by remember { mutableStateOf(device.username.ifBlank { vm.defaultUsername }) }
    var password by remember { mutableStateOf(device.password.ifBlank { vm.defaultPassword }) }
    var authMsg by remember { mutableStateOf<String?>(null) }
    var snapshotBytes by remember { mutableStateOf<ByteArray?>(null) }
    var isPreviewLoading by remember { mutableStateOf(false) }

    var activeTool by remember { mutableStateOf<ConfigToolModal?>(null) }
    var showRebootConfirm by remember { mutableStateOf(false) }
    var showResetConfirm by remember { mutableStateOf(false) }
    var toastMsg by remember { mutableStateOf<String?>(null) }

    fun testLoginAndPreview() {
        scope.launch {
            isPreviewLoading = true
            try {
                val sid = DahuaRpc2Client.login(device.ip, device.httpPort, username.ifBlank { "admin" }, password)
                DahuaRpc2Client.logout(device.ip, device.httpPort, sid)
                vm.updateDevice(device.copy(isAuthenticated = true, username = username, password = password))
                authMsg = "Đăng nhập thành công!"
                snapshotBytes = DahuaRpc2Client.fetchSnapshotBytes(device.ip, device.httpPort, username, password)
            } catch (e: Exception) {
                authMsg = "Lỗi đăng nhập: ${e.message}"
            } finally {
                isPreviewLoading = false
            }
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(device.displayName, fontWeight = FontWeight.Bold, fontSize = 17.sp) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.Default.ArrowBack, "Quay lại")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // Live snapshot card
            Card(colors = CardDefaults.cardColors(containerColor = Color.Black), shape = RoundedCornerShape(12.dp)) {
                Box(
                    modifier = Modifier.fillMaxWidth().height(190.dp).clickable { testLoginAndPreview() },
                    contentAlignment = Alignment.Center
                ) {
                    val bmp = remember(snapshotBytes) {
                        snapshotBytes?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
                    }
                    if (bmp != null) {
                        Image(bitmap = bmp.asImageBitmap(), contentDescription = "Live preview", modifier = Modifier.fillMaxSize())
                    } else if (isPreviewLoading) {
                        CircularProgressIndicator(color = Color.White)
                    } else {
                        Text("Chạm để kết nối & xem trước LAN", color = Color.White.copy(alpha = 0.8f), fontSize = 13.sp)
                    }
                }
            }

            // Auth card
            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Kết nối thiết bị", fontWeight = FontWeight.Bold)
                    OutlinedTextField(value = username, onValueChange = { username = it }, label = { Text("Tài khoản") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    PasswordOutlinedField(value = password, onValueChange = { password = it }, label = "Mật khẩu")
                    Button(
                        onClick = { testLoginAndPreview() },
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Text("Kết nối", fontWeight = FontWeight.Bold)
                    }
                    authMsg?.let { Text(it, fontSize = 12.sp, color = if (it.contains("thành công")) AppColors.SuccessGreen else AppColors.DangerRed) }
                }
            }

            // Overview card
            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Thông tin tổng quan", fontWeight = FontWeight.Bold)
                    CopyInfoRow("Hãng / Loại", device.brand.label) { }
                    CopyInfoRow("Serial (SN)", device.serialNo) {
                        clipboard.setText(AnnotatedString(device.serialNo))
                        toastMsg = "Đã sao chép SN: ${device.serialNo}"
                    }
                    CopyInfoRow("Địa chỉ IP", device.ip) {
                        clipboard.setText(AnnotatedString(device.ip))
                        toastMsg = "Đã sao chép IP: ${device.ip}"
                    }
                    CopyInfoRow("MAC", device.mac.ifBlank { "—" }) {
                        if (device.mac.isNotBlank()) {
                            clipboard.setText(AnnotatedString(device.mac))
                            toastMsg = "Đã sao chép MAC: ${device.mac}"
                        }
                    }
                    CopyInfoRow("Cổng (TCP / HTTP)", "${device.tcpPort} / ${device.httpPort}") { }
                }
            }

            // Actions grid
            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Cấu hình thiết bị", fontWeight = FontWeight.Bold)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        ActionTile("Sửa IP", Icons.Default.SettingsEthernet, Color(0xFF0EA5E9), Modifier.weight(1f)) { activeTool = ConfigToolModal.MODIFY_IP }
                        ActionTile("Đổi mật khẩu", Icons.Default.Key, AppColors.WarningOrange, Modifier.weight(1f)) { activeTool = ConfigToolModal.MODIFY_PASS }
                        ActionTile("Đồng bộ giờ", Icons.Default.AccessTime, AppColors.SuccessGreen, Modifier.weight(1f)) { activeTool = ConfigToolModal.TIME_SYNC }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        ActionTile("Đổi Port", Icons.Default.Router, Color(0xFF8B5CF6), Modifier.weight(1f)) { activeTool = ConfigToolModal.PORT_CONFIG }
                        ActionTile("Set DDNS", Icons.Default.Language, Color(0xFF0284C7), Modifier.weight(1f)) {
                            vm.openDdnsWithDevice(device.ip, device.httpPort, username, password)
                        }
                        ActionTile("Check BH", Icons.Default.VerifiedUser, Color(0xFF059669), Modifier.weight(1f)) { activeTool = ConfigToolModal.WARRANTY }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        ActionTile("Ping", Icons.Default.NetworkPing, Color(0xFF14B8A6), Modifier.weight(1f)) { activeTool = ConfigToolModal.PING }
                        ActionTile("Reboot", Icons.Default.PowerSettingsNew, AppColors.WarningOrange, Modifier.weight(1f)) { showRebootConfirm = true }
                        ActionTile("Khôi phục gốc", Icons.Default.Restore, AppColors.DangerRed, Modifier.weight(1f)) { showResetConfirm = true }
                    }
                }
            }

            toastMsg?.let {
                Text(it, color = AppColors.PrimaryBlue, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
            }
        }
    }

    when (activeTool) {
        ConfigToolModal.MODIFY_IP -> ModifyIpDialog(device, username, password, onDismiss = { activeTool = null })
        ConfigToolModal.MODIFY_PASS -> ModifyPasswordDialog(device, username, password, onDismiss = { activeTool = null })
        ConfigToolModal.TIME_SYNC -> TimeSyncDialog(device, username, password, onDismiss = { activeTool = null })
        ConfigToolModal.PORT_CONFIG -> PortConfigDialog(device, username, password, onDismiss = { activeTool = null })
        ConfigToolModal.WARRANTY -> ModalSheetDialog("Check Bảo Hành", onDismiss = { activeTool = null }) {
            WarrantyCheckPanel(initialSn = device.serialNo)
        }
        ConfigToolModal.PING -> PingDialog(initialHost = device.ip, onDismiss = { activeTool = null })
        else -> {}
    }

    if (showRebootConfirm) {
        AlertDialog(
            onDismissRequest = { showRebootConfirm = false },
            title = { Text("Khởi động lại thiết bị?") },
            text = { Text("Thiết bị ${device.ip} sẽ tạm ngắt kết nối 30–60 giây.") },
            confirmButton = {
                TextButton(onClick = {
                    showRebootConfirm = false
                    scope.launch {
                        try {
                            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, username.ifBlank { "admin" }, password)
                            DahuaRpc2Client.reboot(device.ip, device.httpPort, sid)
                            toastMsg = "Đã gửi lệnh Reboot tới ${device.ip}"
                        } catch (e: Exception) {
                            toastMsg = "Lỗi Reboot: ${e.message}"
                        }
                    }
                }) { Text("Khởi động lại", color = AppColors.DangerRed) }
            },
            dismissButton = { TextButton(onClick = { showRebootConfirm = false }) { Text("Hủy") } }
        )
    }

    if (showResetConfirm) {
        AlertDialog(
            onDismissRequest = { showResetConfirm = false },
            title = { Text("Khôi phục cài đặt gốc?") },
            text = { Text("Thiết bị ${device.ip} sẽ trở về cấu hình mặc định (giữ lại IP).") },
            confirmButton = {
                TextButton(onClick = {
                    showResetConfirm = false
                    scope.launch {
                        try {
                            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, username.ifBlank { "admin" }, password)
                            DahuaRpc2Client.factoryReset(device.ip, device.httpPort, sid)
                            toastMsg = "Đã gửi lệnh khôi phục gốc tới ${device.ip}"
                        } catch (e: Exception) {
                            toastMsg = "Lỗi khôi phục: ${e.message}"
                        }
                    }
                }) { Text("Khôi phục", color = AppColors.DangerRed) }
            },
            dismissButton = { TextButton(onClick = { showResetConfirm = false }) { Text("Hủy") } }
        )
    }
}

@Composable
private fun CopyInfoRow(label: String, value: String, onCopy: () -> Unit) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, fontSize = 13.sp, color = AppColors.TextSecondary, modifier = Modifier.weight(1f))
        Text(value, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        if (value != "—" && value.isNotBlank() && label != "Hãng / Loại" && label != "Cổng (TCP / HTTP)") {
            IconButton(onClick = onCopy, modifier = Modifier.size(28.dp)) {
                Icon(Icons.Default.ContentCopy, "Copy", tint = AppColors.PrimaryBlue, modifier = Modifier.size(15.dp))
            }
        }
    }
}

@Composable
private fun ActionTile(title: String, icon: ImageVector, color: Color, modifier: Modifier, onClick: () -> Unit) {
    Column(
        modifier = modifier
            .background(AppColors.Background, RoundedCornerShape(10.dp))
            .clickable { onClick() }
            .padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Box(
            modifier = Modifier.size(38.dp).background(color.copy(alpha = 0.14f), RoundedCornerShape(10.dp)),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, null, tint = color)
        }
        Text(title, fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

@Composable
fun ModalSheetDialog(title: String, onDismiss: () -> Unit, content: @Composable () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title, fontWeight = FontWeight.Bold, fontSize = 17.sp) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState())) {
                content()
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}

@Composable
fun ManualAddDialog(
    defaultUser: String,
    defaultPass: String,
    onDismiss: () -> Unit,
    onAdd: (String, Int, String, String) -> Unit
) {
    var ip by remember { mutableStateOf("192.168.1.") }
    var port by remember { mutableStateOf("80") }
    var user by remember { mutableStateOf(defaultUser) }
    var pass by remember { mutableStateOf(defaultPass) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Thêm thiết bị thủ công", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = ip, onValueChange = { ip = it }, label = { Text("Địa chỉ IP") }, singleLine = true)
                OutlinedTextField(value = port, onValueChange = { port = it }, label = { Text("Cổng HTTP") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                OutlinedTextField(value = user, onValueChange = { user = it }, label = { Text("Tài khoản") }, singleLine = true)
                PasswordOutlinedField(value = pass, onValueChange = { pass = it }, label = "Mật khẩu")
            }
        },
        confirmButton = { Button(onClick = { onAdd(ip, port.toIntOrNull() ?: 80, user, pass) }) { Text("Thêm") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Hủy") } }
    )
}

@Composable
fun ModifyIpDialog(device: LANDevice, user: String, pass: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var newIp by remember { mutableStateOf(device.ip) }
    var mask by remember { mutableStateOf(device.subnetMask.ifBlank { "255.255.255.0" }) }
    var gw by remember { mutableStateOf(device.gateway.ifBlank { "192.168.1.1" }) }
    var dhcp by remember { mutableStateOf(device.dhcpEnabled) }
    var progress by remember { mutableStateOf(0f) }
    var statusText by remember { mutableStateOf<String?>(null) }
    var isRunning by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Sửa đổi IP (${device.ip})", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Bật DHCP (IP động)", modifier = Modifier.weight(1f))
                    Switch(checked = dhcp, onCheckedChange = { dhcp = it })
                }
                if (!dhcp) {
                    OutlinedTextField(value = newIp, onValueChange = { newIp = it }, label = { Text("IP mới") }, singleLine = true)
                    OutlinedTextField(value = mask, onValueChange = { mask = it }, label = { Text("Subnet Mask") }, singleLine = true)
                    OutlinedTextField(value = gw, onValueChange = { gw = it }, label = { Text("Gateway") }, singleLine = true)
                }
                if (isRunning || progress > 0f) {
                    LinearProgressIndicator(progress = { progress }, modifier = Modifier.fillMaxWidth())
                    Text("${(progress * 100).toInt()}%", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.PrimaryBlue)
                }
                statusText?.let { Text(it, fontSize = 12.sp, color = AppColors.TextPrimary) }
            }
        },
        confirmButton = {
            Button(
                enabled = !isRunning,
                onClick = {
                    scope.launch {
                        isRunning = true
                        progress = 0.2f
                        statusText = "Đang thử đổi IP qua DHIP..."
                        val (okDhip, _) = DhipClient.modifyIpViaDhip(device, pass, newIp, mask, gw, dhcp)
                        if (okDhip) {
                            progress = 1f
                            statusText = "Đổi IP thành công (DHIP)!"
                            isRunning = false
                            return@launch
                        }
                        progress = 0.55f
                        statusText = "Đang thử đổi IP qua HTTP RPC2..."
                        try {
                            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, user.ifBlank { "admin" }, pass)
                            DahuaRpc2Client.modifyNetwork(device.ip, device.httpPort, sid, newIp, mask, gw, dhcp)
                            progress = 1f
                            statusText = "Đổi IP thành công (RPC2)!"
                        } catch (e: Exception) {
                            progress = 1f
                            statusText = "Thất bại: ${e.message}"
                        } finally {
                            isRunning = false
                        }
                    }
                }
            ) { Text("Lưu IP") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}

@Composable
fun ModifyPasswordDialog(device: LANDevice, user: String, oldPass: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var curPass by remember { mutableStateOf(oldPass) }
    var newPass by remember { mutableStateOf("") }
    var msg by remember { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Đổi mật khẩu (${device.ip})", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                PasswordOutlinedField(value = curPass, onValueChange = { curPass = it }, label = "Mật khẩu hiện tại")
                PasswordOutlinedField(value = newPass, onValueChange = { newPass = it }, label = "Mật khẩu mới")
                msg?.let { Text(it, fontSize = 12.sp) }
            }
        },
        confirmButton = {
            Button(onClick = {
                scope.launch {
                    try {
                        val sid = DahuaRpc2Client.login(device.ip, device.httpPort, user.ifBlank { "admin" }, curPass)
                        DahuaRpc2Client.modifyPassword(device.ip, device.httpPort, sid, curPass, newPass)
                        msg = "Đổi mật khẩu thành công!"
                    } catch (e: Exception) {
                        msg = "Lỗi: ${e.message}"
                    }
                }
            }) { Text("Đổi mật khẩu") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}

@Composable
fun TimeSyncDialog(device: LANDevice, user: String, pass: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var ntpEnabled by remember { mutableStateOf(true) }
    var server by remember { mutableStateOf("time.windows.com") }
    var ntpPort by remember { mutableStateOf("123") }
    var tzIndex by remember { mutableStateOf("12") }
    var loadedInfo by remember { mutableStateOf<String?>(null) }
    var statusMsg by remember { mutableStateOf<String?>(null) }
    var isBusy by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Đồng bộ thời gian (${device.ip})", fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(
                    enabled = !isBusy,
                    onClick = {
                        scope.launch {
                            isBusy = true
                            try {
                                val sid = DahuaRpc2Client.login(device.ip, device.httpPort, user.ifBlank { "admin" }, pass)
                                val info = DahuaRpc2Client.getNtpAndTime(device.ip, device.httpPort, sid)
                                DahuaRpc2Client.logout(device.ip, device.httpPort, sid)
                                ntpEnabled = info.ntpEnabled
                                server = info.server
                                ntpPort = info.ntpPort.toString()
                                tzIndex = info.timeZone.toString()
                                loadedInfo = "Giờ cam: ${info.currentTime}\nNTP: ${if (info.ntpEnabled) "Đang bật" else "Tắt"}\nServer: ${info.server}:${info.ntpPort}\nMúi giờ Index: ${info.timeZone}"
                            } catch (e: Exception) {
                                loadedInfo = "Không đọc được: ${e.message}"
                            } finally {
                                isBusy = false
                            }
                        }
                    },
                    modifier = Modifier.fillMaxWidth()
                ) { Text("Load thông số hiện tại") }

                loadedInfo?.let {
                    Text(it, fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = AppColors.PrimaryBlue)
                }

                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Tự động bật NTP (UTC+7)", modifier = Modifier.weight(1f))
                    Switch(checked = ntpEnabled, onCheckedChange = { ntpEnabled = it })
                }
                OutlinedTextField(value = server, onValueChange = { server = it }, label = { Text("Máy chủ NTP") }, singleLine = true)
                OutlinedTextField(value = ntpPort, onValueChange = { ntpPort = it }, label = { Text("Cổng NTP") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                statusMsg?.let { Text(it, fontSize = 12.sp, color = AppColors.SuccessGreen) }
            }
        },
        confirmButton = {
            Button(
                enabled = !isBusy,
                onClick = {
                    scope.launch {
                        isBusy = true
                        try {
                            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, user.ifBlank { "admin" }, pass)
                            DahuaRpc2Client.syncTimeAndNtp(
                                device.ip, device.httpPort, sid, Date(), ntpEnabled, server,
                                ntpPort.toIntOrNull() ?: 123, tzIndex.toIntOrNull() ?: 12
                            )
                            DahuaRpc2Client.logout(device.ip, device.httpPort, sid)
                            statusMsg = "Đồng bộ thời gian & NTP thành công!"
                        } catch (e: Exception) {
                            statusMsg = "Lỗi: ${e.message}"
                        } finally {
                            isBusy = false
                        }
                    }
                }
            ) { Text("Đồng bộ ngay") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}

@Composable
fun PortConfigDialog(device: LANDevice, user: String, pass: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var tcpPort by remember { mutableStateOf(device.tcpPort.toString()) }
    var httpPort by remember { mutableStateOf(device.httpPort.toString()) }
    var rtspPort by remember { mutableStateOf(device.rtspPort.toString()) }
    var msg by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        try {
            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, user.ifBlank { "admin" }, pass)
            val info = DahuaRpc2Client.getPorts(device.ip, device.httpPort, sid)
            DahuaRpc2Client.logout(device.ip, device.httpPort, sid)
            tcpPort = info.tcpPort.toString()
            httpPort = info.httpPort.toString()
            rtspPort = info.rtspPort.toString()
        } catch (_: Exception) {
        }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Đổi Port (${device.ip})", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = tcpPort, onValueChange = { tcpPort = it }, label = { Text("Cổng TCP (mặc định 37777)") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                OutlinedTextField(value = httpPort, onValueChange = { httpPort = it }, label = { Text("Cổng HTTP (mặc định 80)") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                OutlinedTextField(value = rtspPort, onValueChange = { rtspPort = it }, label = { Text("Cổng RTSP (mặc định 554)") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                msg?.let { Text(it, fontSize = 12.sp) }
            }
        },
        confirmButton = {
            Button(onClick = {
                scope.launch {
                    try {
                        val sid = DahuaRpc2Client.login(device.ip, device.httpPort, user.ifBlank { "admin" }, pass)
                        DahuaRpc2Client.setPorts(
                            device.ip, device.httpPort, sid,
                            tcpPort.toIntOrNull() ?: 37777,
                            httpPort.toIntOrNull() ?: 80,
                            rtspPort.toIntOrNull() ?: 554
                        )
                        DahuaRpc2Client.logout(device.ip, device.httpPort, sid)
                        msg = "Đã lưu cấu hình Port thành công!"
                    } catch (e: Exception) {
                        msg = "Lỗi: ${e.message}"
                    }
                }
            }) { Text("Lưu Port") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}

@Composable
fun PingDialog(initialHost: String, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var host by remember { mutableStateOf(initialHost) }
    var output by remember { mutableStateOf("") }
    var running by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Ping mạng", fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = host, onValueChange = { host = it }, label = { Text("IP / Host") }, singleLine = true)
                if (output.isNotEmpty()) {
                    Text(output, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                }
            }
        },
        confirmButton = {
            Button(
                enabled = !running,
                onClick = {
                    scope.launch {
                        running = true
                        val sb = StringBuilder()
                        repeat(4) { i ->
                            val t0 = System.currentTimeMillis()
                            val ok = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                                DhipClient.isHostAliveFast(host.trim())
                            }
                            val dt = System.currentTimeMillis() - t0
                            sb.appendLine("#${i + 1}: ${if (ok) "Online (${dt}ms)" else "Timeout"}")
                            output = sb.toString()
                        }
                        running = false
                    }
                }
            ) { Text(if (running) "Đang Ping..." else "Bắt đầu Ping") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}
