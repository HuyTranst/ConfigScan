import SwiftUI

enum ScannedHostKind: String {
    case dahua = "Dahua"
    case imou = "Imou"
    case router = "Router"
    case otherOnline = "Thiết bị mạng"
    case offline = "Offline"

    var iconName: String {
        switch self {
        case .dahua: return "video.fill"
        case .imou: return "camera.fill"
        case .router: return "wifi.router.fill"
        case .otherOnline: return "desktopcomputer"
        case .offline: return "circle.dotted"
        }
    }

    var color: Color {
        switch self {
        case .dahua: return DoLynkTheme.primaryBlue
        case .imou: return DoLynkTheme.imouOrange
        case .router: return DoLynkTheme.successGreen
        case .otherOnline: return Color(hex: 0x64748B)
        case .offline: return DoLynkTheme.textMuted
        }
    }
}

struct ScannedHostItem: Identifiable {
    let id: String // IP
    let ip: String
    var isOnline: Bool
    var kind: ScannedHostKind
    var latencyMs: Double?
    var device: DiscoveredDevice?
    var hintText: String
}

struct IPSegmentScanView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    @State private var startIP: String = "192.168.1.1"
    @State private var endIP: String = "192.168.1.254"
    @State private var hideOffline: Bool = false
    @State private var isScanning: Bool = false
    @State private var progress: Double = 0.0
    @State private var results: [ScannedHostItem] = []
    @State private var scanTask: Task<Void, Never>?

    @State private var fetchingIP: String?
    @State private var selectedDevice: DiscoveredDevice?

    private var displayedResults: [ScannedHostItem] {
        let filtered = hideOffline ? results.filter { $0.isOnline } : results
        return filtered.sorted {
            NetworkToolsService.ipToUInt32($0.ip) < NetworkToolsService.ipToUInt32($1.ip)
        }
    }

    private var onlineCount: Int { results.filter { $0.isOnline }.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                configHeader

                if isScanning {
                    ProgressView(value: progress)
                        .tint(DoLynkTheme.primaryBlue)
                        .scaleEffect(y: 0.75)
                }

                filterBar

                List {
                    if displayedResults.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: isScanning ? "dot.radiowaves.left.and.right" : "network")
                                .font(.system(size: 32))
                                .foregroundColor(DoLynkTheme.textMuted)
                            Text(isScanning ? "Đang quét dải IP..." : "Nhấn Bắt đầu quét để kiểm tra IP sống/chết")
                                .font(.system(size: 13))
                                .foregroundColor(DoLynkTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(displayedResults) { item in
                            hostRow(item)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .background(DoLynkTheme.background.ignoresSafeArea())
            .navigationTitle("Quét theo dải IP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        scanTask?.cancel()
                        dismiss()
                    }
                }
            }
            .navigationDestination(
                isPresented: Binding(
                    get: { selectedDevice != nil },
                    set: { if !$0 { selectedDevice = nil } }
                )
            ) {
                if let dev = selectedDevice {
                    DeviceDetailView(device: dev)
                }
            }
            .onAppear {
                let prefix = store.networkInfo.subnetPrefix
                startIP = "\(prefix).1"
                endIP = "\(prefix).254"
            }
            .onDisappear {
                scanTask?.cancel()
            }
        }
    }

    private var configHeader: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                TextField("IP bắt đầu", text: $startIP)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 13, design: .monospaced))
                Text("→")
                    .foregroundColor(DoLynkTheme.textMuted)
                TextField("IP kết thúc", text: $endIP)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 13, design: .monospaced))
            }

            Button {
                if isScanning {
                    scanTask?.cancel()
                    isScanning = false
                } else {
                    startRangeScan()
                }
            } label: {
                HStack {
                    Image(systemName: isScanning ? "stop.fill" : "magnifyingglass")
                    Text(isScanning ? "Dừng quét (\(Int(progress * 100))%)" : "Bắt đầu quét dải IP")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isScanning ? DoLynkTheme.dangerRed : DoLynkTheme.primaryBlue)
                .cornerRadius(10)
            }
        }
        .padding(12)
        .background(Color.white)
    }

    private var filterBar: some View {
        HStack {
            Text("Tổng: \(results.count) • Sống: \(onlineCount)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(DoLynkTheme.textSecondary)

            Spacer()

            Button {
                hideOffline.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: hideOffline ? "eye.slash.fill" : "eye.fill")
                        .font(.system(size: 12))
                    Text(hideOffline ? "Đang ẩn IP offline" : "Ẩn IP offline")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(hideOffline ? .white : DoLynkTheme.primaryBlue)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(hideOffline ? DoLynkTheme.primaryBlue : DoLynkTheme.primaryBlue.opacity(0.1))
                .cornerRadius(14)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(DoLynkTheme.background)
    }

    private func hostRow(_ item: ScannedHostItem) -> some View {
        Button {
            if item.kind == .dahua || item.kind == .imou {
                Task { await fetchDetailsAndOpen(item) }
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(item.kind.color.opacity(0.12))
                        .frame(width: 40, height: 40)
                    Image(systemName: item.kind.iconName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(item.kind.color)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.ip)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundColor(item.isOnline ? DoLynkTheme.textPrimary : DoLynkTheme.textMuted)

                        Text(item.kind.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(item.kind.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(item.kind.color.opacity(0.12))
                            .cornerRadius(4)
                    }

                    if let dev = item.device {
                        Text("\(dev.displayName) • SN: \(dev.serialNo)\(dev.mac.isEmpty ? "" : " • \(dev.mac)")")
                            .font(.system(size: 11))
                            .foregroundColor(DoLynkTheme.textSecondary)
                            .lineLimit(1)
                    } else if !item.hintText.isEmpty {
                        Text(item.hintText)
                            .font(.system(size: 11))
                            .foregroundColor(DoLynkTheme.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if fetchingIP == item.ip {
                    ProgressView()
                } else if item.kind == .dahua || item.kind == .imou {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DoLynkTheme.primaryBlue)
                } else if let ms = item.latencyMs {
                    Text(String(format: "%.0f ms", ms))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(DoLynkTheme.successGreen)
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Quét dải IP song song & nhận diện Dahua / Imou / Router

    private func startRangeScan() {
        scanTask?.cancel()
        let startVal = NetworkToolsService.ipToUInt32(startIP)
        let endVal = NetworkToolsService.ipToUInt32(endIP)
        guard startVal > 0, endVal >= startVal, (endVal - startVal) <= 1024 else { return }

        let targetIPs = (startVal...endVal).map { NetworkToolsService.uint32ToIP($0) }
        results = []
        isScanning = true
        progress = 0.0

        scanTask = Task {
            let total = Double(targetIPs.count)
            var completed = 0
            let batchSize = 16

            for chunkStart in stride(from: 0, to: targetIPs.count, by: batchSize) {
                if Task.isCancelled { break }
                let chunkEnd = min(chunkStart + batchSize, targetIPs.count)
                let chunk = Array(targetIPs[chunkStart..<chunkEnd])

                await withTaskGroup(of: ScannedHostItem.self) { group in
                    for ip in chunk {
                        group.addTask {
                            await self.inspectSingleIP(ip)
                        }
                    }
                    for await item in group {
                        await MainActor.run {
                            self.results.append(item)
                            completed += 1
                            self.progress = Double(completed) / total
                        }
                    }
                }
            }
            await MainActor.run {
                self.isScanning = false
                self.progress = 1.0
            }
        }
    }

    private func inspectSingleIP(_ ip: String) async -> ScannedHostItem {
        // 1. Thử DHIP UDP 37810 trước (chuẩn xác nhất cho Dahua & Imou)
        if let dhipDev = await DHIPScannerService.shared.probeSingleIP(ip: ip, timeoutMs: 700) {
            let kind: ScannedHostKind = dhipDev.brand == .imou ? .imou : .dahua
            DHIPScannerService.shared.upsertDiscoveredDevice(dhipDev)
            return ScannedHostItem(
                id: ip,
                ip: ip,
                isOnline: true,
                kind: kind,
                latencyMs: nil,
                device: dhipDev,
                hintText: dhipDev.displayName
            )
        }

        // 2. Kiểm tra TCP ports (80, 37777, 443) để biết IP sống hay offline
        async let p80 = NetworkToolsService.shared.tcpPing(host: ip, port: 80, timeoutSec: 0.7)
        async let p37777 = NetworkToolsService.shared.tcpPing(host: ip, port: 37777, timeoutSec: 0.7)
        async let p443 = NetworkToolsService.shared.tcpPing(host: ip, port: 443, timeoutSec: 0.7)

        let r80 = await p80
        let r37777 = await p37777
        let r443 = await p443

        guard let bestLatency = [r80, r37777, r443].compactMap({ $0 }).min() else {
            return ScannedHostItem(id: ip, ip: ip, isOnline: false, kind: .offline, latencyMs: nil, device: nil, hintText: "Không phản hồi")
        }

        // 3. Nếu mở cổng 37777 -> chắc chắn là thiết bị Dahua/Imou
        if r37777 != nil {
            let banner = await fetchHTTPBanner(ip: ip)
            let isImou = banner.contains("imou") || banner.contains("lechange")
            return ScannedHostItem(
                id: ip,
                ip: ip,
                isOnline: true,
                kind: isImou ? .imou : .dahua,
                latencyMs: bestLatency,
                device: nil,
                hintText: "Mở cổng NetSDK 37777"
            )
        }

        // 4. Kiểm tra HTTP Banner / Title để phân biệt Router vs Dahua/Imou
        let banner = await fetchHTTPBanner(ip: ip)
        if banner.contains("imou") || banner.contains("lechange") {
            return ScannedHostItem(id: ip, ip: ip, isOnline: true, kind: .imou, latencyMs: bestLatency, device: nil, hintText: "Phát hiện giao diện Imou")
        }
        if banner.contains("dahua") || banner.contains("web service") || banner.contains("rpc2") {
            return ScannedHostItem(id: ip, ip: ip, isOnline: true, kind: .dahua, latencyMs: bestLatency, device: nil, hintText: "Phát hiện giao diện Dahua")
        }

        let routerKeywords = ["router", "gateway", "tp-link", "mikrotik", "routeros", "asus", "tenda", "d-link", "netgear", "huawei", "zte", "viettel", "vnpt", "fpt", "openwrt", "luci", "totolink", "mercusys", "unifi"]
        if routerKeywords.contains(where: { banner.contains($0) }) || ip.hasSuffix(".1") || ip.hasSuffix(".254") {
            return ScannedHostItem(id: ip, ip: ip, isOnline: true, kind: .router, latencyMs: bestLatency, device: nil, hintText: "Router / Gateway")
        }

        return ScannedHostItem(id: ip, ip: ip, isOnline: true, kind: .otherOnline, latencyMs: bestLatency, device: nil, hintText: "Cổng HTTP/HTTPS đang mở")
    }

    private func fetchHTTPBanner(ip: String) async -> String {
        guard let url = URL(string: "http://\(ip)/") else { return "" }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1.0
        config.timeoutIntervalForResource = 1.2
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        do {
            let (data, response) = try await session.data(from: url)
            var combined = ""
            if let http = response as? HTTPURLResponse {
                for (k, v) in http.allHeaderFields {
                    combined += " \(k):\(v)"
                }
            }
            if let body = String(data: data.prefix(2048), encoding: .utf8) {
                combined += " \(body)"
            }
            return combined.lowercased()
        } catch {
            return ""
        }
    }

    // MARK: - Nhấp vào Dahua / Imou -> Tự động lấy Tên, SN, MAC

    private func fetchDetailsAndOpen(_ item: ScannedHostItem) async {
        await MainActor.run { fetchingIP = item.ip }
        defer { Task { @MainActor in fetchingIP = nil } }

        var resolved = item.device ?? DiscoveredDevice(
            id: "\(item.ip)_PROBED",
            brand: item.kind == .imou ? .imou : .dahua,
            category: .ipc,
            ip: item.ip,
            subnetMask: store.networkInfo.subnetMask,
            gateway: "\(store.networkInfo.subnetPrefix).1",
            dhcpEnabled: false,
            mac: "",
            serialNo: "Đang cập nhật",
            deviceType: "",
            deviceClass: "IPC",
            machineName: item.ip,
            firmwareVersion: "",
            tcpPort: 37777,
            httpPort: 80,
            rtspPort: 554,
            initVal: 2,
            isInitialized: true
        )

        // 1. Gọi lại DHIP unicast để lấy Tên, SN, MAC chuẩn xác
        if let probed = await DHIPScannerService.shared.probeSingleIP(ip: item.ip, timeoutMs: 1200) {
            resolved = probed
        }

        // 2. Thử đăng nhập RPC2 bằng mật khẩu cài sẵn để bổ sung Tên/SN/Firmware nếu thiếu
        if let (sid, _, _) = try? await store.resolveSession(for: resolved) {
            let details = await DahuaRPC2Service.shared.fetchBasicDeviceDetails(ip: resolved.ip, port: resolved.httpPort, sessionId: sid)
            if let name = details.machineName, !name.isEmpty { resolved.machineName = name }
            if let type = details.deviceType, !type.isEmpty { resolved.deviceType = type }
            if let sn = details.serialNo, !sn.isEmpty { resolved.serialNo = sn }
            if let ver = details.version, !ver.isEmpty { resolved.firmwareVersion = ver }
            resolved.isAuthenticated = true
        }

        DHIPScannerService.shared.upsertDiscoveredDevice(resolved)

        await MainActor.run {
            if let idx = results.firstIndex(where: { $0.ip == item.ip }) {
                results[idx].device = resolved
            }
            selectedDevice = resolved
        }
    }
}
