package com.huytranst.configscan.data

import java.util.UUID

enum class DeviceBrand(val label: String) {
    IMOU("Imou"),
    DAHUA("Dahua")
}

enum class DeviceCategory(val label: String) {
    ALL("Tất cả"),
    CAMERA("Camera"),
    RECORDER("Đầu ghi"),
    UNINITIALIZED("Chưa kích hoạt"),
    CONFLICT("Xung đột IP")
}

data class LANDevice(
    val id: String,
    val brand: DeviceBrand,
    val ip: String,
    val subnetMask: String = "255.255.255.0",
    val gateway: String = "",
    val dhcpEnabled: Boolean = false,
    val mac: String = "",
    val serialNo: String = "",
    val deviceType: String = "",
    val machineName: String = "",
    val deviceClass: String = "IPC",
    val version: String = "",
    val httpPort: Int = 80,
    val tcpPort: Int = 37777,
    val rtspPort: Int = 554,
    val isInitialized: Boolean = true,
    val initVal: Int = 2,
    val isSameSubnet: Boolean = true,
    val ipConflict: Boolean = false,
    val isAuthenticated: Boolean = false,
    val username: String = "admin",
    val password: String = ""
) {
    val displayName: String
        get() = when {
            deviceType.isNotBlank() -> deviceType
            machineName.isNotBlank() -> machineName
            else -> "${brand.label} Camera"
        }

    val isRecorder: Boolean
        get() {
            val upper = (deviceClass + " " + deviceType).uppercase()
            return upper.contains("NVR") || upper.contains("XVR") || upper.contains("DVR")
        }
}

data class DDNSFormConfig(
    var enabled: Boolean = false,
    var serverType: String = "DHDDNS",
    var serverIP: String = "www.dahuaddns.com",
    var domainName: String = "",
    var user: String = "",
    var password: String = "",
    var timeAlive: String = "10",
    var rawCgiText: String = "",
    var rawRpcJson: String = ""
)

data class WarrantyResultItem(
    val id: String = UUID.randomUUID().toString(),
    val supplier: String,
    val productCode: String,
    val productName: String,
    val serialNumber: String,
    val exportDate: String,
    val warrantyMonths: String,
    val expireDate: String,
    val remainingDays: Int?,
    val dealer: String,
    val warehouse: String,
    val isValid: Boolean,
    val isProductOnly: Boolean
)

enum class ScannedDeviceKind(val label: String) {
    IMOU("Imou"),
    DAHUA("Dahua"),
    ROUTER("Router"),
    OTHER("Thiết bị")
}

data class IPScanSnapshot(
    val id: String = UUID.randomUUID().toString(),
    val index: Int,
    val timestampMs: Long,
    val prefix: String,
    val occupiedOctets: Set<Int>,
    val deviceKinds: Map<Int, ScannedDeviceKind>,
    val discoveredDevices: Map<Int, LANDevice>
)

data class IPScanCompareResult(
    val olderIndex: Int,
    val newerIndex: Int,
    val newlyOnline: List<Int>,
    val newlyOffline: List<Int>,
    val unchangedOnlineCount: Int,
    val newlyOnlineKinds: Map<Int, ScannedDeviceKind>,
    val newlyOnlineDevices: Map<Int, LANDevice>,
    val probingOctets: Set<Int>
)
