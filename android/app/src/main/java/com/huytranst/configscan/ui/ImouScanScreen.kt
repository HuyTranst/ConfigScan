package com.huytranst.configscan.ui

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckBox
import androidx.compose.material.icons.filled.CheckBoxOutlineBlank
import androidx.compose.material.icons.filled.AccessTime
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.CompareArrows
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Key
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Restore
import androidx.compose.material.icons.filled.Router
import androidx.compose.material.icons.filled.SdStorage
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.SettingsEthernet
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.data.DeviceBrand
import com.huytranst.configscan.data.IPScanCompareResult
import com.huytranst.configscan.data.IPScanSnapshot
import com.huytranst.configscan.data.LANDevice
import com.huytranst.configscan.data.ScannedDeviceKind
import com.huytranst.configscan.network.DahuaRpc2Client
import com.huytranst.configscan.network.DhipClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private enum class ImouHostOp { MODIFY_IP, CHANGE_PORT, WARRANTY }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ImouScanScreen(vm: MainViewModel) {
    var showIpScanner by remember { mutableStateOf(false) }
    var showQrExport by remember { mutableStateOf(false) }
    var passwordPromptDevice by remember { mutableStateOf<LANDevice?>(null) }
    var warrantySnTarget by remember { mutableStateOf<String?>(null) }
    var detailDevice by remember { mutableStateOf<Pair<LANDevice, String>?>(null) }

    if (showIpScanner) {
        ImouIpScannerScreen(vm = vm, onBack = { showIpScanner = false })
        return
    }

    if (showQrExport) {
        QRExportScreen(vm = vm, onBack = { showQrExport = false })
        return
    }

    if (detailDevice != null) {
        val (dev, pass) = detailDevice!!
        ImouDeviceDetailScreen(
            vm = vm,
            device = dev,
            password = pass,
            onBack = { detailDevice = null }
        )
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Imou Scan", fontWeight = FontWeight.Bold, fontSize = 18.sp) },
                actions = {
                    OutlinedButton(
                        onClick = { showIpScanner = true },
                        modifier = Modifier.padding(end = 6.dp)
                    ) {
                        Text("Quét IP", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.ImouOrange)
                    }
                    IconButton(onClick = { vm.clearAndRescan() }) {
                        Icon(Icons.Default.Refresh, "Quét lại", tint = AppColors.ImouOrange)
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            if (vm.isScanning) {
                LinearProgressIndicator(modifier = Modifier.fillMaxWidth(), color = AppColors.ImouOrange)
            }
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                item {
                    Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                        Column(modifier = Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Column {
                                Text("Thiết bị trong mạng LAN (${vm.devices.size})", fontWeight = FontWeight.Bold)
                                Text("Chạm vào thiết bị để nhập mật khẩu hoặc Check BH không cần đăng nhập.", fontSize = 12.sp, color = AppColors.TextSecondary)
                            }
                            Row(
                                modifier = Modifier.horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Button(
                                    onClick = { showIpScanner = true },
                                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.RouterPurple)
                                ) {
                                    Text("Quét IP", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }
                                Button(
                                    onClick = { showQrExport = true },
                                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange)
                                ) {
                                    Text("QR Export", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }
                                OutlinedButton(onClick = { warrantySnTarget = "" }) {
                                    Text("Check BH", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                }

                items(vm.devices, key = { it.id }) { dev ->
                    val accent = if (dev.brand == DeviceBrand.IMOU) AppColors.ImouOrange else AppColors.PrimaryBlue
                    Card(
                        colors = CardDefaults.cardColors(containerColor = Color.White),
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier.fillMaxWidth().clickable { passwordPromptDevice = dev }
                    ) {
                        Row(
                            modifier = Modifier.padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(
                                modifier = Modifier.size(44.dp).background(accent.copy(alpha = 0.12f), RoundedCornerShape(10.dp)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Default.Videocam, null, tint = accent)
                            }
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text("${dev.displayName} (${dev.brand.label})", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text("IP: ${dev.ip} • SN: ${dev.serialNo}", fontSize = 12.sp, fontFamily = FontFamily.Monospace, color = AppColors.TextSecondary)
                            }
                        }
                    }
                }
            }
        }
    }

    passwordPromptDevice?.let { dev ->
        var pwd by remember { mutableStateOf(vm.defaultPassword) }
        AlertDialog(
            onDismissRequest = { passwordPromptDevice = null },
            title = { Text("Đăng nhập ${dev.displayName}", fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("IP: ${dev.ip} • SN: ${dev.serialNo}", fontSize = 12.sp, color = AppColors.TextSecondary)
                    PasswordOutlinedField(value = pwd, onValueChange = { pwd = it }, label = "Mật khẩu thiết bị")
                    OutlinedButton(
                        onClick = {
                            val sn = dev.serialNo
                            passwordPromptDevice = null
                            warrantySnTarget = sn
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Default.VerifiedUser, null, tint = AppColors.SuccessGreen)
                        Spacer(Modifier.width(6.dp))
                        Text("Check Bảo Hành theo SN (Không cần đăng nhập)", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                    }
                }
            },
            confirmButton = {
                Button(
                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange),
                    onClick = {
                        passwordPromptDevice = null
                        detailDevice = dev to pwd
                    }
                ) { Text("Xác nhận") }
            },
            dismissButton = { TextButton(onClick = { passwordPromptDevice = null }) { Text("Hủy") } }
        )
    }

    warrantySnTarget?.let { sn ->
        ModalSheetDialog(title = "Check Bảo Hành ($sn)", onDismiss = { warrantySnTarget = null }) {
            WarrantyCheckPanel(initialSn = sn, accentColor = AppColors.ImouOrange)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ImouDeviceDetailScreen(
    vm: MainViewModel,
    device: LANDevice,
    password: String,
    onBack: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var activeDialog by remember { mutableStateOf<String?>(null) }
    var statusMsg by remember { mutableStateOf<String?>(null) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(device.displayName, fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, null) } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("IP: ${device.ip}", fontWeight = FontWeight.Bold)
                    Text("SN: ${device.serialNo}", fontSize = 13.sp, color = AppColors.TextSecondary)
                    Text("MAC: ${device.mac.ifBlank { "—" }}", fontSize = 13.sp, color = AppColors.TextSecondary)
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { activeDialog = "IP" }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue)) {
                    Text("Đổi IP", fontSize = 12.sp)
                }
                Button(onClick = { activeDialog = "TIME" }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.SuccessGreen)) {
                    Text("Đồng bộ giờ", fontSize = 12.sp)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { activeDialog = "PORT" }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.RouterPurple)) {
                    Text("Đổi Port", fontSize = 12.sp)
                }
                Button(onClick = { activeDialog = "PASS" }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.WarningOrange)) {
                    Text("Đổi Mật khẩu", fontSize = 12.sp)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { vm.openDdnsWithDevice(device.ip, device.httpPort, "admin", password) }, modifier = Modifier.weight(1f)) {
                    Text("Set DDNS", fontSize = 12.sp)
                }
                Button(onClick = { activeDialog = "BH" }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange)) {
                    Text("Check BH", fontSize = 12.sp)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = {
                    scope.launch {
                        try {
                            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, "admin", password)
                            DahuaRpc2Client.formatSdCard(device.ip, device.httpPort, sid)
                            DahuaRpc2Client.logout(device.ip, device.httpPort, sid)
                            statusMsg = "Đã gửi lệnh Format thẻ nhớ!"
                        } catch (e: Exception) {
                            statusMsg = "Lỗi Format: ${e.message}"
                        }
                    }
                }, modifier = Modifier.weight(1f)) {
                    Icon(Icons.Default.SdStorage, null)
                    Text(" Format SD", fontSize = 12.sp)
                }
                OutlinedButton(onClick = {
                    scope.launch {
                        try {
                            val sid = DahuaRpc2Client.login(device.ip, device.httpPort, "admin", password)
                            DahuaRpc2Client.reboot(device.ip, device.httpPort, sid)
                            statusMsg = "Đã gửi lệnh Reboot!"
                        } catch (e: Exception) {
                            statusMsg = "Lỗi Reboot: ${e.message}"
                        }
                    }
                }, modifier = Modifier.weight(1f)) {
                    Icon(Icons.Default.PowerSettingsNew, null, tint = AppColors.DangerRed)
                    Text(" Reboot", fontSize = 12.sp, color = AppColors.DangerRed)
                }
            }
            statusMsg?.let { Text(it, fontSize = 13.sp, color = AppColors.PrimaryBlue) }
        }
    }

    when (activeDialog) {
        "IP" -> ModifyIpDialog(device, "admin", password) { activeDialog = null }
        "TIME" -> TimeSyncDialog(device, "admin", password) { activeDialog = null }
        "PORT" -> PortConfigDialog(device, "admin", password) { activeDialog = null }
        "PASS" -> ModifyPasswordDialog(device, "admin", password) { activeDialog = null }
        "BH" -> ModalSheetDialog("Check Bảo Hành", onDismiss = { activeDialog = null }) {
            WarrantyCheckPanel(initialSn = device.serialNo, accentColor = AppColors.ImouOrange)
        }
    }
}

// MARK: - Quét IP (Ẩn offline mặc định, Chỉ camera, Xóa hết, Lưu nhiều lần quét & So sánh)

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun ImouIpScannerScreen(vm: MainViewModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val localNet = remember { DhipClient.currentLocalNetwork() }
    val prefix = localNet.prefix
    val allOctets = remember { (1..255).toList() }

    var hideOffline by remember { mutableStateOf(true) }
    var onlyCameras by remember { mutableStateOf(false) }
    var isScanning by remember { mutableStateOf(false) }
    var scannedCount by remember { mutableStateOf(0) }

    val liveOccupied = remember { mutableStateListOf<Int>() }
    val liveKinds = remember { mutableStateMapOf<Int, ScannedDeviceKind>() }
    val liveDevices = remember { mutableStateMapOf<Int, LANDevice>() }

    val scanHistory = remember { mutableStateListOf<IPScanSnapshot>() }
    val selectedSnapshotIds = remember { mutableStateListOf<String>() }
    var compareResult by remember { mutableStateOf<IPScanCompareResult?>(null) }

    var inspectedTarget by remember { mutableStateOf<Triple<String, ScannedDeviceKind, LANDevice?>?>(null) }
    var saveArchiveTarget by remember { mutableStateOf<Pair<String, List<SavedIPScanDeviceItem>>?>(null) }
    var showSearchArchiveDialog by remember { mutableStateOf(false) }

    fun filterOctets(occupied: Set<Int>, kinds: Map<Int, ScannedDeviceKind>): List<Int> {
        if (onlyCameras) {
            return allOctets.filter { o ->
                occupied.contains(o) && (kinds[o] == ScannedDeviceKind.IMOU || kinds[o] == ScannedDeviceKind.DAHUA)
            }
        }
        return if (hideOffline) allOctets.filter { occupied.contains(it) } else allOctets
    }

    fun startScan() {
        if (isScanning) return
        scope.launch {
            isScanning = true
            scannedCount = 0
            liveOccupied.clear()
            liveKinds.clear()
            liveDevices.clear()

            // 1. Broadcast DHIP 37810 song song
            val broadcastJob = launch(Dispatchers.IO) {
                DhipClient.discoverDevices { dev ->
                    val oct = dev.ip.split(".").lastOrNull()?.toIntOrNull()
                    if (oct != null && dev.ip.startsWith("$prefix.")) {
                        launch(Dispatchers.Main) {
                            if (!liveOccupied.contains(oct)) liveOccupied.add(oct)
                            liveDevices[oct] = dev
                            liveKinds[oct] = if (dev.brand == DeviceBrand.IMOU) ScannedDeviceKind.IMOU else ScannedDeviceKind.DAHUA
                        }
                    }
                }
            }

            // 2. Quét từng IP song song với Semaphore(32)
            val sem = Semaphore(32)
            withContext(Dispatchers.IO) {
                allOctets.map { oct ->
                    async {
                        sem.withPermit {
                            val ip = "$prefix.$oct"
                            val alive = DhipClient.isHostAliveFast(ip)
                            var foundDev: LANDevice? = null
                            var kind = ScannedDeviceKind.OTHER
                            if (alive) {
                                if (oct != 1 && oct != 254) {
                                    foundDev = DhipClient.probeSingleDevice(ip, 850)
                                }
                                kind = when {
                                    foundDev != null -> if (foundDev.brand == DeviceBrand.IMOU) ScannedDeviceKind.IMOU else ScannedDeviceKind.DAHUA
                                    DhipClient.isPortOpen(ip, 37777, 220) -> ScannedDeviceKind.DAHUA
                                    oct == 1 || oct == 254 || DhipClient.isPortOpen(ip, 53, 140) -> ScannedDeviceKind.ROUTER
                                    else -> ScannedDeviceKind.OTHER
                                }
                            }
                            withContext(Dispatchers.Main) {
                                scannedCount++
                                if (alive) {
                                    if (!liveOccupied.contains(oct)) liveOccupied.add(oct)
                                    if (foundDev != null) {
                                        liveDevices[oct] = foundDev
                                        liveKinds[oct] = if (foundDev.brand == DeviceBrand.IMOU) ScannedDeviceKind.IMOU else ScannedDeviceKind.DAHUA
                                    } else if (liveKinds[oct] == null || (liveKinds[oct] == ScannedDeviceKind.OTHER && kind != ScannedDeviceKind.OTHER)) {
                                        liveKinds[oct] = kind
                                    }
                                }
                            }
                        }
                    }
                }.awaitAll()
            }
            broadcastJob.join()

            scanHistory.add(
                IPScanSnapshot(
                    index = scanHistory.size + 1,
                    timestampMs = System.currentTimeMillis(),
                    prefix = prefix,
                    occupiedOctets = liveOccupied.toSet(),
                    deviceKinds = liveKinds.toMap(),
                    discoveredDevices = liveDevices.toMap()
                )
            )
            isScanning = false
        }
    }

    LaunchedEffect(Unit) {
        if (scanHistory.isEmpty()) startScan()
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(if (isScanning) "Đang quét…" else "Kết quả quét IP", fontWeight = FontWeight.Bold) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.Default.ArrowBack, null) } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            // Header cố định không bị trôi
            Column(modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val imouCount = liveOccupied.count { liveKinds[it] == ScannedDeviceKind.IMOU }
                val dahuaCount = liveOccupied.count { liveKinds[it] == ScannedDeviceKind.DAHUA }
                Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(10.dp)) {
                    Column(modifier = Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("${liveOccupied.size}", fontSize = 20.sp, fontWeight = FontWeight.Bold, color = AppColors.SuccessGreen)
                                Text("IP đã dùng", fontSize = 12.sp)
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text("${255 - liveOccupied.size}", fontSize = 20.sp, fontWeight = FontWeight.Bold)
                                Text("IP khả dụng", fontSize = 12.sp)
                            }
                        }
                        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text("Tổng số camera: ${imouCount + dahuaCount}", fontSize = 13.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                            Text("Imou: $imouCount • Dahua: $dahuaCount", fontSize = 12.sp, color = AppColors.TextSecondary, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }

                Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(10.dp)) {
                    Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Button(
                                onClick = { hideOffline = !hideOffline },
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = if (hideOffline) AppColors.PrimaryBlue else AppColors.PrimaryBlue.copy(alpha = 0.14f)
                                )
                            ) {
                                Icon(if (hideOffline) Icons.Default.VisibilityOff else Icons.Default.Visibility, null, modifier = Modifier.size(14.dp), tint = if (hideOffline) Color.White else AppColors.PrimaryBlue)
                                Spacer(Modifier.width(4.dp))
                                Text(if (hideOffline) "On" else "On/Off", fontSize = 11.sp, color = if (hideOffline) Color.White else AppColors.PrimaryBlue)
                            }

                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier
                                    .background(if (onlyCameras) AppColors.ImouOrange.copy(alpha = 0.14f) else AppColors.Background, RoundedCornerShape(20.dp))
                                    .clickable { onlyCameras = !onlyCameras }
                                    .padding(horizontal = 10.dp, vertical = 4.dp)
                            ) {
                                Switch(
                                    checked = onlyCameras,
                                    onCheckedChange = { onlyCameras = it },
                                    colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = AppColors.ImouOrange)
                                )
                                Spacer(Modifier.width(4.dp))
                                Text("Camera", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = if (onlyCameras) AppColors.ImouOrange else AppColors.TextPrimary)
                            }

                            if (scanHistory.isNotEmpty() || liveOccupied.isNotEmpty()) {
                                OutlinedButton(onClick = {
                                    scanHistory.clear()
                                    selectedSnapshotIds.clear()
                                    compareResult = null
                                    liveOccupied.clear()
                                    liveKinds.clear()
                                    liveDevices.clear()
                                }) {
                                    Icon(Icons.Default.Delete, null, tint = AppColors.DangerRed, modifier = Modifier.size(14.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("Xóa hết", fontSize = 11.sp, color = AppColors.DangerRed)
                                }
                            }

                            if (selectedSnapshotIds.size == 2) {
                                Button(
                                    onClick = {
                                        val picked = scanHistory.filter { selectedSnapshotIds.contains(it.id) }.sortedBy { it.index }
                                        if (picked.size == 2) {
                                            val older = picked[0]
                                            val newer = picked[1]
                                            val newlyOn = (newer.occupiedOctets - older.occupiedOctets).sorted()
                                            val newlyOff = (older.occupiedOctets - newer.occupiedOctets).sorted()
                                            val unch = older.occupiedOctets.intersect(newer.occupiedOctets).size
                                            compareResult = IPScanCompareResult(
                                                olderIndex = older.index,
                                                newerIndex = newer.index,
                                                newlyOnline = newlyOn,
                                                newlyOffline = newlyOff,
                                                unchangedOnlineCount = unch,
                                                newlyOnlineKinds = newlyOn.associateWith { newer.deviceKinds[it] ?: ScannedDeviceKind.OTHER },
                                                newlyOnlineDevices = newlyOn.mapNotNull { o -> newer.discoveredDevices[o]?.let { o to it } }.toMap(),
                                                probingOctets = emptySet()
                                            )
                                        }
                                    },
                                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange)
                                ) {
                                    Icon(Icons.Default.CompareArrows, null, modifier = Modifier.size(14.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("So sánh (2)", fontSize = 11.sp)
                                }
                            }

                            if (!isScanning) {
                                Button(
                                    onClick = { startScan() },
                                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.SuccessGreen)
                                ) {
                                    Icon(Icons.Default.Refresh, null, modifier = Modifier.size(14.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("Quét lại", fontSize = 11.sp)
                                }
                            }

                            OutlinedButton(onClick = { showSearchArchiveDialog = true }) {
                                Icon(Icons.Default.Search, null, tint = AppColors.PrimaryBlue, modifier = Modifier.size(14.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Tìm DS", fontSize = 11.sp, color = AppColors.PrimaryBlue)
                            }
                        }
                    }
                }
            }

            // Danh sách các lần quét cuộn độc lập
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(horizontal = 14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                items(scanHistory, key = { it.id }) { snap ->
                    val isSel = selectedSnapshotIds.contains(snap.id)
                    val disp = filterOctets(snap.occupiedOctets, snap.deviceKinds)
                    val timeStr = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(snap.timestampMs))

                    Card(
                        colors = CardDefaults.cardColors(containerColor = Color.White),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth().border(if (isSel) 1.5.dp else 0.dp, if (isSel) AppColors.ImouOrange else Color.Transparent, RoundedCornerShape(10.dp))
                    ) {
                        Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier.clickable {
                                    if (isSel) selectedSnapshotIds.remove(snap.id)
                                    else {
                                        if (selectedSnapshotIds.size >= 2) selectedSnapshotIds.removeAt(0)
                                        selectedSnapshotIds.add(snap.id)
                                    }
                                }
                            ) {
                                Icon(
                                    if (isSel) Icons.Default.CheckBox else Icons.Default.CheckBoxOutlineBlank,
                                    null,
                                    tint = if (isSel) AppColors.ImouOrange else AppColors.TextSecondary
                                )
                                Spacer(Modifier.width(8.dp))
                                Column(modifier = Modifier.weight(1f)) {
                                    Text("Lần quét #${snap.index} • $timeStr", fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                    Text("${snap.prefix}.X • ${snap.occupiedOctets.size} IP hoạt động", fontSize = 12.sp, color = AppColors.SuccessGreen)
                                }
                                Button(
                                    onClick = {
                                        val itemsWithSn = snap.occupiedOctets.sorted().mapNotNull { oct ->
                                            val d = snap.discoveredDevices[oct] ?: return@mapNotNull null
                                            val sn = d.serialNo.trim()
                                            if (sn.isEmpty()) return@mapNotNull null
                                            SavedIPScanDeviceItem(
                                                ip = d.ip,
                                                serialNo = sn,
                                                mac = d.mac,
                                                tcpPort = d.tcpPort,
                                                httpPort = d.httpPort,
                                                brand = d.brand.label,
                                                deviceName = d.displayName
                                            )
                                        }
                                        saveArchiveTarget = snap.prefix to itemsWithSn
                                    },
                                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                                    contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                ) {
                                    Icon(Icons.Default.CloudUpload, null, modifier = Modifier.size(13.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("Lưu DS", fontSize = 11.sp, fontWeight = FontWeight.Bold)
                                }
                            }
                            OctetGridView(
                                octets = disp,
                                occupied = snap.occupiedOctets,
                                kinds = snap.deviceKinds,
                                onTapOctet = { o ->
                                    inspectedTarget = Triple("$prefix.$o", snap.deviceKinds[o] ?: ScannedDeviceKind.OTHER, snap.discoveredDevices[o])
                                }
                            )
                            val snapImou = snap.occupiedOctets.count { snap.deviceKinds[it] == ScannedDeviceKind.IMOU }
                            val snapDahua = snap.occupiedOctets.count { snap.deviceKinds[it] == ScannedDeviceKind.DAHUA }
                            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text("Tổng số camera: ${snapImou + snapDahua}", fontSize = 12.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                                Text("Imou: $snapImou • Dahua: $snapDahua", fontSize = 11.5.sp, color = AppColors.TextSecondary, fontWeight = FontWeight.SemiBold)
                            }
                        }
                    }
                }

                if (isScanning || scanHistory.isEmpty()) {
                    item {
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(10.dp)) {
                            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text(
                                    if (isScanning) "Đang quét Lần #${scanHistory.size + 1} ($scannedCount/255)…" else "Chưa có dữ liệu quét",
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 14.sp
                                )
                                if (isScanning) LinearProgressIndicator(progress = { scannedCount / 255f }, modifier = Modifier.fillMaxWidth())
                                val liveSet = liveOccupied.toSet()
                                val disp = filterOctets(liveSet, liveKinds)
                                OctetGridView(
                                    octets = disp,
                                    occupied = liveSet,
                                    kinds = liveKinds,
                                    onTapOctet = { o ->
                                        inspectedTarget = Triple("$prefix.$o", liveKinds[o] ?: ScannedDeviceKind.OTHER, liveDevices[o])
                                    }
                                )
                            }
                        }
                    }
                }

                compareResult?.let { res ->
                    item {
                        Card(
                            colors = CardDefaults.cardColors(containerColor = Color.White),
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth().border(1.5.dp, AppColors.PrimaryBlue.copy(alpha = 0.4f), RoundedCornerShape(12.dp))
                        ) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text("Kết quả so sánh: Lần #${res.olderIndex} → Lần #${res.newerIndex}", fontWeight = FontWeight.Bold, color = AppColors.PrimaryBlue)
                                Text("Vẫn hoạt động bình thường: ${res.unchangedOnlineCount} IP", fontSize = 12.sp, color = AppColors.TextSecondary)
                                Text("IP mới vừa hoạt động (${res.newlyOnline.size}):", fontWeight = FontWeight.Bold, color = AppColors.SuccessGreen, fontSize = 13.sp)
                                if (res.newlyOnline.isEmpty()) {
                                    Text("Không có IP mới hoạt động.", fontSize = 12.sp, color = AppColors.TextSecondary)
                                } else {
                                    res.newlyOnline.forEach { o ->
                                        val dev = res.newlyOnlineDevices[o]
                                        val kind = res.newlyOnlineKinds[o] ?: ScannedDeviceKind.OTHER
                                        Column(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .background(AppColors.Background, RoundedCornerShape(8.dp))
                                                .clickable { inspectedTarget = Triple("$prefix.$o", kind, dev) }
                                                .padding(8.dp)
                                        ) {
                                            Text("$prefix.$o (${kind.label})", fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace)
                                            Text("Tên: ${dev?.displayName ?: kind.label}", fontSize = 12.sp)
                                            Text("SN: ${dev?.serialNo?.ifBlank { "—" } ?: "—"} • MAC: ${dev?.mac?.ifBlank { "—" } ?: "—"}", fontSize = 11.5.sp, fontFamily = FontFamily.Monospace, color = AppColors.TextSecondary)
                                        }
                                    }
                                }
                                Text("IP vừa offline (${res.newlyOffline.size}):", fontWeight = FontWeight.Bold, color = AppColors.DangerRed, fontSize = 13.sp)
                                Text(
                                    if (res.newlyOffline.isEmpty()) "Không có IP nào bị offline." else res.newlyOffline.joinToString(", ") { "$prefix.$it" },
                                    fontSize = 12.5.sp,
                                    color = if (res.newlyOffline.isEmpty()) AppColors.TextSecondary else AppColors.DangerRed
                                )
                            }
                        }
                    }
                }
                item { Spacer(Modifier.height(16.dp)) }
            }
        }
    }

    inspectedTarget?.let { (ip, kind, dev) ->
        ScannedHostDetailDialog(
            vm = vm,
            ip = ip,
            kind = kind,
            initialDevice = dev,
            onDismiss = { inspectedTarget = null }
        )
    }

    saveArchiveTarget?.let { (targetPrefix, itemsToSave) ->
        SaveIPScanDialog(
            vm = vm,
            prefix = targetPrefix,
            items = itemsToSave,
            onDismiss = { saveArchiveTarget = null }
        )
    }

    if (showSearchArchiveDialog) {
        SearchIPScanDialog(
            vm = vm,
            onDismiss = { showSearchArchiveDialog = false }
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun OctetGridView(
    octets: List<Int>,
    occupied: Set<Int>,
    kinds: Map<Int, ScannedDeviceKind>,
    onTapOctet: (Int) -> Unit
) {
    if (octets.isEmpty()) {
        Text("Không có IP phù hợp bộ lọc.", fontSize = 13.sp, color = AppColors.TextSecondary)
        return
    }
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        maxItemsInEachRow = 6
    ) {
        octets.forEach { oct ->
            val isOcc = occupied.contains(oct)
            val kind = kinds[oct] ?: ScannedDeviceKind.OTHER
            val tint = when (kind) {
                ScannedDeviceKind.IMOU -> AppColors.ImouOrange
                ScannedDeviceKind.DAHUA -> AppColors.PrimaryBlue
                ScannedDeviceKind.ROUTER -> AppColors.RouterPurple
                ScannedDeviceKind.OTHER -> AppColors.SuccessGreen
            }
            Box(
                modifier = Modifier
                    .width(48.dp)
                    .height(44.dp)
                    .background(if (isOcc) tint.copy(alpha = 0.12f) else AppColors.Background, RoundedCornerShape(6.dp))
                    .border(if (isOcc) 1.5.dp else 1.dp, if (isOcc) tint else AppColors.Background, RoundedCornerShape(6.dp))
                    .clickable(enabled = isOcc) { onTapOctet(oct) },
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("$oct", fontSize = 12.sp, fontWeight = if (isOcc) FontWeight.Bold else FontWeight.Normal, color = if (isOcc) tint else AppColors.TextSecondary)
                    if (isOcc) Text(kind.label, fontSize = 8.sp, color = tint, maxLines = 1)
                }
                if (isOcc && (kind == ScannedDeviceKind.IMOU || kind == ScannedDeviceKind.DAHUA)) {
                    BlinkingDot(color = tint, modifier = Modifier.align(Alignment.TopEnd).padding(3.dp))
                }
            }
        }
    }
}

@Composable
private fun BlinkingDot(color: Color, modifier: Modifier = Modifier) {
    val inf = rememberInfiniteTransition(label = "blink")
    val alpha by inf.animateFloat(
        initialValue = 0.25f,
        targetValue = 1.0f,
        animationSpec = infiniteRepeatable(tween(650), RepeatMode.Reverse),
        label = "alpha"
    )
    val scale by inf.animateFloat(
        initialValue = 0.85f,
        targetValue = 1.25f,
        animationSpec = infiniteRepeatable(tween(650), RepeatMode.Reverse),
        label = "scale"
    )
    Box(
        modifier = modifier
            .size(6.dp)
            .scale(scale)
            .alpha(alpha)
            .background(color, CircleShape)
    )
}

@Composable
private fun ScannedHostDetailDialog(
    vm: MainViewModel,
    ip: String,
    kind: ScannedDeviceKind,
    initialDevice: LANDevice?,
    onDismiss: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val clipboard = LocalClipboardManager.current
    var dev by remember { mutableStateOf(initialDevice) }
    var pwd by remember { mutableStateOf(vm.defaultPassword) }
    var copiedMsg by remember { mutableStateOf<String?>(null) }
    var opMsg by remember { mutableStateOf<String?>(null) }
    var activeOp by remember { mutableStateOf<ImouHostOp?>(null) }
    var showRebootConfirm by remember { mutableStateOf(false) }

    LaunchedEffect(ip) {
        if (dev == null && (kind == ScannedDeviceKind.IMOU || kind == ScannedDeviceKind.DAHUA)) {
            dev = withContext(Dispatchers.IO) { DhipClient.probeSingleDevice(ip, 1400) }
        }
    }

    val resolvedDev = dev ?: LANDevice(
        id = "${ip}_manual",
        brand = if (kind == ScannedDeviceKind.IMOU) DeviceBrand.IMOU else DeviceBrand.DAHUA,
        ip = ip
    )

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Chi tiết IP $ip", fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                fun copyField(label: String, v: String) {
                    clipboard.setText(AnnotatedString(v))
                    copiedMsg = "Đã sao chép $label: $v"
                }

                dev?.let { d ->
                    HostCopyRow("Tên", d.displayName) { copyField("Tên", d.displayName) }
                    HostCopyRow("Hãng", d.brand.label) { copyField("Hãng", d.brand.label) }
                    HostCopyRow("SN", d.serialNo) { copyField("SN", d.serialNo) }
                    HostCopyRow("MAC", d.mac.ifBlank { "—" }) { if (d.mac.isNotBlank()) copyField("MAC", d.mac) }
                    HostCopyRow("IP", d.ip) { copyField("IP", d.ip) }
                    OutlinedButton(
                        onClick = { copyField("toàn bộ", "Tên: ${d.displayName}\nHãng: ${d.brand.label}\nSN: ${d.serialNo}\nMAC: ${d.mac}\nIP: ${d.ip}") },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Default.ContentCopy, null, modifier = Modifier.size(14.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Sao chép toàn bộ thông số", fontSize = 12.sp)
                    }
                } ?: HostCopyRow("IP", ip) { copyField("IP", ip) }

                copiedMsg?.let { Text(it, fontSize = 12.sp, color = AppColors.SuccessGreen, fontWeight = FontWeight.SemiBold) }

                PasswordOutlinedField(value = pwd, onValueChange = { pwd = it }, label = "Mật khẩu thiết bị")

                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Button(onClick = {
                        vm.openDdnsWithDevice(resolvedDev.ip, resolvedDev.httpPort, "admin", pwd)
                        onDismiss()
                    }, modifier = Modifier.weight(1f)) { Text("Set DDNS", fontSize = 11.sp) }
                    Button(onClick = { activeOp = ImouHostOp.MODIFY_IP }, modifier = Modifier.weight(1f)) { Text("Change IP", fontSize = 11.sp) }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Button(onClick = { activeOp = ImouHostOp.CHANGE_PORT }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.RouterPurple)) { Text("Change Port", fontSize = 11.sp) }
                    Button(onClick = { showRebootConfirm = true }, modifier = Modifier.weight(1f), colors = ButtonDefaults.buttonColors(containerColor = AppColors.ImouOrange)) { Text("Reboot", fontSize = 11.sp) }
                }
                Button(
                    onClick = { activeOp = ImouHostOp.WARRANTY },
                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.SuccessGreen),
                    modifier = Modifier.fillMaxWidth()
                ) { Text("Check BH", fontSize = 12.sp, fontWeight = FontWeight.Bold) }

                opMsg?.let { Text(it, fontSize = 12.sp, color = AppColors.PrimaryBlue) }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )

    when (activeOp) {
        ImouHostOp.MODIFY_IP -> ModifyIpDialog(resolvedDev, "admin", pwd) { activeOp = null }
        ImouHostOp.CHANGE_PORT -> PortConfigDialog(resolvedDev, "admin", pwd) { activeOp = null }
        ImouHostOp.WARRANTY -> ModalSheetDialog("Check Bảo Hành", onDismiss = { activeOp = null }) {
            WarrantyCheckPanel(initialSn = dev?.serialNo ?: "", accentColor = AppColors.ImouOrange)
        }
        null -> {}
    }

    if (showRebootConfirm) {
        AlertDialog(
            onDismissRequest = { showRebootConfirm = false },
            title = { Text("Khởi động lại $ip?") },
            confirmButton = {
                TextButton(onClick = {
                    showRebootConfirm = false
                    scope.launch {
                        try {
                            val sid = DahuaRpc2Client.login(resolvedDev.ip, resolvedDev.httpPort, "admin", pwd)
                            DahuaRpc2Client.reboot(resolvedDev.ip, resolvedDev.httpPort, sid)
                            opMsg = "Đã gửi lệnh Reboot tới $ip."
                        } catch (e: Exception) {
                            opMsg = "Lỗi Reboot: ${e.message}"
                        }
                    }
                }) { Text("Reboot", color = AppColors.DangerRed) }
            },
            dismissButton = { TextButton(onClick = { showRebootConfirm = false }) { Text("Hủy") } }
        )
    }
}

@Composable
private fun HostCopyRow(label: String, value: String, onCopy: () -> Unit) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text("$label: ", fontSize = 13.sp, color = AppColors.TextSecondary)
        Text(value, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        if (value.isNotBlank() && value != "—") {
            IconButton(onClick = onCopy, modifier = Modifier.size(26.dp)) {
                Icon(Icons.Default.ContentCopy, "Copy", tint = AppColors.PrimaryBlue, modifier = Modifier.size(14.dp))
            }
        }
    }
}
