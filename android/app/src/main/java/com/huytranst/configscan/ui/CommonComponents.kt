package com.huytranst.configscan.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.data.WarrantyResultItem
import com.huytranst.configscan.network.WarrantyService
import kotlinx.coroutines.launch

@Composable
fun PasswordOutlinedField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier
) {
    var visible by remember { mutableStateOf(false) }
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
        trailingIcon = {
            IconButton(onClick = { visible = !visible }) {
                Icon(
                    imageVector = if (visible) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                    contentDescription = "Hiện/ẩn mật khẩu"
                )
            }
        },
        modifier = modifier.fillMaxWidth()
    )
}

@Composable
fun WarrantyCheckPanel(
    initialSn: String,
    accentColor: Color = AppColors.PrimaryBlue
) {
    var snInput by remember { mutableStateOf(initialSn) }
    var isLoading by remember { mutableStateOf(false) }
    var results by remember { mutableStateOf<List<WarrantyResultItem>>(emptyList()) }
    var searchedOnce by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    fun runCheck() {
        val clean = snInput.trim()
        if (clean.isEmpty()) return
        scope.launch {
            isLoading = true
            searchedOnce = true
            results = WarrantyService.checkWarranty(clean)
            isLoading = false
        }
    }

    LaunchedEffect(initialSn) {
        if (initialSn.isNotBlank()) {
            snInput = initialSn
            runCheck()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        OutlinedTextField(
            value = snInput,
            onValueChange = { snInput = it },
            label = { Text("Số Serial (SN) thiết bị") },
            singleLine = true,
            modifier = Modifier.fillMaxWidth()
        )

        Button(
            onClick = { runCheck() },
            enabled = !isLoading && snInput.isNotBlank(),
            colors = ButtonDefaults.buttonColors(containerColor = accentColor),
            shape = RoundedCornerShape(10.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            if (isLoading) {
                CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.height(18.dp))
            } else {
                Text("Kiểm tra bảo hành (4 nhà phân phối)", fontWeight = FontWeight.Bold)
            }
        }

        if (searchedOnce && !isLoading && results.isEmpty()) {
            Text(
                "Không tìm thấy thông tin bảo hành cho SN \"$snInput\" trên DSS, KBT, Vinago, Dahua Global.",
                color = AppColors.TextSecondary,
                fontSize = 13.sp
            )
        }

        results.forEach { item ->
            Card(
                colors = CardDefaults.cardColors(containerColor = Color.White),
                shape = RoundedCornerShape(12.dp),
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Icon(
                            imageVector = if (item.isValid) Icons.Default.CheckCircle else Icons.Default.Close,
                            contentDescription = null,
                            tint = if (item.isValid) AppColors.SuccessGreen else AppColors.DangerRed
                        )
                        Text(item.supplier, fontWeight = FontWeight.Bold, fontSize = 14.sp, color = AppColors.TextPrimary)
                    }
                    if (item.productCode.isNotBlank()) Text("Mã SP: ${item.productCode}", fontSize = 13.sp)
                    if (item.productName.isNotBlank()) Text("Tên SP: ${item.productName}", fontSize = 13.sp)
                    Text("Serial: ${item.serialNumber}", fontSize = 13.sp)
                    if (item.exportDate.isNotBlank()) Text("Ngày xuất: ${item.exportDate}", fontSize = 12.sp, color = AppColors.TextSecondary)
                    if (item.warrantyMonths.isNotBlank()) Text("Thời hạn: ${item.warrantyMonths}", fontSize = 12.sp, color = AppColors.TextSecondary)
                    if (item.expireDate.isNotBlank()) Text("Hết hạn: ${item.expireDate}", fontSize = 12.sp, color = AppColors.TextSecondary)
                    item.remainingDays?.let {
                        Text(
                            if (it > 0) "Còn lại: $it ngày" else "Đã hết hạn bảo hành",
                            fontWeight = FontWeight.Bold,
                            fontSize = 13.sp,
                            color = if (it > 0) AppColors.SuccessGreen else AppColors.DangerRed
                        )
                    }
                    if (item.dealer.isNotBlank()) Text("Đại lý: ${item.dealer}", fontSize = 12.sp, color = AppColors.TextSecondary)
                }
            }
        }
        Spacer(modifier = Modifier.height(12.dp))
    }
}
