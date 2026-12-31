package com.huytranst.configscan.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.network.BaoHanhApiService
import kotlinx.coroutines.launch

@Composable
fun LoginScreen(vm: MainViewModel) {
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var isLoading by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(AppColors.Background)
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Spacer(Modifier.height(28.dp))

        Box(
            modifier = Modifier.size(88.dp).background(AppColors.PrimaryBlue.copy(alpha = 0.12f), CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Default.VerifiedUser, null, tint = AppColors.PrimaryBlue, modifier = Modifier.size(44.dp))
        }

        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("QUỐC HUY CAMERA", fontSize = 22.sp, fontWeight = FontWeight.ExtraBold, color = AppColors.NavyDark)
            Text("Đăng nhập hệ thống ConfigScan & Bảo Hành", fontSize = 13.sp, color = AppColors.TextSecondary)
        }

        Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(16.dp)) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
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
                    label = "Mật khẩu"
                )
                errorMsg?.let {
                    Text(it, color = AppColors.DangerRed, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                }
                Button(
                    onClick = {
                        focusManager.clearFocus()
                        val u = username.trim()
                        val p = password.trim()
                        if (u.isEmpty() || p.isEmpty()) {
                            errorMsg = "Vui lòng nhập đầy đủ tên đăng nhập và mật khẩu."
                            return@Button
                        }
                        scope.launch {
                            isLoading = true
                            errorMsg = null
                            try {
                                val user = BaoHanhApiService.login(u, p)
                                vm.saveBaoHanhLogin(user)
                            } catch (e: Exception) {
                                errorMsg = e.message ?: "Đăng nhập thất bại."
                            } finally {
                                isLoading = false
                            }
                        }
                    },
                    enabled = !isLoading,
                    colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    if (isLoading) {
                        CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                    }
                    Text(if (isLoading) "Đang đăng nhập..." else "Đăng nhập (Lưu 30 ngày)", fontWeight = FontWeight.Bold)
                }
            }
        }

        Text(
            "Phiên đăng nhập sẽ được giữ tự động trong 30 ngày. Sau 30 ngày bạn cần đăng nhập lại để tiếp tục sử dụng.",
            fontSize = 12.sp,
            color = AppColors.TextSecondary,
            textAlign = TextAlign.Center
        )
    }
}
