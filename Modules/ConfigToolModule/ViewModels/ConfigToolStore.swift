import Foundation
import Combine
import SwiftUI

final class ConfigToolStore: ObservableObject {
    @Published var devices: [DiscoveredDevice] = []
    @Published var isScanning: Bool = false
    @Published var scanProgress: Double = 0.0
    @Published var scanStatusText: String = "Sẵn sàng quét mạng LAN"
    @Published var networkInfo: NetworkInterfaceInfo = NetworkToolsService.shared.getWiFiInterfaceInfo()

    // Tìm kiếm, lọc & sắp xếp
    @Published var searchText: String = ""
    @Published var selectedFilter: DeviceFilterType = .all
    @Published var selectedSort: DeviceSortType = .ipAsc

    // Chế độ chọn hàng loạt (Batch Mode)
    @Published var isBatchMode: Bool = false
    @Published var selectedDeviceIDs: Set<String> = []

    // Mật khẩu cài sẵn (Preset Passwords)
    @Published var presetPasswords: [PresetPassword] = []

    private let scanner = DHIPScannerService.shared
    private var cancellables = Set<AnyCancellable>()
    private let presetKey = "ConfigManager.PresetPasswords.v1"

    init() {
        loadPresetPasswords()
        bindScanner()
    }

    private func bindScanner() {
        scanner.$discoveredDevices
            .receive(on: DispatchQueue.main)
            .assign(to: &$devices)

        scanner.$isScanning
            .receive(on: DispatchQueue.main)
            .assign(to: &$isScanning)

        scanner.$scanProgress
            .receive(on: DispatchQueue.main)
            .assign(to: &$scanProgress)

        scanner.$scanStatusText
            .receive(on: DispatchQueue.main)
            .assign(to: &$scanStatusText)

        scanner.$networkInfo
            .receive(on: DispatchQueue.main)
            .assign(to: &$networkInfo)
    }

    var filteredDevices: [DiscoveredDevice] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = devices.filter { dev in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all: matchesFilter = true
            case .initialized: matchesFilter = dev.isInitialized
            case .uninitialized: matchesFilter = !dev.isInitialized
            case .conflict: matchesFilter = dev.isIpConflict
            case .dahua: matchesFilter = dev.brand == .dahua
            case .imou: matchesFilter = dev.brand == .imou
            }
            if !matchesFilter { return false }

            if query.isEmpty { return true }
            return dev.ip.lowercased().contains(query) ||
                   dev.serialNo.lowercased().contains(query) ||
                   dev.mac.lowercased().contains(query) ||
                   dev.displayName.lowercased().contains(query) ||
                   dev.deviceType.lowercased().contains(query)
        }

        return filtered.sorted { a, b in
            switch selectedSort {
            case .ipAsc:
                return NetworkToolsService.ipToUInt32(a.ip) < NetworkToolsService.ipToUInt32(b.ip)
            case .ipDesc:
                return NetworkToolsService.ipToUInt32(a.ip) > NetworkToolsService.ipToUInt32(b.ip)
            case .status:
                if a.isInitialized != b.isInitialized {
                    return !a.isInitialized // Chưa kích hoạt lên trước
                }
                return NetworkToolsService.ipToUInt32(a.ip) < NetworkToolsService.ipToUInt32(b.ip)
            case .name:
                return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
            }
        }
    }

    var selectedDevices: [DiscoveredDevice] {
        devices.filter { selectedDeviceIDs.contains($0.id) }
    }

    var conflictCount: Int {
        devices.filter { $0.isIpConflict }.count
    }

    var uninitializedCount: Int {
        devices.filter { !$0.isInitialized }.count
    }

    func startScan(customStartIP: String? = nil, customEndIP: String? = nil) {
        scanner.startScan(customStartIP: customStartIP, customEndIP: customEndIP)
    }

    func stopScan() {
        scanner.stopScan()
    }

    func clearAndRescan() {
        scanner.discoveredDevices.removeAll()
        selectedDeviceIDs.removeAll()
        scanner.startScan()
    }

    func addManualDevice(ip: String, port: Int, username: String, password: String) {
        let trimmedIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedIP.isEmpty else { return }
        let dev = DiscoveredDevice(
            id: "\(trimmedIP)_MANUAL",
            brand: .dahua,
            category: .ipc,
            ip: trimmedIP,
            subnetMask: networkInfo.subnetMask,
            gateway: "\(networkInfo.subnetPrefix).1",
            dhcpEnabled: false,
            mac: "",
            serialNo: "Thủ công",
            deviceType: "Thiết bị thêm thủ công",
            deviceClass: "IPC",
            machineName: trimmedIP,
            firmwareVersion: "",
            tcpPort: 37777,
            httpPort: port,
            rtspPort: 554,
            initVal: 2,
            isInitialized: true,
            username: username,
            password: password,
            isAuthenticated: !password.isEmpty
        )
        if !scanner.discoveredDevices.contains(where: { $0.ip == trimmedIP }) {
            scanner.discoveredDevices.append(dev)
        }
    }

    func updateDeviceCredentials(id: String, username: String, password: String, authenticated: Bool) {
        if let idx = scanner.discoveredDevices.firstIndex(where: { $0.id == id }) {
            scanner.discoveredDevices[idx].username = username
            scanner.discoveredDevices[idx].password = password
            scanner.discoveredDevices[idx].isAuthenticated = authenticated
        }
    }

    func markDeviceInitialized(id: String, password: String) {
        if let idx = scanner.discoveredDevices.firstIndex(where: { $0.id == id }) {
            scanner.discoveredDevices[idx].isInitialized = true
            scanner.discoveredDevices[idx].initVal = 2
            scanner.discoveredDevices[idx].username = "admin"
            scanner.discoveredDevices[idx].password = password
            scanner.discoveredDevices[idx].isAuthenticated = true
        }
    }

    func toggleSelection(_ device: DiscoveredDevice) {
        if selectedDeviceIDs.contains(device.id) {
            selectedDeviceIDs.remove(device.id)
        } else {
            selectedDeviceIDs.insert(device.id)
        }
    }

    func toggleSelectAll() {
        let visibleIDs = Set(filteredDevices.map(\.id))
        if visibleIDs.isSubset(of: selectedDeviceIDs) {
            selectedDeviceIDs.subtract(visibleIDs)
        } else {
            selectedDeviceIDs.formUnion(visibleIDs)
        }
    }

    // MARK: - Thử đăng nhập tự động bằng mật khẩu đã lưu hoặc mật khẩu cài sẵn

    func resolveSession(for device: DiscoveredDevice, overrideUsername: String? = nil, overridePassword: String? = nil) async throws -> (sessionId: String, username: String, password: String) {
        var candidates: [(String, String)] = []
        if let u = overrideUsername, let p = overridePassword, !p.isEmpty {
            candidates.append((u, p))
        }
        if !device.password.isEmpty {
            candidates.append((device.username, device.password))
        }
        for preset in presetPasswords {
            candidates.append((preset.username, preset.password))
        }
        if candidates.isEmpty {
            candidates.append(("admin", "admin"))
        }

        var lastError: Error = RPC2Error.authFailed("Chưa có mật khẩu thiết bị")
        for (u, p) in candidates {
            do {
                let sid = try await DahuaRPC2Service.shared.login(ip: device.ip, port: device.httpPort, username: u, password: p)
                await MainActor.run {
                    self.updateDeviceCredentials(id: device.id, username: u, password: p, authenticated: true)
                }
                return (sid, u, p)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - Preset Passwords Persistence

    private func loadPresetPasswords() {
        if let data = UserDefaults.standard.data(forKey: presetKey),
           let decoded = try? JSONDecoder().decode([PresetPassword].self, from: data) {
            presetPasswords = decoded
        } else {
            presetPasswords = [
                PresetPassword(label: "Mặc định admin", username: "admin", password: "admin")
            ]
        }
    }

    func savePresetPasswords() {
        if let data = try? JSONEncoder().encode(presetPasswords) {
            UserDefaults.standard.set(data, forKey: presetKey)
        }
    }

    func addPresetPassword(label: String, username: String, password: String) {
        presetPasswords.append(PresetPassword(label: label, username: username, password: password))
        savePresetPasswords()
    }

    func removePresetPassword(at offsets: IndexSet) {
        presetPasswords.remove(atOffsets: offsets)
        savePresetPasswords()
    }
}
