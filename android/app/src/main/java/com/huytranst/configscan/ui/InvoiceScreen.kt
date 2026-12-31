package com.huytranst.configscan.ui

import android.graphics.Bitmap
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
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.ArrowUpward
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.PersonAdd
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.huytranst.configscan.data.CatalogProduct
import com.huytranst.configscan.data.DebtRecord
import com.huytranst.configscan.data.InvoiceDocumentType
import com.huytranst.configscan.data.InvoiceFormatters
import com.huytranst.configscan.data.LocalInvoiceItem
import com.huytranst.configscan.data.LocalInvoiceRecord
import java.util.Collections

private enum class InvoiceSection(val label: String) {
    INVOICES("Hóa Đơn / Báo Giá"),
    DEBTS("Công Nợ"),
    INSTALL_SEARCH("Lắp Đặt/Tìm Kiếm")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InvoiceScreen(vm: MainViewModel) {
    var section by remember { mutableStateOf(InvoiceSection.INVOICES) }
    var searchText by remember { mutableStateOf("") }
    var editingInvoice by remember { mutableStateOf<LocalInvoiceRecord?>(null) }
    var previewInvoice by remember { mutableStateOf<LocalInvoiceRecord?>(null) }
    var showCatalog by remember { mutableStateOf(false) }

    // Công nợ
    var debtSearch by remember { mutableStateOf("") }
    var debtFilter by remember { mutableStateOf(0) } // 0: Tất cả, 1: Còn nợ, 2: Hết nợ
    var editingDebt by remember { mutableStateOf<DebtRecord?>(null) }
    var pendingToggleDebt by remember { mutableStateOf<DebtRecord?>(null) }

    if (editingInvoice != null) {
        InvoiceEditorScreen(
            vm = vm,
            initial = editingInvoice!!,
            onDismiss = { editingInvoice = null },
            onSave = { saved ->
                vm.upsertInvoice(saved)
                editingInvoice = null
            },
            onSaveAndExport = { saved ->
                vm.upsertInvoice(saved)
                editingInvoice = null
                previewInvoice = saved
            }
        )
        return
    }

    if (showCatalog) {
        ProductCatalogScreen(vm = vm, onDismiss = { showCatalog = false })
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(section.label, fontWeight = FontWeight.Bold, fontSize = 18.sp) },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            SingleChoiceSegmentedButtonRow(
                modifier = Modifier.fillMaxWidth().background(Color.White).padding(horizontal = 12.dp, vertical = 8.dp)
            ) {
                InvoiceSection.entries.forEachIndexed { idx, item ->
                    SegmentedButton(
                        selected = section == item,
                        onClick = { section = item },
                        shape = SegmentedButtonDefaults.itemShape(index = idx, count = InvoiceSection.entries.size)
                    ) { Text(item.label, fontSize = 12.sp) }
                }
            }

            if (section == InvoiceSection.INVOICES) {
                Column(modifier = Modifier.background(Color.White).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = searchText,
                        onValueChange = { searchText = it },
                        placeholder = { Text("Tìm tên khách, SĐT, công việc...") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(
                            onClick = { editingInvoice = LocalInvoiceRecord() },
                            colors = ButtonDefaults.buttonColors(containerColor = AppColors.PrimaryBlue),
                            modifier = Modifier.weight(1f)
                        ) {
                            Icon(Icons.Default.Add, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(4.dp))
                            Text("Tạo hóa đơn mới", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        OutlinedButton(onClick = { showCatalog = true }) {
                            Icon(Icons.Default.Inventory2, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(4.dp))
                            Text("Kho SP (${vm.products.size})", fontSize = 12.sp)
                        }
                    }
                }

                val filtered = vm.invoices.filter { inv ->
                    val q = searchText.trim().lowercase()
                    q.isEmpty() || inv.customerName.lowercase().contains(q) ||
                        inv.customerPhone.lowercase().contains(q) || inv.jobTitle.lowercase().contains(q)
                }

                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    items(filtered, key = { it.id }) { inv ->
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        inv.documentType.label,
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                        modifier = Modifier
                                            .background(AppColors.NavyDark, RoundedCornerShape(6.dp))
                                            .padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                    Spacer(Modifier.width(8.dp))
                                    Text(inv.customerName.ifBlank { "Khách lẻ" }, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                                    Text("${InvoiceFormatters.formatCurrency(inv.totalAmount)} đ", fontWeight = FontWeight.Bold, color = AppColors.DangerRed)
                                }
                                if (inv.customerPhone.isNotBlank()) Text("SĐT: ${inv.customerPhone}", fontSize = 12.sp, color = AppColors.TextSecondary)
                                if (inv.customerAddress.isNotBlank()) Text("Đ/c: ${inv.customerAddress}", fontSize = 12.sp, color = AppColors.TextSecondary)
                                Text(inv.jobTitle.ifBlank { "Lắp đặt Camera" }, fontSize = 12.sp, color = AppColors.TextSecondary)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text("Ngày: ${InvoiceFormatters.formatDateShort(inv.dateMs)}", fontSize = 11.sp, color = AppColors.TextSecondary, modifier = Modifier.weight(1f))
                                    OutlinedButton(onClick = { previewInvoice = inv }) { Text("Xuất ảnh", fontSize = 11.sp) }
                                    Button(onClick = { editingInvoice = inv }) { Text("Sửa", fontSize = 11.sp) }
                                    IconButton(onClick = { vm.deleteInvoice(inv.id) }) {
                                        Icon(Icons.Default.Delete, "Xóa", tint = AppColors.DangerRed)
                                    }
                                }
                            }
                        }
                    }
                }
            } else if (section == InvoiceSection.DEBTS) {
                val totalUnpaid = vm.debts.filter { !it.isPaid }.sumOf { it.debtAmount }
                Column(modifier = Modifier.background(Color.White).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text("Tổng tiền còn nợ", fontSize = 12.sp, color = AppColors.TextSecondary)
                            Text("${InvoiceFormatters.formatCurrency(totalUnpaid)} đ", fontSize = 19.sp, fontWeight = FontWeight.Bold, color = AppColors.DangerRed)
                        }
                        Button(
                            onClick = { editingDebt = DebtRecord() },
                            colors = ButtonDefaults.buttonColors(containerColor = AppColors.DangerRed)
                        ) {
                            Icon(Icons.Default.Add, null, modifier = Modifier.size(16.dp))
                            Text(" Thêm công nợ", fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    OutlinedTextField(
                        value = debtSearch,
                        onValueChange = { debtSearch = it },
                        placeholder = { Text("Tìm tên khách, SĐT công nợ...") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf("Tất cả", "Còn nợ", "Hết nợ").forEachIndexed { idx, label ->
                            FilterChip(selected = debtFilter == idx, onClick = { debtFilter = idx }, label = { Text(label, fontSize = 12.sp) })
                        }
                    }
                }

                val filteredDebts = vm.debts.filter { d ->
                    val statusOk = when (debtFilter) {
                        1 -> !d.isPaid
                        2 -> d.isPaid
                        else -> true
                    }
                    val q = debtSearch.trim().lowercase()
                    val searchOk = q.isEmpty() || d.customerName.lowercase().contains(q) || d.customerPhone.lowercase().contains(q)
                    statusOk && searchOk
                }

                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    items(filteredDebts, key = { it.id }) { debt ->
                        Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                            Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(debt.customerName.ifBlank { "Khách lẻ" }, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                                        Text(
                                            if (debt.isPaid) "Trạng thái: Đã hết nợ" else "Trạng thái: Đang còn nợ",
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (debt.isPaid) Color(0xFF15803D) else AppColors.DangerRed
                                        )
                                    }
                                    Column(horizontalAlignment = Alignment.End) {
                                        // Nút gạt ngược: Phải (bật) = Còn nợ (!isPaid), Trái = Hết nợ
                                        Switch(
                                            checked = !debt.isPaid,
                                            onCheckedChange = { pendingToggleDebt = debt },
                                            colors = SwitchDefaults.colors(checkedThumbColor = Color.White, checkedTrackColor = AppColors.DangerRed)
                                        )
                                        Text("← Hết nợ | Còn nợ →", fontSize = 10.sp, color = AppColors.TextSecondary)
                                    }
                                }
                                Text("Ngày: ${InvoiceFormatters.formatDateShort(debt.dateMs)} • SĐT: ${debt.customerPhone.ifBlank { "—" }}", fontSize = 12.sp, color = AppColors.TextSecondary)
                                if (debt.customerAddress.isNotBlank()) Text("Đ/c: ${debt.customerAddress}", fontSize = 12.sp, color = AppColors.TextSecondary)
                                if (debt.descriptionText.isNotBlank()) Text(debt.descriptionText, fontSize = 12.sp)
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("${InvoiceFormatters.formatCurrency(debt.debtAmount)} đ", fontWeight = FontWeight.Bold, color = if (debt.isPaid) Color(0xFF15803D) else AppColors.DangerRed, modifier = Modifier.weight(1f))
                                    OutlinedButton(onClick = { editingDebt = debt }) { Text("Sửa", fontSize = 11.sp) }
                                    IconButton(onClick = { vm.deleteDebt(debt.id) }) {
                                        Icon(Icons.Default.Delete, "Xóa", tint = AppColors.DangerRed)
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                InstallationSearchView(vm = vm) { rec ->
                    editingInvoice = LocalInvoiceRecord(
                        customerName = rec.tenKhachHang,
                        customerPhone = rec.soDienThoai,
                        customerAddress = rec.diaChi,
                        jobTitle = rec.congViec
                    )
                }
            }
        }
    }

    pendingToggleDebt?.let { target ->
        val next = if (target.isPaid) "Còn nợ" else "Hết nợ"
        AlertDialog(
            onDismissRequest = { pendingToggleDebt = null },
            title = { Text("Xác nhận đổi trạng thái công nợ") },
            text = { Text("Chuyển công nợ của \"${target.customerName.ifBlank { "Khách lẻ" }}\" (${InvoiceFormatters.formatCurrency(target.debtAmount)} đ) sang \"$next\"?") },
            confirmButton = {
                TextButton(onClick = {
                    vm.toggleDebtPaid(target.id)
                    pendingToggleDebt = null
                }) { Text("Xác nhận") }
            },
            dismissButton = { TextButton(onClick = { pendingToggleDebt = null }) { Text("Hủy") } }
        )
    }

    editingDebt?.let { d ->
        DebtEditorDialog(
            vm = vm,
            initial = d,
            onDismiss = { editingDebt = null },
            onSave = { saved ->
                vm.upsertDebt(saved)
                editingDebt = null
            }
        )
    }

    previewInvoice?.let { rec ->
        InvoicePreviewDialog(record = rec, vm = vm, onDismiss = { previewInvoice = null })
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun InvoiceEditorScreen(
    vm: MainViewModel,
    initial: LocalInvoiceRecord,
    onDismiss: () -> Unit,
    onSave: (LocalInvoiceRecord) -> Unit,
    onSaveAndExport: (LocalInvoiceRecord) -> Unit
) {
    var docType by remember { mutableStateOf(initial.documentType) }
    var custName by remember { mutableStateOf(initial.customerName) }
    var custPhone by remember { mutableStateOf(initial.customerPhone) }
    var custAddress by remember { mutableStateOf(initial.customerAddress) }
    var jobTitle by remember { mutableStateOf(initial.jobTitle) }
    var notes by remember { mutableStateOf(initial.notes) }
    val items = remember { mutableStateListOf<LocalInvoiceItem>().apply { addAll(initial.items) } }
    var custSavedMsg by remember { mutableStateOf<String?>(null) }
    var showProductPicker by remember { mutableStateOf(false) }

    fun buildRecord() = initial.copy(
        documentType = docType,
        customerName = custName,
        customerPhone = custPhone,
        customerAddress = custAddress,
        jobTitle = jobTitle,
        items = items.toList(),
        notes = notes
    )

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(docType.label, fontWeight = FontWeight.Bold) },
                navigationIcon = { TextButton(onClick = onDismiss) { Text("Đóng") } },
                actions = { TextButton(onClick = { onSave(buildRecord()) }) { Text("Lưu", fontWeight = FontWeight.Bold) } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).verticalScroll(rememberScrollState()).padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                InvoiceDocumentType.entries.forEachIndexed { idx, t ->
                    SegmentedButton(
                        selected = docType == t,
                        onClick = { docType = t },
                        shape = SegmentedButtonDefaults.itemShape(index = idx, count = InvoiceDocumentType.entries.size)
                    ) { Text(t.label, fontSize = 12.sp) }
                }
            }

            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Thông tin khách hàng", fontWeight = FontWeight.Bold)
                    if (vm.customers.isNotEmpty()) {
                        Text("Chọn nhanh khách cũ đã lưu:", fontSize = 11.sp, color = AppColors.TextSecondary)
                        Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            vm.customers.forEach { c ->
                                val isSel = custName.equals(c.name, ignoreCase = true)
                                Column(
                                    modifier = Modifier
                                        .background(if (isSel) AppColors.PrimaryBlue else AppColors.Background, RoundedCornerShape(8.dp))
                                        .clickable {
                                            custName = c.name
                                            custPhone = c.phone
                                            if (c.address.isNotBlank()) custAddress = c.address
                                            if (jobTitle.isBlank()) jobTitle = c.lastJobTitle
                                        }
                                        .padding(horizontal = 10.dp, vertical = 6.dp)
                                ) {
                                    Text(c.name, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = if (isSel) Color.White else AppColors.TextPrimary)
                                    if (c.phone.isNotBlank()) Text(c.phone, fontSize = 10.sp, color = if (isSel) Color.White.copy(alpha = 0.85f) else AppColors.TextSecondary)
                                }
                            }
                        }
                    }
                    OutlinedTextField(value = custName, onValueChange = { custName = it }, label = { Text("Tên khách hàng") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    OutlinedTextField(value = custPhone, onValueChange = { custPhone = it }, label = { Text("Số điện thoại") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone), modifier = Modifier.fillMaxWidth())
                    OutlinedTextField(value = custAddress, onValueChange = { custAddress = it }, label = { Text("Địa chỉ khách hàng") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    OutlinedTextField(value = jobTitle, onValueChange = { jobTitle = it }, label = { Text("Nội dung công việc") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    OutlinedButton(
                        onClick = {
                            vm.saveCustomerDirect(custName, custPhone, custAddress, jobTitle)
                            custSavedMsg = "Đã lưu thông tin khách hàng vào danh bạ!"
                        },
                        enabled = custName.isNotBlank() || custPhone.isNotBlank(),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Default.PersonAdd, null, modifier = Modifier.size(16.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Lưu thông tin khách", fontWeight = FontWeight.Bold)
                    }
                    custSavedMsg?.let { Text(it, fontSize = 12.sp, color = Color(0xFF15803D), fontWeight = FontWeight.SemiBold) }
                }
            }

            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = { showProductPicker = true }, modifier = Modifier.weight(1f)) {
                            Text("Chọn từ Kho (${vm.products.size})", fontSize = 12.sp)
                        }
                        OutlinedButton(onClick = { items.add(LocalInvoiceItem(name = "Hạng mục mới")) }, modifier = Modifier.weight(1f)) {
                            Text("+ Tự nhập", fontSize = 12.sp)
                        }
                    }

                    items.forEachIndexed { idx, item ->
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(AppColors.Background, RoundedCornerShape(8.dp))
                                .padding(10.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("#${idx + 1}", fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                                if (idx > 0) {
                                    IconButton(onClick = { Collections.swap(items, idx, idx - 1) }, modifier = Modifier.size(28.dp)) {
                                        Icon(Icons.Default.ArrowUpward, null, modifier = Modifier.size(16.dp))
                                    }
                                }
                                if (idx < items.size - 1) {
                                    IconButton(onClick = { Collections.swap(items, idx, idx + 1) }, modifier = Modifier.size(28.dp)) {
                                        Icon(Icons.Default.ArrowDownward, null, modifier = Modifier.size(16.dp))
                                    }
                                }
                                IconButton(onClick = { items.removeAt(idx) }, modifier = Modifier.size(28.dp)) {
                                    Icon(Icons.Default.Delete, null, tint = AppColors.DangerRed, modifier = Modifier.size(16.dp))
                                }
                            }
                            OutlinedTextField(
                                value = item.name,
                                onValueChange = { items[idx] = item.copy(name = it) },
                                label = { Text("Tên hạng mục") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth()
                            )
                            OutlinedTextField(
                                value = item.descriptionText,
                                onValueChange = { items[idx] = item.copy(descriptionText = it) },
                                label = { Text("Mô tả") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth()
                            )
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                OutlinedTextField(
                                    value = item.quantity.toString(),
                                    onValueChange = { items[idx] = item.copy(quantity = it.toIntOrNull() ?: 1) },
                                    label = { Text("SL") },
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    modifier = Modifier.weight(1f)
                                )
                                OutlinedTextField(
                                    value = item.unit,
                                    onValueChange = { items[idx] = item.copy(unit = it) },
                                    label = { Text("ĐVT") },
                                    modifier = Modifier.weight(1f)
                                )
                                OutlinedTextField(
                                    value = if (item.price > 0) item.price.toLong().toString() else "",
                                    onValueChange = { items[idx] = item.copy(price = it.toDoubleOrNull() ?: 0.0) },
                                    label = { Text("Đơn giá") },
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                                    modifier = Modifier.weight(1.5f)
                                )
                            }
                        }
                    }
                }
            }

            Card(colors = CardDefaults.cardColors(containerColor = Color.White), shape = RoundedCornerShape(12.dp)) {
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Ghi chú cuối phiếu", fontWeight = FontWeight.Bold)
                    OutlinedTextField(
                        value = notes,
                        onValueChange = { notes = it },
                        minLines = 3,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }

            Button(
                onClick = { onSaveAndExport(buildRecord()) },
                colors = ButtonDefaults.buttonColors(containerColor = AppColors.NavyDark),
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Lưu & Xuất Hình Ảnh", fontWeight = FontWeight.Bold)
            }
        }
    }

    if (showProductPicker) {
        var q by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { showProductPicker = false },
            title = { Text("Chọn từ Kho (${vm.products.size})") },
            text = {
                Column(modifier = Modifier.height(380.dp)) {
                    OutlinedTextField(value = q, onValueChange = { q = it }, placeholder = { Text("Tìm sản phẩm...") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    Spacer(Modifier.height(8.dp))
                    LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        val list = vm.products.filter { q.isBlank() || it.name.contains(q, true) || it.descriptionText.contains(q, true) }
                        items(list, key = { it.id }) { p ->
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(AppColors.Background, RoundedCornerShape(8.dp))
                                    .clickable {
                                        items.add(LocalInvoiceItem(name = p.name, descriptionText = p.descriptionText, unit = p.unit, quantity = 1, price = p.price))
                                        showProductPicker = false
                                    }
                                    .padding(8.dp)
                            ) {
                                Text(p.name, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                Text("${InvoiceFormatters.formatCurrency(p.price)} đ / ${p.unit}", fontSize = 12.sp, color = AppColors.PrimaryBlue)
                            }
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { showProductPicker = false }) { Text("Đóng") } }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ProductCatalogScreen(vm: MainViewModel, onDismiss: () -> Unit) {
    var query by remember { mutableStateOf("") }
    var editingProd by remember { mutableStateOf<CatalogProduct?>(null) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Kho Sản Phẩm (${vm.products.size})", fontWeight = FontWeight.Bold) },
                navigationIcon = { TextButton(onClick = onDismiss) { Text("Đóng") } },
                actions = {
                    IconButton(onClick = { editingProd = CatalogProduct(name = "", descriptionText = "", unit = "Cái", price = 0.0) }) {
                        Icon(Icons.Default.Add, "Thêm SP")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.White)
            )
        },
        containerColor = AppColors.Background
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(value = query, onValueChange = { query = it }, placeholder = { Text("Tìm sản phẩm...") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val filtered = vm.products.filter { query.isBlank() || it.name.contains(query, true) || it.descriptionText.contains(query, true) }
                items(filtered, key = { it.id }) { p ->
                    Card(
                        colors = CardDefaults.cardColors(containerColor = Color.White),
                        modifier = Modifier.fillMaxWidth().clickable { editingProd = p }
                    ) {
                        Row(modifier = Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(p.name, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                if (p.descriptionText.isNotBlank()) Text(p.descriptionText, fontSize = 12.sp, color = AppColors.TextSecondary)
                                Text("${InvoiceFormatters.formatCurrency(p.price)} đ / ${p.unit}", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.PrimaryBlue)
                            }
                            IconButton(onClick = { vm.deleteProduct(p.id) }) {
                                Icon(Icons.Default.Delete, "Xóa", tint = AppColors.DangerRed)
                            }
                        }
                    }
                }
            }
        }
    }

    editingProd?.let { prod ->
        var name by remember { mutableStateOf(prod.name) }
        var desc by remember { mutableStateOf(prod.descriptionText) }
        var unit by remember { mutableStateOf(prod.unit.ifBlank { "Cái" }) }
        var priceText by remember { mutableStateOf(if (prod.price > 0) prod.price.toLong().toString() else "") }
        val unitPresets = listOf("Con", "Cái", "Mét", "Bộ", "Hộp", "Cuộn", "Gói", "Chiếc", "Lần")

        AlertDialog(
            onDismissRequest = { editingProd = null },
            title = { Text(if (prod.name.isBlank()) "Thêm sản phẩm mới" else "Chỉnh sửa sản phẩm", fontWeight = FontWeight.Bold) },
            text = {
                Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Tên sản phẩm / Hạng mục", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.NavyDark)
                    OutlinedTextField(value = name, onValueChange = { name = it }, placeholder = { Text("VD: Camera Imou...") }, singleLine = true)
                    Text("Mô tả chi tiết", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.NavyDark)
                    OutlinedTextField(value = desc, onValueChange = { desc = it }, placeholder = { Text("Thông số...") })
                    Text("Chọn nhanh đơn vị tính", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.NavyDark)
                    Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        unitPresets.forEach { preset ->
                            FilterChip(selected = unit.equals(preset, true), onClick = { unit = preset }, label = { Text(preset, fontSize = 12.sp) })
                        }
                    }
                    OutlinedTextField(value = unit, onValueChange = { unit = it }, label = { Text("Hoặc tự sửa đơn vị") }, singleLine = true)
                    Text("Đơn giá bán (VNĐ)", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = AppColors.NavyDark)
                    OutlinedTextField(value = priceText, onValueChange = { priceText = it }, label = { Text("Giá tiền") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                }
            },
            confirmButton = {
                Button(onClick = {
                    vm.upsertProduct(
                        prod.copy(
                            name = name.trim().ifBlank { "Sản phẩm mới" },
                            descriptionText = desc.trim(),
                            unit = unit.trim().ifBlank { "Cái" },
                            price = priceText.toDoubleOrNull() ?: 0.0
                        )
                    )
                    editingProd = null
                }) { Text("Lưu") }
            },
            dismissButton = { TextButton(onClick = { editingProd = null }) { Text("Hủy") } }
        )
    }
}

@Composable
private fun DebtEditorDialog(
    vm: MainViewModel,
    initial: DebtRecord,
    onDismiss: () -> Unit,
    onSave: (DebtRecord) -> Unit
) {
    var name by remember { mutableStateOf(initial.customerName) }
    var phone by remember { mutableStateOf(initial.customerPhone) }
    var address by remember { mutableStateOf(initial.customerAddress) }
    var desc by remember { mutableStateOf(initial.descriptionText) }
    var amountText by remember { mutableStateOf(if (initial.debtAmount > 0) initial.debtAmount.toLong().toString() else "") }
    var isPaid by remember { mutableStateOf(initial.isPaid) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Ghi chú Công Nợ", fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("Tên khách hàng") }, singleLine = true)
                OutlinedTextField(value = phone, onValueChange = { phone = it }, label = { Text("Số điện thoại") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Phone), singleLine = true)
                OutlinedTextField(value = address, onValueChange = { address = it }, label = { Text("Địa chỉ khách hàng") }, singleLine = true)
                OutlinedTextField(value = desc, onValueChange = { desc = it }, label = { Text("Mô tả nội dung nợ") })
                OutlinedTextField(value = amountText, onValueChange = { amountText = it }, label = { Text("Số tiền nợ (VNĐ)") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), singleLine = true)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Trạng thái: ${if (isPaid) "Hết nợ" else "Còn nợ"}", modifier = Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    Switch(checked = !isPaid, onCheckedChange = { isPaid = !it })
                }
            }
        },
        confirmButton = {
            Button(onClick = {
                onSave(
                    initial.copy(
                        customerName = name,
                        customerPhone = phone,
                        customerAddress = address,
                        descriptionText = desc,
                        debtAmount = amountText.toDoubleOrNull() ?: 0.0,
                        isPaid = isPaid
                    )
                )
            }) { Text("Lưu") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Hủy") } }
    )
}

@Composable
private fun InvoicePreviewDialog(record: LocalInvoiceRecord, vm: MainViewModel, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val bmp: Bitmap = remember(record, vm.companySettings) {
        InvoiceBitmapRenderer.render(record, vm.companySettings)
    }
    var savedBanner by remember { mutableStateOf<String?>(null) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Xem trước ${record.documentType.label}", fontWeight = FontWeight.Bold) },
        text = {
            Column(modifier = Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Image(bitmap = bmp.asImageBitmap(), contentDescription = "Phiếu", modifier = Modifier.fillMaxWidth())
                savedBanner?.let { Text(it, color = Color(0xFF15803D), fontWeight = FontWeight.Bold, fontSize = 12.sp) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { InvoiceBitmapRenderer.shareBitmap(context, bmp, record.documentType.label) }, modifier = Modifier.weight(1f)) {
                        Icon(Icons.Default.Share, null, modifier = Modifier.size(16.dp))
                        Text(" Chia sẻ", fontSize = 12.sp)
                    }
                    Button(
                        onClick = {
                            val ok = InvoiceBitmapRenderer.saveToGallery(context, bmp)
                            savedBanner = if (ok) "Đã lưu ảnh vào Thư viện Ảnh!" else "Không thể lưu ảnh."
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
        confirmButton = { TextButton(onClick = onDismiss) { Text("Đóng") } }
    )
}
