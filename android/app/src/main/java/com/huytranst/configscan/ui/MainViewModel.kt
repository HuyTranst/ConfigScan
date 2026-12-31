package com.huytranst.configscan.ui

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.huytranst.configscan.data.CatalogProduct
import com.huytranst.configscan.data.DebtRecord
import com.huytranst.configscan.data.DeviceBrand
import com.huytranst.configscan.data.InvoiceCompanySettings
import com.huytranst.configscan.data.LANDevice
import com.huytranst.configscan.data.LocalInvoiceRecord
import com.huytranst.configscan.data.LocalStore
import com.huytranst.configscan.data.SavedCustomer
import com.huytranst.configscan.network.DhipClient
import kotlinx.coroutines.launch

enum class MainTab(val title: String) {
    CONFIG_TOOL("ConfigTool"),
    IMOU_SCAN("Imou Scan"),
    SET_DDNS("Set DDNS"),
    INVOICE("Hóa Đơn"),
    SETTINGS("Cài Đặt")
}

class MainViewModel(app: Application) : AndroidViewModel(app) {
    val store = LocalStore(app)

    var selectedTab by mutableStateOf(MainTab.CONFIG_TOOL)
    var baoHanhUser by mutableStateOf(store.loadBaoHanhUser())

    fun saveBaoHanhLogin(user: com.huytranst.configscan.network.BaoHanhUser) {
        baoHanhUser = user
        store.saveBaoHanhUser(user)
    }

    fun logoutBaoHanh() {
        baoHanhUser = null
        store.saveBaoHanhUser(null)
    }

    // Credentials đồng bộ
    var defaultUsername by mutableStateOf(store.defaultUsername)
    var defaultPassword by mutableStateOf(store.defaultPassword)
    var companySettings by mutableStateOf(store.company)

    // Thiết bị LAN
    val devices = mutableStateListOf<LANDevice>()
    var isScanning by mutableStateOf(false)
    var networkPrefix by mutableStateOf(DhipClient.currentLocalNetwork().prefix)

    // Cầu nối mở DDNS với IP từ ConfigTool hoặc Imou Scan
    var ddnsPendingIp by mutableStateOf<String?>(null)
    var ddnsPendingPort by mutableStateOf<Int?>(null)
    var ddnsPendingUser by mutableStateOf<String?>(null)
    var ddnsPendingPass by mutableStateOf<String?>(null)
    var ddnsTriggerCounter by mutableStateOf(0)

    // Hóa đơn / Kho SP / Khách hàng / Công nợ
    val invoices = mutableStateListOf<LocalInvoiceRecord>().apply { addAll(store.loadInvoices()) }
    val products = mutableStateListOf<CatalogProduct>().apply { addAll(store.loadProducts()) }
    val customers = mutableStateListOf<SavedCustomer>().apply { addAll(store.loadCustomers()) }
    val debts = mutableStateListOf<DebtRecord>().apply { addAll(store.loadDebts()) }

    fun scanLanDevices() {
        if (isScanning) return
        viewModelScope.launch {
            isScanning = true
            networkPrefix = DhipClient.currentLocalNetwork().prefix
            DhipClient.discoverDevices { dev ->
                viewModelScope.launch {
                    val idx = devices.indexOfFirst { it.ip == dev.ip && it.serialNo == dev.serialNo }
                    if (idx >= 0) {
                        val old = devices[idx]
                        devices[idx] = dev.copy(
                            isAuthenticated = old.isAuthenticated,
                            username = old.username,
                            password = old.password
                        )
                    } else {
                        devices.add(dev.copy(username = defaultUsername, password = defaultPassword))
                    }
                    recomputeConflicts()
                }
            }
            isScanning = false
        }
    }

    fun clearAndRescan() {
        devices.clear()
        scanLanDevices()
    }

    fun addManualDevice(ip: String, port: Int, user: String, pass: String) {
        val cleanIp = ip.trim()
        if (cleanIp.isEmpty()) return
        val probed = LANDevice(
            id = "${cleanIp}_manual",
            brand = DeviceBrand.DAHUA,
            ip = cleanIp,
            httpPort = port,
            username = user.ifBlank { defaultUsername },
            password = pass.ifBlank { defaultPassword }
        )
        devices.add(0, probed)
    }

    fun updateDevice(updated: LANDevice) {
        val idx = devices.indexOfFirst { it.id == updated.id }
        if (idx >= 0) devices[idx] = updated
    }

    private fun recomputeConflicts() {
        val counts = devices.groupingBy { it.ip }.eachCount()
        for (i in devices.indices) {
            devices[i] = devices[i].copy(ipConflict = (counts[devices[i].ip] ?: 0) > 1)
        }
    }

    fun openDdnsWithDevice(ip: String, port: Int = 80, user: String = defaultUsername, pass: String = defaultPassword) {
        ddnsPendingIp = ip
        ddnsPendingPort = port
        ddnsPendingUser = user.ifBlank { "admin" }
        ddnsPendingPass = pass
        ddnsTriggerCounter++
        selectedTab = MainTab.SET_DDNS
    }

    fun saveDefaultCredentials(username: String, password: String) {
        defaultUsername = username.ifBlank { "admin" }
        defaultPassword = password
        store.defaultUsername = defaultUsername
        store.defaultPassword = defaultPassword
    }

    fun saveCompany(settings: InvoiceCompanySettings) {
        companySettings = settings
        store.company = settings
    }

    fun upsertInvoice(record: LocalInvoiceRecord) {
        val idx = invoices.indexOfFirst { it.id == record.id }
        if (idx >= 0) invoices[idx] = record else invoices.add(0, record)
        store.saveInvoices(invoices.toList())
        saveCustomerDirect(record.customerName, record.customerPhone, record.customerAddress, record.jobTitle)
    }

    fun deleteInvoice(id: String) {
        invoices.removeAll { it.id == id }
        store.saveInvoices(invoices.toList())
    }

    fun saveCustomerDirect(name: String, phone: String, address: String, jobTitle: String) {
        val cName = name.trim()
        val cPhone = phone.trim()
        val cAddr = address.trim()
        val cJob = jobTitle.trim()
        if (cName.isEmpty() && cPhone.isEmpty()) return
        val idx = customers.indexOfFirst {
            (cPhone.isNotEmpty() && it.phone == cPhone) || (cName.isNotEmpty() && it.name.equals(cName, ignoreCase = true))
        }
        if (idx >= 0) {
            val old = customers[idx]
            customers[idx] = old.copy(
                name = cName.ifEmpty { old.name },
                phone = cPhone.ifEmpty { old.phone },
                address = cAddr.ifEmpty { old.address },
                lastJobTitle = cJob.ifEmpty { old.lastJobTitle },
                updatedAtMs = System.currentTimeMillis()
            )
        } else {
            customers.add(0, SavedCustomer(name = cName.ifEmpty { "Khách lẻ" }, phone = cPhone, address = cAddr, lastJobTitle = cJob))
        }
        store.saveCustomers(customers.toList())
    }

    fun upsertProduct(p: CatalogProduct) {
        val idx = products.indexOfFirst { it.id == p.id }
        if (idx >= 0) products[idx] = p else products.add(0, p)
        store.saveProducts(products.toList())
    }

    fun deleteProduct(id: String) {
        products.removeAll { it.id == id }
        store.saveProducts(products.toList())
    }

    fun upsertDebt(d: DebtRecord) {
        val idx = debts.indexOfFirst { it.id == d.id }
        if (idx >= 0) debts[idx] = d else debts.add(0, d)
        store.saveDebts(debts.toList())
    }

    fun deleteDebt(id: String) {
        debts.removeAll { it.id == id }
        store.saveDebts(debts.toList())
    }

    fun toggleDebtPaid(id: String) {
        val idx = debts.indexOfFirst { it.id == id }
        if (idx >= 0) {
            debts[idx] = debts[idx].copy(isPaid = !debts[idx].isPaid)
            store.saveDebts(debts.toList())
        }
    }
}
