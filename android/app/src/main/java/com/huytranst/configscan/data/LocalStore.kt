package com.huytranst.configscan.data

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

class LocalStore(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences("ConfigScanPrefs", Context.MODE_PRIVATE)

    var defaultUsername: String
        get() = prefs.getString("defaultUsername", "admin") ?: "admin"
        set(value) = prefs.edit().putString("defaultUsername", value).apply()

    var defaultPassword: String
        get() = prefs.getString("defaultPassword", "") ?: ""
        set(value) = prefs.edit().putString("defaultPassword", value).apply()

    fun loadBaoHanhUser(): com.huytranst.configscan.network.BaoHanhUser? {
        val raw = prefs.getString("bao_hanh_user_v1", null) ?: return null
        return try {
            val o = JSONObject(raw)
            val user = com.huytranst.configscan.network.BaoHanhUser(
                username = o.optString("username"),
                tenNhanVien = o.optString("tenNhanVien"),
                role = o.optString("role", "user"),
                loginTimestampMs = o.optLong("loginTimestampMs", 0L)
            )
            if (user.username.isBlank() || user.isExpired) {
                prefs.edit().remove("bao_hanh_user_v1").apply()
                null
            } else user
        } catch (_: Exception) {
            null
        }
    }

    fun saveBaoHanhUser(user: com.huytranst.configscan.network.BaoHanhUser?) {
        if (user == null) {
            prefs.edit().remove("bao_hanh_user_v1").apply()
        } else {
            val o = JSONObject().apply {
                put("username", user.username)
                put("tenNhanVien", user.tenNhanVien)
                put("role", user.role)
                put("loginTimestampMs", user.loginTimestampMs)
            }
            prefs.edit().putString("bao_hanh_user_v1", o.toString()).apply()
        }
    }

    var company: InvoiceCompanySettings
        get() = InvoiceCompanySettings(
            name = prefs.getString("companyName", "QUỐC HUY CAMERA") ?: "QUỐC HUY CAMERA",
            subtitle = prefs.getString("companySubtitle", "Chuyên Lắp Đặt Camera & Hệ Thống Mạng")
                ?: "Chuyên Lắp Đặt Camera & Hệ Thống Mạng",
            phone = prefs.getString("companyPhone", "0909080119") ?: "0909080119"
        )
        set(value) {
            prefs.edit()
                .putString("companyName", value.name)
                .putString("companySubtitle", value.subtitle)
                .putString("companyPhone", value.phone)
                .apply()
        }

    fun loadProducts(): List<CatalogProduct> {
        val raw = prefs.getString("products_v2", null) ?: return DefaultCatalogProducts.list
        return try {
            val arr = JSONArray(raw)
            val list = (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                CatalogProduct(
                    id = o.optString("id"),
                    name = o.optString("name"),
                    descriptionText = o.optString("descriptionText"),
                    unit = o.optString("unit", "Cái"),
                    price = o.optDouble("price", 0.0)
                )
            }
            list.ifEmpty { DefaultCatalogProducts.list }
        } catch (_: Exception) {
            DefaultCatalogProducts.list
        }
    }

    fun saveProducts(list: List<CatalogProduct>) {
        val arr = JSONArray()
        list.forEach { p ->
            arr.put(JSONObject().apply {
                put("id", p.id)
                put("name", p.name)
                put("descriptionText", p.descriptionText)
                put("unit", p.unit)
                put("price", p.price)
            })
        }
        prefs.edit().putString("products_v2", arr.toString()).apply()
    }

    fun loadInvoices(): List<LocalInvoiceRecord> {
        val raw = prefs.getString("invoices_v1", null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val itemsArr = o.optJSONArray("items") ?: JSONArray()
                val items = (0 until itemsArr.length()).map { j ->
                    val it = itemsArr.getJSONObject(j)
                    LocalInvoiceItem(
                        id = it.optString("id"),
                        name = it.optString("name"),
                        descriptionText = it.optString("descriptionText"),
                        unit = it.optString("unit", "Cái"),
                        quantity = it.optInt("quantity", 1),
                        price = it.optDouble("price", 0.0)
                    )
                }
                val typeName = o.optString("documentType", InvoiceDocumentType.RECEIPT.name)
                val docType = InvoiceDocumentType.entries.firstOrNull { it.name == typeName }
                    ?: InvoiceDocumentType.RECEIPT
                LocalInvoiceRecord(
                    id = o.optString("id"),
                    documentType = docType,
                    dateMs = o.optLong("dateMs", System.currentTimeMillis()),
                    customerName = o.optString("customerName"),
                    customerPhone = o.optString("customerPhone"),
                    customerAddress = o.optString("customerAddress"),
                    jobTitle = o.optString("jobTitle"),
                    items = items,
                    notes = o.optString("notes", LocalInvoiceRecord.DEFAULT_NOTES),
                    createdAtMs = o.optLong("createdAtMs", System.currentTimeMillis())
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveInvoices(list: List<LocalInvoiceRecord>) {
        val arr = JSONArray()
        list.forEach { r ->
            val itemsArr = JSONArray()
            r.items.forEach { it ->
                itemsArr.put(JSONObject().apply {
                    put("id", it.id)
                    put("name", it.name)
                    put("descriptionText", it.descriptionText)
                    put("unit", it.unit)
                    put("quantity", it.quantity)
                    put("price", it.price)
                })
            }
            arr.put(JSONObject().apply {
                put("id", r.id)
                put("documentType", r.documentType.name)
                put("dateMs", r.dateMs)
                put("customerName", r.customerName)
                put("customerPhone", r.customerPhone)
                put("customerAddress", r.customerAddress)
                put("jobTitle", r.jobTitle)
                put("items", itemsArr)
                put("notes", r.notes)
                put("createdAtMs", r.createdAtMs)
            })
        }
        prefs.edit().putString("invoices_v1", arr.toString()).apply()
    }

    fun loadCustomers(): List<SavedCustomer> {
        val raw = prefs.getString("customers_v1", null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                SavedCustomer(
                    id = o.optString("id"),
                    name = o.optString("name"),
                    phone = o.optString("phone"),
                    address = o.optString("address"),
                    lastJobTitle = o.optString("lastJobTitle"),
                    updatedAtMs = o.optLong("updatedAtMs", System.currentTimeMillis())
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveCustomers(list: List<SavedCustomer>) {
        val arr = JSONArray()
        list.forEach { c ->
            arr.put(JSONObject().apply {
                put("id", c.id)
                put("name", c.name)
                put("phone", c.phone)
                put("address", c.address)
                put("lastJobTitle", c.lastJobTitle)
                put("updatedAtMs", c.updatedAtMs)
            })
        }
        prefs.edit().putString("customers_v1", arr.toString()).apply()
    }

    fun loadDebts(): List<DebtRecord> {
        val raw = prefs.getString("debts_v1", null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                DebtRecord(
                    id = o.optString("id"),
                    dateMs = o.optLong("dateMs", System.currentTimeMillis()),
                    customerName = o.optString("customerName"),
                    customerPhone = o.optString("customerPhone"),
                    customerAddress = o.optString("customerAddress"),
                    descriptionText = o.optString("descriptionText"),
                    debtAmount = o.optDouble("debtAmount", 0.0),
                    isPaid = o.optBoolean("isPaid", false),
                    createdAtMs = o.optLong("createdAtMs", System.currentTimeMillis())
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveDebts(list: List<DebtRecord>) {
        val arr = JSONArray()
        list.forEach { d ->
            arr.put(JSONObject().apply {
                put("id", d.id)
                put("dateMs", d.dateMs)
                put("customerName", d.customerName)
                put("customerPhone", d.customerPhone)
                put("customerAddress", d.customerAddress)
                put("descriptionText", d.descriptionText)
                put("debtAmount", d.debtAmount)
                put("isPaid", d.isPaid)
                put("createdAtMs", d.createdAtMs)
            })
        }
        prefs.edit().putString("debts_v1", arr.toString()).apply()
    }

    fun loadSavedIPScansRaw(): String? = prefs.getString("saved_ip_scans_v1", null)

    fun saveSavedIPScansRaw(json: String) {
        prefs.edit().putString("saved_ip_scans_v1", json).apply()
    }
}
