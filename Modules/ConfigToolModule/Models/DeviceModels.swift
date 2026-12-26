import Foundation
import SwiftUI

enum DeviceBrand: String, Codable, CaseIterable {
    case dahua = "Dahua"
    case imou = "Imou"
    case other = "Khác"
}

enum DeviceCategory: String, Codable, CaseIterable {
    case ipc = "IPC"
    case nvr = "NVR"
    case dvr = "DVR"
    case xvr = "XVR"
    case ptz = "PTZ"
    case vto = "VTO"
    case vth = "VTH"
    case accessControl = "Access Control"
    case alarmHub = "Alarm Hub"
    case switchDevice = "Switch"
    case unknown = "Thiết bị"

    var iconName: String {
        switch self {
        case .ipc: return "video.fill"
        case .nvr, .dvr, .xvr: return "externaldrive.connected.to.line.below.fill"
        case .ptz: return "camera.metering.center.weighted"
        case .vto, .vth: return "door.left.hand.open"
        case .accessControl: return "person.badge.key.fill"
        case .alarmHub: return "bell.badge.fill"
        case .switchDevice: return "network"
        case .unknown: return "cpu"
        }
    }

    var displayBadge: String {
        switch self {
        case .unknown: return "DEV"
        default: return rawValue
        }
    }
}

struct DiscoveredDevice: Identifiable, Hashable {
    let id: String // "\(ip)_\(serialNo)" - prevents duplicate SN overwrite
    var brand: DeviceBrand
    var category: DeviceCategory
    var ip: String
    var subnetMask: String
    var gateway: String
    var dhcpEnabled: Bool
    var mac: String
    var serialNo: String
    var deviceType: String
    var deviceClass: String
    var machineName: String
    var firmwareVersion: String
    var tcpPort: Int
    var httpPort: Int
    var rtspPort: Int
    var initVal: Int
    var isInitialized: Bool
    var isIpConflict: Bool = false
    var lastSeen: Date = Date()

    // Local session credentials (never sent to any cloud)
    var username: String = "admin"
    var password: String = ""
    var isAuthenticated: Bool = false

    var displayName: String {
        if !machineName.isEmpty && machineName != "Camera" {
            return machineName
        }
        if !deviceType.isEmpty {
            return deviceType
        }
        return "\(brand.rawValue) \(category.rawValue)"
    }

    var statusText: String {
        if isIpConflict { return "Xung đột IP" }
        return isInitialized ? "Đã kích hoạt" : "Chưa kích hoạt"
    }
}

struct PresetPassword: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var label: String
    var username: String
    var password: String
}

enum DeviceFilterType: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case initialized = "Đã kích hoạt"
    case uninitialized = "Chưa kích hoạt"
    case conflict = "Xung đột IP"
    case dahua = "Dahua"
    case imou = "Imou"

    var id: String { rawValue }
}

enum DeviceSortType: String, CaseIterable, Identifiable {
    case ipAsc = "IP tăng dần"
    case ipDesc = "IP giảm dần"
    case status = "Trạng thái kích hoạt"
    case name = "Tên thiết bị"

    var id: String { rawValue }
}

struct NetworkInterfaceInfo {
    var interfaceName: String
    var ipAddress: String
    var subnetMask: String
    var subnetPrefix: String // e.g. "192.168.1"
    var isWiFi: Bool
}

struct BatchProcessItem: Identifiable {
    let id: String
    let device: DiscoveredDevice
    var status: ProcessItemStatus
    var message: String
}

enum ProcessItemStatus {
    case pending
    case processing
    case success
    case failed
}

struct VideoEncodeSettings: Equatable {
    var mainCodec: String = "H.265"
    var mainResolution: String = "1920x1080"
    var mainFPS: Int = 25
    var mainBitrate: Int = 2048
    var subCodec: String = "H.264"
    var subResolution: String = "704x576"
    var subFPS: Int = 15
    var subBitrate: Int = 512
}

struct OSDSettings: Equatable {
    var channelTitle: String = "Camera 01"
    var showChannelTitle: Bool = true
    var showTimeTitle: Bool = true
    var timeFormat: String = "yyyy-MM-dd HH:mm:ss"
}

enum NightVisionMode: String, CaseIterable, Identifiable {
    case auto = "Tự động (IR)"
    case fullColor = "Có màu ban đêm"
    case smartDualLight = "Chiếu sáng kép thông minh"
    case dayOnly = "Chế độ ban ngày"
    case nightOnly = "Chế độ ban đêm (Đen trắng)"

    var id: String { rawValue }
}

struct StorageDiskInfo: Identifiable {
    let id: String
    var name: String
    var totalGB: Double
    var usedGB: Double
    var status: String
    var type: String
}

struct NVRChannelInfo: Identifiable {
    let id: Int
    var channelNumber: Int
    var name: String
    var ip: String
    var isOnline: Bool
    var protocolType: String
}

struct PingLogEntry: Identifiable {
    let id = UUID()
    let sequence: Int
    let host: String
    let latencyMs: Double?
    let success: Bool
    let timestamp: Date
}
