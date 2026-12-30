package com.huytranst.configscan.ui

import android.content.Intent
import android.net.Uri
import androidx.browser.customtabs.CustomTabsIntent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Language
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.data.DDNSFormConfig
import com.huytranst.configscan.network.DdnsService
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DdnsScreen(vm: MainViewModel) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var deviceIp by remember { mutableStateOf("192.168.1.108") }
    var httpPortText by remember { mutableStateOf("80") }
    var authUsername by remember { mutableStateOf(vm.defaultUsername) }
    var authPassword by remember { mutableStateOf(vm.defaultPassword) }

    var enabled by remember { mutableStateOf(false) }
    var serverType by remember { mutableStateOf("DHDDNS") }
    var serverIp by remember { mutableStateOf("www.dahuaddns.com") }
    var domainName by remember { mutableStateOf("") }
    var ddnsUser by remember { mutableStateOf("") }
    var ddnsPass by remember { mutableStateOf("") }
    var timeAlive by remember { mutableStateOf("10") }
    var rawCgiText by remember { mutableStateOf("") }
    var rawRpcJson by remember { mutableStateOf("") }

    var selectedPreset by remember { mutableStateOf("Tùy chỉnh") }
    var showTypeMenu by remember { mutableStateOf(false) }
    var showServerMenu by remember { mutableStateOf(false) }

    var isLoading by remember { mutableStateOf(false) }
    var isSaving by remember { mutableStateOf(false) }
    var statusBanner by remember { mutableStateOf<String?>(null) }
    var errorBanner by remember { mutableStateOf<String?>(null) }

    val serverTypes = listOf("DHDDNS", "FastDDNS", "NO-IP", "DynDNS", "PRIVATE DDNS", "CN99")
    val serverPresets = listOf("vantechddns.com", "fastddns.net", "vinaddns.com", "easterndns.com", "Tùy chỉnh")

    fun loadDdns() {
        focusManager.clearFocus()
        scope.launch {
            isLoading = true
            statusBanner = null
            errorBanner = null
            try {
                val (cfg, method) = DdnsService.fetchDDNS(
                    ip = deviceIp,
                    port = httpPortText.toIntOrNull() ?: 80,
                    username = authUsername.ifBlank { "admin" },
                    password = authPassword
                )
                enabled = cfg.enabled
                serverType = cfg.serverType
                serverIp = cfg.serverIP
                domainName = cfg.domainName
                ddnsUser = cfg.user
                ddnsPass = cfg.password
                timeAlive = cfg.timeAlive
                rawCgiText = cfg.rawCgiText
                rawRpcJson = cfg.rawRpcJson
                val clean = cfg.serverIP.trim().lowercase()
                selectedPreset = serverPresets.firstOrNull { it != "Tùy chỉnh" && it == clean } ?: "Tùy chỉnh"
                statusBanner = "Đã đọc thông tin DDNS ($method)."
            } catch (e: Exception) {
                errorBanner = e.message ?: "Không đọc được thông tin DDNS."
            } finally {
                isLoading = false
            }
        }
    }

    fun saveDdns() {
        focusManager.clearFocus()
        scope.launch {
            isSaving = true
            statusBanner = null
            errorBanner = null
            try {
                val cfg = DDNSFormConfig(
                    enabled = enabled,
                    serverType = serverType,
                    serverIP = serverIp,
                    domainName = domainName,
                    user = ddnsUser,
                    password = ddnsPass,
                    timeAlive = timeAlive,
                    rawCgiText = rawCgiText,
                    rawRpcJson = rawRpcJson
                )
                val msg = DdnsService.saveDDNS(
                    ip = deviceIp,
                    port = httpPortText.toIntOrNull() ?: 80,
                    username = authUsername.ifBlank { "admin" },
                    password = authPassword,
                    config = cfg
                )
                statusBanner = msg
            } catch (e: Exception) {
                errorBanner = e.message ?: "Lỗi lưu DDNS."
            } finally {
                isSaving = false
            }
        }
    }

    fun openWebsite() {
        val raw = serverIp.trim()
        val host = when {
            raw.isNotEmpty() -> raw
            selectedPreset != "Tùy chỉnh" -> selectedPreset
            else -> "vantechddns.com"
        }
        val urlStr = if (host.startsWith("http://", true) || host.startsWith("https://", true)) host else "https://$host"
        try {
            val customTabs = CustomTabsIntent.Builder().build()
            customTabs.launchUrl(context, Uri.parse(urlStr))
        } catch (_: Exception) {
            try {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(urlStr)))
            } catch (_: Exception) {
                errorBanner = "Không thể mở địa chỉ: $urlStr"
            }
        }
    }

    LaunchedEffect(vm.ddnsTriggerCounter) {
        val pendingIp = vm.ddnsPendingIp
        if (!pendingIp.isNullOrBlank()) {
            deviceIp = pendingIp
            vm.ddnsPendingPort?.let { httpPortText = it.toString() }
            vm.ddnsPendingUser?.let { if (it.isNotBlank()) authUsername = it }
            vm.ddnsPendingPass?.let { if (it.isNotBlank()) authPassword = it }
            vm.ddnsPendingIp = null
            statusBanner = "Đã nhận IP $deviceIp từ thiết bị."
            loadDdns()
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Tùy chỉnh tên miền", fontWeight = FontWeight.Bold, fontSize = 18.sp) },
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
            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Kết nối thiết bị", fontWeight = FontWeight.Bold, color = AppColors.TextPrimary)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = deviceIp,
                            onValueChange = { deviceIp = it },
                            label = { Text("IP thiết bị") },
                            singleLine = true,
                            modifier = Modifier.weight(2f)
                        )
                        OutlinedTextField(
                            value = httpPortText,
                            onValueChange = { httpPortText = it },
                            label = { Text("Port") },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.weight(1f)
                        )
                    }
                    OutlinedTextField(
                        value = authUsername,
                        onValueChange = { authUsername = it },
                        label = { Text("Tài khoản đăng nhập") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    PasswordOutlinedField(
                        value = authPassword,
                        onValueChange = { authPassword = it },
                        label = { "Mật khẩu đăng nhập" }.invoke()
                    )
                    Button(
                        onClick = { loadDdns() },
                        enabled = !isLoading && !isSaving,
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        if (isLoading) {
                            CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.height(18.dp))
                            Spacer(Modifier.width(8.dp))
                        }
                        Text(if (isLoading) "Đang đọc DDNS..." else "Đọc thông tin DDNS", fontWeight = FontWeight.Bold)
                    }
                }
            }

            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Check Enable (Bật DDNS)", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Switch(checked = enabled, onCheckedChange = { enabled = it })
                }
            }

            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Cấu hình DDNS (6 dòng)", fontWeight = FontWeight.Bold, color = AppColors.TextPrimary)

                    // 1. Server Type
                    Box {
                        OutlinedTextField(
                            value = serverType,
                            onValueChange = { serverType = it },
                            label = { Text("1. Server Type") },
                            singleLine = true,
                            trailingIcon = {
                                OutlinedButton(onClick = { showTypeMenu = true }, modifier = Modifier.padding(end = 4.dp)) {
                                    Text("Chọn", fontSize = 12.sp)
                                    Icon(Icons.Default.ArrowDropDown, null)
                                }
                            },
                            modifier = Modifier.fillMaxWidth()
                        )
                        DropdownMenu(expanded = showTypeMenu, onDismissRequest = { showTypeMenu = false }) {
                            serverTypes.forEach { t ->
                                DropdownMenuItem(text = { Text(t) }, onClick = { serverType = t; showTypeMenu = false })
                            }
                        }
                    }

                    // 2. Server IP + Danh sách chọn nhanh + Nút Duyệt
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("2. Server IP", fontWeight = FontWeight.SemiBold, fontSize = 13.sp, modifier = Modifier.weight(1f))
                            Box {
                                OutlinedButton(onClick = { showServerMenu = true }) {
                                    Text(selectedPreset, fontSize = 12.sp)
                                    Icon(Icons.Default.ArrowDropDown, null)
                                }
                                DropdownMenu(expanded = showServerMenu, onDismissRequest = { showServerMenu = false }) {
                                    serverPresets.forEach { preset ->
                                        DropdownMenuItem(
                                            text = { Text(preset) },
                                            onClick = {
                                                selectedPreset = preset
                                                if (preset != "Tùy chỉnh") serverIp = preset
                                                showServerMenu = false
                                            }
                                        )
                                    }
                                }
                            }
                            Button(
                                onClick = { openWebsite() },
                                colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue)
                            ) {
                                Icon(Icons.Default.Language, null, modifier = Modifier.height(16.dp))
                                Spacer(Modifier.width(4.dp))
                                Text("Duyệt", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }
                        OutlinedTextField(
                            value = serverIp,
                            onValueChange = {
                                serverIp = it
                                val clean = it.trim().lowercase()
                                selectedPreset = serverPresets.firstOrNull { p -> p != "Tùy chỉnh" && p == clean } ?: "Tùy chỉnh"
                            },
                            placeholder = { Text("Nhập hoặc chọn Server IP / tên miền...") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }

                    OutlinedTextField(
                        value = domainName,
                        onValueChange = { domainName = it },
                        label = { Text("3. Domain Name") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )

                    OutlinedTextField(
                        value = ddnsUser,
                        onValueChange = { ddnsUser = it },
                        label = { Text("4. User") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )

                    PasswordOutlinedField(
                        value = ddnsPass,
                        onValueChange = { ddnsPass = it },
                        label = "5. Password"
                    )

                    OutlinedTextField(
                        value = timeAlive,
                        onValueChange = { timeAlive = it },
                        label = { Text("6. Time (Phút)") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }

            statusBanner?.let {
                Text(it, color = Color(0xFF15803D), fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
            }
            errorBanner?.let {
                Text(it, color = AppColors.DangerRed, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
            }

            Button(
                onClick = { saveDdns() },
                enabled = !isLoading && !isSaving,
                colors = ButtonDefaults.buttonColors(containerColor = AppColors.SuccessGreen),
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                if (isSaving) {
                    CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.height(18.dp))
                    Spacer(Modifier.width(8.dp))
                }
                Text(if (isSaving) "Đang lưu DDNS..." else "Lưu cấu hình DDNS", fontWeight = FontWeight.Bold)
            }
        }
    }
}
