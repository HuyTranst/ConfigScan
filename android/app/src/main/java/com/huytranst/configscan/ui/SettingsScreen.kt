package com.huytranst.configscan.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Business
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Restore
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.data.InvoiceCompanySettings

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(vm: MainViewModel) {
    val focusManager = LocalFocusManager.current
    var username by remember { mutableStateOf(vm.defaultUsername) }
    var password by remember { mutableStateOf(vm.defaultPassword) }
    var companyName by remember { mutableStateOf(vm.companySettings.name) }
    var companyPhone by remember { mutableStateOf(vm.companySettings.phone) }
    var companySubtitle by remember { mutableStateOf(vm.companySettings.subtitle) }
    var banner by remember { mutableStateOf<String?>(null) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Cài Đặt", fontWeight = FontWeight.Bold, fontSize = 18.sp) },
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
                    Text("Mật khẩu mặc định thiết bị", fontWeight = FontWeight.Bold, color = AppColors.TextPrimary)
                    OutlinedTextField(
                        value = username,
                        onValueChange = { username = it },
                        label = { Text("Tên đăng nhập") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    PasswordOutlinedField(
                        value = password,
                        onValueChange = { password = it },
                        label = "Mật khẩu mặc định"
                    )
                    Button(
                        onClick = {
                            focusManager.clearFocus()
                            vm.saveDefaultCredentials(username, password)
                            banner = "Đã lưu mật khẩu mặc định đồng bộ cho ConfigTool & Imou Scan."
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Default.CheckCircle, null)
                        Text("  Lưu mật khẩu mặc định", fontWeight = FontWeight.Bold)
                    }
                }
            }

            banner?.let {
                Card(colors = CardDefaults.cardColors(containerColor = Color(0xFFDCFCE7)), shape = RoundedCornerShape(10.dp)) {
                    Text(it, color = Color(0xFF166534), fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(12.dp), fontSize = 13.sp)
                }
            }

            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Thông tin Công Ty (Hóa Đơn / Phiếu Thu)", fontWeight = FontWeight.Bold, color = AppColors.TextPrimary)
                    OutlinedTextField(
                        value = companyName,
                        onValueChange = { companyName = it },
                        label = { Text("Tên công ty") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = companyPhone,
                        onValueChange = { companyPhone = it },
                        label = { Text("SĐT / Hotline") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone),
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = companySubtitle,
                        onValueChange = { companySubtitle = it },
                        label = { Text("Mô tả / Slogan") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Button(
                        onClick = {
                            focusManager.clearFocus()
                            vm.saveCompany(InvoiceCompanySettings(companyName, companySubtitle, companyPhone))
                            banner = "Đã lưu thông tin công ty cho mục Hóa Đơn."
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF4F46E5)),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Default.Business, null)
                        Text("  Lưu thông tin công ty", fontWeight = FontWeight.Bold)
                    }
                }
            }

            vm.baoHanhUser?.let { user ->
                val expText = java.text.SimpleDateFormat("dd/MM/yyyy HH:mm", java.util.Locale.getDefault())
                    .format(java.util.Date(user.expiresAtMs))
                Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text("Tài khoản: ${user.tenNhanVien} (${if (user.isAdmin) "Admin" else "Nhân viên"})", fontWeight = FontWeight.Bold)
                        Text("Hết hạn phiên 30 ngày: $expText", fontSize = 12.sp, color = AppColors.TextSecondary)
                        OutlinedButton(onClick = { vm.logoutBaoHanh() }, modifier = Modifier.fillMaxWidth()) {
                            Text("Đăng xuất tài khoản", color = AppColors.DangerRed, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }

            OutlinedButton(
                onClick = {
                    username = "admin"
                    password = ""
                    vm.saveDefaultCredentials("admin", "")
                    banner = "Đã khôi phục tài khoản mặc định (admin / trống)."
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Icon(Icons.Default.Restore, null, tint = AppColors.DangerRed)
                Text("  Khôi phục mặc định (admin / trống)", color = AppColors.DangerRed)
            }
        }
    }
}
