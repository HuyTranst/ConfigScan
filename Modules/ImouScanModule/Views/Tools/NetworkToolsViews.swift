import SwiftUI
import Darwin

// MARK: - 1. Quét IP (IP Scanner - giống IpScanScreen & IpScanningScreen)
struct IPScannerView: View {
    @State private var startIP: String = "\(NetworkInterfaceHelper.currentWiFiInfo().prefix).1"
    @State private var endIP: String = "\(NetworkInterfaceHelper.currentWiFiInfo().prefix).255"
    @State private var errorMsg: String?
    @State private var navigateToScan: Bool = false

    private var parsedRange: (prefix: String, start: Int, end: Int)? {
        guard NetworkInterfaceHelper.isValidIPv4(startIP),
              NetworkInterfaceHelper.isValidIPv4(endIP) else {
            return nil
        }
        let sParts = startIP.split(separator: ".").map(String.init)
        let eParts = endIP.split(separator: ".").map(String.init)
        guard sParts.count == 4, eParts.count == 4,
              sParts.prefix(3).elementsEqual(eParts.prefix(3)),
              let s = Int(sParts[3]), let e = Int(eParts[3]),
              s <= e else {
            return nil
        }
        return (sParts.prefix(3).joined(separator: "."), s, e)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Trình quét IP")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.top, 8)

                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("IP bắt đầu")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                IPSegmentInputView(ipAddress: $startIP)
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("IP kết thúc")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                IPSegmentInputView(ipAddress: $endIP)
                            }
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))

                        Text("Mặc định quét toàn bộ dải 1 – 255 trên mạng LAN hiện tại. Các IP đang hoạt động sẽ sáng đèn màu xanh.")
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c30Error)
                        }
                    }
                    .padding(20)
                }
                .applyScrollBounceBasedOnSize()
                .background(ImouTheme.c54Background)

                Button("Bắt đầu quét") {
                    guard parsedRange != nil else {
                        errorMsg = "Vui lòng nhập dải IP hợp lệ (cùng 3 cụm đầu và IP bắt đầu ≤ IP kết thúc)."
                        return
                    }
                    errorMsg = nil
                    navigateToScan = true
                }
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(Color.white)
            }

            NavigationLink(
                destination: Group {
                    if let range = parsedRange {
                        IPScanningResultView(
                            prefix: range.prefix,
                            startOctet: range.start,
                            endOctet: range.end
                        )
                    }
                },
                isActive: $navigateToScan
            ) { EmptyView() }
        }
        .navigationTitle("Quét IP")
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum ScannedDeviceKind: String {
    case imou = "Imou"
    case dahua = "Dahua"
    case router = "Router"
    case other = "Thiết bị"

    var iconName: String {
        switch self {
        case .imou: return "video.fill"
        case .dahua: return "web.camera.fill"
        case .router: return "wifi.router.fill"
        case .other: return "desktopcomputer"
        }
    }

    var tintColor: Color {
        switch self {
        case .imou: return ImouTheme.imouOrange
        case .dahua: return ImouTheme.primaryBlue
        case .router: return Color(hex: 0x8B5CF6)
        case .other: return Color(hex: 0x13C69A)
        }
    }

    var bgColor: Color {
        tintColor.opacity(0.12)
    }
}

final class IPGridScannerController: ObservableObject {
    @Published var occupiedOctets: Set<Int> = []
    @Published var deviceKinds: [Int: ScannedDeviceKind] = [:]
    @Published var discoveredDevices: [Int: LANDevice] = [:]
    @Published var scannedCount: Int = 0
    @Published var isScanning: Bool = false
    @Published var completedScanToken: UUID?

    private let lock = NSLock()
    private var cancelled = false

    func start(prefix: String, startOctet: Int, endOctet: Int) {
        stop()
        DispatchQueue.main.async {
            self.occupiedOctets = []
            self.deviceKinds = [:]
            self.discoveredDevices = [:]
            self.scannedCount = 0
            self.isScanning = true
        }
        lock.lock()
        cancelled = false
        lock.unlock()

        let totalRange = Array(startOctet...endOctet)
        let queue = DispatchQueue(label: "com.imouconfig.ipscan", attributes: .concurrent)
        let semaphore = DispatchSemaphore(value: 32)
        let group = DispatchGroup()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            // 1. Gửi broadcast DHIP 37810 song song để nhận diện ngay Imou / Dahua
            group.enter()
            queue.async {
                defer { group.leave() }
                self.probeDhipBroadcast(prefix: prefix)
            }

            // 2. Quét từng IP trên toàn dải bằng TCP non-blocking + phân loại Router/Camera/Other
            for octet in totalRange {
                self.lock.lock()
                let isCancelled = self.cancelled
                self.lock.unlock()
                if isCancelled { break }

                semaphore.wait()
                group.enter()
                queue.async {
                    defer {
                        semaphore.signal()
                        group.leave()
                    }
                    self.lock.lock()
                    let aborted = self.cancelled
                    self.lock.unlock()
                    if aborted { return }

                    let ip = "\(prefix).\(octet)"
                    let alive = Self.isHostAliveFast(ip: ip)

                    if alive {
                        // Luôn thử hỏi DHIP unicast/broadcast để lấy Tên, SN, MAC và nhận diện Dahua/Imou chính xác
                        var foundDev: LANDevice? = nil
                        if octet != 1 && octet != 254 {
                            foundDev = DHDiscoverService.probeSingleDevice(ip: ip, timeoutSec: 0.85)
                        }

                        let detectedKind: ScannedDeviceKind
                        if let dev = foundDev {
                            detectedKind = (dev.brand == .imou) ? .imou : .dahua
                        } else if Self.isPortStrictlyOpen(ip: ip, port: 37777, timeoutMs: 240) {
                            detectedKind = .dahua
                        } else if Self.isLikelyRouter(ip: ip, octet: octet) {
                            detectedKind = .router
                        } else {
                            detectedKind = .other
                        }

                        DispatchQueue.main.async {
                            self.scannedCount += 1
                            self.occupiedOctets.insert(octet)
                            if let dev = foundDev {
                                self.discoveredDevices[octet] = dev
                                self.deviceKinds[octet] = (dev.brand == .imou) ? .imou : .dahua
                            } else if self.deviceKinds[octet] == nil || (self.deviceKinds[octet] == .other && detectedKind != .other) {
                                self.deviceKinds[octet] = detectedKind
                            }
                        }
                    } else {
                        DispatchQueue.main.async {
                            self.scannedCount += 1
                        }
                    }
                }
            }

            group.wait()
            self.lock.lock()
            let wasCancelled = self.cancelled
            self.lock.unlock()
            DispatchQueue.main.async {
                self.isScanning = false
                if !wasCancelled {
                    self.completedScanToken = UUID()
                }
            }
        }
    }

    func stop() {
        lock.lock()
        cancelled = true
        lock.unlock()
        DispatchQueue.main.async {
            self.isScanning = false
        }
    }

    func clearAll() {
        stop()
        DispatchQueue.main.async {
            self.occupiedOctets = []
            self.deviceKinds = [:]
            self.discoveredDevices = [:]
            self.scannedCount = 0
        }
    }

    private func probeDhipBroadcast(prefix: String) {
        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return }
        defer { close(sock) }

        var yes: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEPORT, &yes, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: 0, tv_usec: 350_000)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = UInt16(37810).bigEndian
        bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian
        let bindRes = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                bind(sock, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindRes != 0 {
            bindAddr.sin_port = 0
            _ = withUnsafePointer(to: &bindAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                    bind(sock, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let pkt = DHDiscoverService.buildDhipSearchPacket()
        let targets = ["\(prefix).255", "255.255.255.255", "239.255.255.251"]
        func sendBatch() {
            for target in targets {
                var addr = sockaddr_in()
                addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                addr.sin_family = sa_family_t(AF_INET)
                addr.sin_port = UInt16(37810).bigEndian
                inet_pton(AF_INET, target, &addr.sin_addr)

                pkt.withUnsafeBytes { raw in
                    guard let base = raw.baseAddress else { return }
                    _ = withUnsafePointer(to: &addr) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                            sendto(sock, base, pkt.count, 0, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
            }
        }
        sendBatch()
        var secondSent = false

        let localInfo = NetworkInterfaceHelper.currentWiFiInfo()
        var buf = [UInt8](repeating: 0, count: 8192)
        let startAt = Date()
        let deadline = startAt.addingTimeInterval(2.8)
        while Date() < deadline {
            if !secondSent && Date().timeIntervalSince(startAt) >= 0.7 {
                sendBatch()
                secondSent = true
            }
            self.lock.lock()
            let aborted = self.cancelled
            self.lock.unlock()
            if aborted { break }

            var sender = sockaddr_in()
            var len = socklen_t(MemoryLayout<sockaddr_in>.size)
            let n = withUnsafeMutablePointer(to: &sender) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                    recvfrom(sock, &buf, buf.count, 0, ptr, &len)
                }
            }
            if n > 32 {
                let data = Data(buf[0..<n])
                let senderIp = String(cString: inet_ntoa(sender.sin_addr))
                let parsed = DHDiscoverService.parseDevice(data: data, senderIp: senderIp, localSubnet: localInfo)
                let targetIp = parsed?.ip ?? senderIp
                let parts = targetIp.split(separator: ".")
                if parts.count == 4,
                   parts.prefix(3).joined(separator: ".") == prefix,
                   let oct = Int(parts[3]) {
                    DispatchQueue.main.async {
                        self.occupiedOctets.insert(oct)
                        if let dev = parsed {
                            self.discoveredDevices[oct] = dev
                            self.deviceKinds[oct] = (dev.brand == .imou) ? .imou : .dahua
                        }
                    }
                }
            }
        }
    }

    private static func isLikelyRouter(ip: String, octet: Int) -> Bool {
        if octet == 1 || octet == 254 {
            return true
        }
        return tcpProbeAlive(ip: ip, port: 53, timeoutMs: 140)
    }

    /// Kiểm tra host online cực nhanh: Port mở HOẶC thiết bị trả về TCP RST (ECONNREFUSED)
    private static func isHostAliveFast(ip: String) -> Bool {
        let ports: [UInt16] = [80, 37777, 443, 554]
        for port in ports {
            if tcpProbeAlive(ip: ip, port: port, timeoutMs: 220) {
                return true
            }
        }
        return false
    }

    private static func isPortStrictlyOpen(ip: String, port: UInt16, timeoutMs: Int32) -> Bool {
        let sock = socket(AF_INET, SOCK_STREAM, 0)
        guard sock >= 0 else { return false }
        defer { close(sock) }

        let flags = fcntl(sock, F_GETFL, 0)
        _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else {
            return false
        }

        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        if res == 0 { return true }
        if errno != EINPROGRESS { return false }

        var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
        let pollRes = poll(&pfd, 1, timeoutMs)
        if pollRes <= 0 { return false }

        var soError: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len)
        return soError == 0
    }

    private static func tcpProbeAlive(ip: String, port: UInt16, timeoutMs: Int32) -> Bool {
        let sock = socket(AF_INET, SOCK_STREAM, 0)
        guard sock >= 0 else { return false }
        defer { close(sock) }

        let flags = fcntl(sock, F_GETFL, 0)
        _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else {
            return false
        }

        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }

        if res == 0 { return true }
        if errno == ECONNREFUSED { return true }
        if errno != EINPROGRESS { return false }

        var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
        let pollRes = poll(&pfd, 1, timeoutMs)
        if pollRes <= 0 { return false }

        var soError: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len)
        return soError == 0 || soError == ECONNREFUSED
    }
}

private enum ScannedHostOpDestination: Identifiable {
    case modifyIP
    case changePort
    case warrantyCheck

    var id: String {
        switch self {
        case .modifyIP: return "modifyIP"
        case .changePort: return "changePort"
        case .warrantyCheck: return "warrantyCheck"
        }
    }
}

struct ScannedHostDetailSheet: View {
    let ip: String
    let kind: ScannedDeviceKind
    let initialDevice: LANDevice?

    @Environment(\.dismiss) private var dismiss
    @State private var device: LANDevice?
    @State private var isProbing: Bool = false
    @State private var adminPassword: String = ""
    @State private var showPassword: Bool = false
    @State private var copiedBanner: String?
    @State private var activeOp: ScannedHostOpDestination?
    @State private var showRebootConfirm: Bool = false
    @State private var isRebooting: Bool = false
    @State private var opStatusMsg: String?

    private var resolvedDevice: LANDevice {
        if let dev = device { return dev }
        return LANDevice(
            id: "\(ip)_manual",
            brand: kind == .imou ? .imou : .dahua,
            ip: ip,
            subnetMask: "255.255.255.0",
            gateway: "",
            dhcpEnabled: false,
            mac: "",
            serialNo: "",
            deviceType: kind.rawValue,
            machineName: kind.rawValue,
            deviceClass: "IPC",
            version: "",
            httpPort: 80,
            tcpPort: 37777,
            isInitialized: true,
            initVal: 0,
            channelCount: 1
        )
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Trạng thái") {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(kind.bgColor)
                                .frame(width: 44, height: 44)
                            Image(systemName: kind.iconName)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(kind.tintColor)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ip)
                                .font(.system(size: 17, weight: .bold, design: .monospaced))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                                .textSelection(.enabled)
                            Text("Loại thiết bị: \(kind.rawValue)")
                                .font(.system(size: 13))
                                .foregroundColor(kind.tintColor)
                        }
                        Spacer()
                        Button {
                            copyValue(ip, label: "IP")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 15))
                                .foregroundColor(ImouTheme.primaryBlue)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }

                if let copiedBanner {
                    Section {
                        Label(copiedBanner, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.green)
                    }
                }

                if isProbing {
                    Section("Đang lấy thông số camera…") {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Đang truy vấn Tên, SN, MAC qua DHIP…")
                                .font(.system(size: 14))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                    }
                } else if let dev = device {
                    Section("Thông số thiết bị \(dev.brand.rawValue)") {
                        detailRow("Tên thiết bị", dev.displayName)
                        detailRow("Hãng", dev.brand.rawValue)
                        detailRow("Số seri (SN)", dev.serialNo)
                        detailRow("Địa chỉ MAC", dev.mac.isEmpty ? "—" : dev.mac)
                        detailRow("Địa chỉ IP", dev.ip)
                        detailRow("Trạng thái", dev.isInitialized ? "Đã khởi tạo" : "Chưa khởi tạo")
                        if !dev.version.isEmpty {
                            detailRow("Phiên bản", dev.version)
                        }
                        Button {
                            let summary = """
                            Tên: \(dev.displayName)
                            Hãng: \(dev.brand.rawValue)
                            SN: \(dev.serialNo)
                            MAC: \(dev.mac.isEmpty ? "—" : dev.mac)
                            IP: \(dev.ip)
                            """
                            copyValue(summary, label: "toàn bộ thông số")
                        } label: {
                            Label("Sao chép toàn bộ thông số", systemImage: "doc.on.doc.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(ImouTheme.primaryBlue)
                        }
                    }
                } else if kind == .imou || kind == .dahua {
                    Section {
                        Text("Không nhận được phản hồi thông số chi tiết từ thiết bị này.")
                            .font(.system(size: 14))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    }
                }

                Section("Mật khẩu đăng nhập thiết bị") {
                    HStack(spacing: 8) {
                        if showPassword {
                            TextField("Mật khẩu thiết bị (mặc định admin)", text: $adminPassword)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Mật khẩu thiết bị (mặc định admin)", text: $adminPassword)
                        }
                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section("Thao tác nhanh") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        quickActionButton("Set DDNS", icon: "globe", color: Color(hex: 0x0284C7)) {
                            NotificationCenter.default.post(
                                name: Notification.Name("ConfigScan.OpenDDNSWithDevice"),
                                object: nil,
                                userInfo: [
                                    "ip": resolvedDevice.ip,
                                    "port": resolvedDevice.httpPort,
                                    "username": "admin",
                                    "password": adminPassword
                                ]
                            )
                            dismiss()
                        }

                        quickActionButton("Change IP", icon: "network", color: ImouTheme.primaryBlue) {
                            activeOp = .modifyIP
                        }

                        quickActionButton("Change Port", icon: "arrow.triangle.2.circlepath", color: Color(hex: 0x8B5CF6)) {
                            activeOp = .changePort
                        }

                        quickActionButton(isRebooting ? "Đang Reboot..." : "Reboot", icon: "power", color: ImouTheme.imouOrange) {
                            showRebootConfirm = true
                        }

                        quickActionButton("Check BH", icon: "checkmark.seal.fill", color: Color(hex: 0x13C69A)) {
                            activeOp = .warrantyCheck
                        }
                    }
                    .padding(.vertical, 4)

                    if let opStatusMsg {
                        Text(opStatusMsg)
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.primaryBlue)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Chi tiết IP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .onAppear {
                device = initialDevice
                if adminPassword.isEmpty,
                   let saved = UserDefaults.standard.string(forKey: "ConfigScan.DefaultPassword"),
                   !saved.isEmpty {
                    adminPassword = saved
                }
                if device == nil && (kind == .imou || kind == .dahua) {
                    isProbing = true
                    Task.detached(priority: .userInitiated) {
                        let fetched = DHDiscoverService.probeSingleDevice(ip: ip, timeoutSec: 1.5)
                        await MainActor.run {
                            self.device = fetched
                            self.isProbing = false
                        }
                    }
                }
            }
            .sheet(item: $activeOp) { op in
                NavigationStack {
                    switch op {
                    case .modifyIP:
                        DeviceModifyIPView(
                            devices: [resolvedDevice],
                            password: adminPassword,
                            onDone: { activeOp = nil }
                        )
                    case .changePort:
                        DevicePortConfigView(
                            device: resolvedDevice,
                            password: adminPassword,
                            rpc: nil
                        )
                    case .warrantyCheck:
                        ImouWarrantyCheckView(initialSN: device?.serialNo ?? "")
                    }
                }
            }
            .alert("Khởi động lại thiết bị?", isPresented: $showRebootConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Khởi động lại", role: .destructive) {
                    Task { await performReboot() }
                }
            } message: {
                Text("Thiết bị \(ip) sẽ tạm ngắt kết nối khoảng 30–60 giây.")
            }
        }
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .foregroundColor(ImouTheme.c41TextSecondary)
            Spacer()
            Text(value)
                .foregroundColor(ImouTheme.c40TextPrimary)
                .fontWeight(.medium)
                .textSelection(.enabled)
            if !value.isEmpty && value != "—" {
                Button {
                    copyValue(value, label: title)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.primaryBlue)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 14))
    }

    private func quickActionButton(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 13.5, weight: .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(color))
        }
        .buttonStyle(.plain)
    }

    private func copyValue(_ value: String, label: String) {
        UIPasteboard.general.string = value
        copiedBanner = "Đã sao chép \(label): \(value)"
    }

    private func performReboot() async {
        isRebooting = true
        opStatusMsg = "Đang gửi lệnh khởi động lại tới \(ip)..."
        do {
            let session = try await DahuaRPC2Client.shared.login(
                ip: resolvedDevice.ip,
                port: resolvedDevice.httpPort,
                username: "admin",
                password: adminPassword
            )
            try await DahuaRPC2Client.shared.reboot(rpc: session)
            await MainActor.run {
                opStatusMsg = "Đã gửi lệnh Reboot thành công tới \(ip)."
                isRebooting = false
            }
        } catch {
            await MainActor.run {
                opStatusMsg = "Lỗi Reboot: \(error.localizedDescription)"
                isRebooting = false
            }
        }
    }
}

private struct IPScanSnapshot: Identifiable {
    let id = UUID()
    let index: Int
    let timestamp: Date
    let prefix: String
    let occupiedOctets: Set<Int>
    let deviceKinds: [Int: ScannedDeviceKind]
    let discoveredDevices: [Int: LANDevice]
}

private struct IPScanCompareResult {
    let olderIndex: Int
    let newerIndex: Int
    let newlyOnline: [Int]
    let newlyOffline: [Int]
    let unchangedOnlineCount: Int
    var newlyOnlineKinds: [Int: ScannedDeviceKind]
    var newlyOnlineDevices: [Int: LANDevice]
    var probingOctets: Set<Int>
}

private struct InspectedHostTarget: Identifiable {
    let id = UUID()
    let ip: String
    let kind: ScannedDeviceKind
    let initialDevice: LANDevice?
}

private extension View {
    @ViewBuilder
    func applyScrollBounceBasedOnSize() -> some View {
        if #available(iOS 16.4, *) {
            self.scrollBounceBehavior(.basedOnSize)
        } else {
            self
        }
    }
}

private struct BlinkingStatusDot: View {
    let color: Color
    @State private var isGlowing: Bool = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6.5, height: 6.5)
            .shadow(color: color.opacity(isGlowing ? 0.9 : 0.2), radius: isGlowing ? 3 : 0.5)
            .scaleEffect(isGlowing ? 1.25 : 0.85)
            .opacity(isGlowing ? 1.0 : 0.3)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) {
                    isGlowing = true
                }
            }
    }
}

struct IPScanningResultView: View {
    let prefix: String
    let startOctet: Int
    let endOctet: Int

    @StateObject private var controller = IPGridScannerController()
    @State private var hideOffline: Bool = true
    @State private var onlyCameras: Bool = false
    @State private var inspectedTarget: InspectedHostTarget?
    @State private var scanHistory: [IPScanSnapshot] = []
    @State private var selectedSnapshotIDs: [UUID] = []
    @State private var compareResult: IPScanCompareResult?
    @State private var showSaveArchiveSheet: Bool = false
    @State private var showSearchArchiveSheet: Bool = false

    private var allOctets: [Int] { Array(startOctet...endOctet) }
    private var liveDisplayedOctets: [Int] {
        filterOctets(
            occupiedSet: controller.occupiedOctets,
            kinds: controller.deviceKinds
        )
    }

    private func filterOctets(occupiedSet: Set<Int>, kinds: [Int: ScannedDeviceKind]) -> [Int] {
        if onlyCameras {
            return allOctets.filter { oct in
                guard occupiedSet.contains(oct) else { return false }
                let k = kinds[oct] ?? .other
                return k == .imou || k == .dahua
            }
        }
        return hideOffline ? allOctets.filter { occupiedSet.contains($0) } : allOctets
    }
    private var occupiedCount: Int { controller.occupiedOctets.count }
    private var freeCount: Int { max(0, allOctets.count - occupiedCount) }
    private var imouCameraCount: Int {
        controller.occupiedOctets.filter { controller.deviceKinds[$0] == .imou }.count
    }
    private var dahuaCameraCount: Int {
        controller.occupiedOctets.filter { controller.deviceKinds[$0] == .dahua }.count
    }
    private var totalCameraCount: Int { imouCameraCount + dahuaCameraCount }

    private let occupiedColor = Color(hex: 0x13C69A)
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    private var timeFormatter: DateFormatter {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 10) {
                // Header cố định phía trên (không bị trôi lên trôi xuống)
                VStack(spacing: 10) {
                    // Panel thống kê lần quét hiện tại
                    VStack(spacing: 8) {
                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(occupiedCount)")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(occupiedColor)
                                Text("IP đã dùng")
                                    .font(.system(size: 13))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Rectangle()
                                .fill(ImouTheme.dividerColor)
                                .frame(width: 0.5, height: 34)
                                .padding(.horizontal, 14)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(freeCount)")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                Text("IP khả dụng")
                                    .font(.system(size: 13))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Divider()

                        HStack {
                            Image(systemName: "video.badge.checkmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(ImouTheme.imouOrange)
                            Text("Tổng số camera: \(totalCameraCount)")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Spacer()
                            Text("Imou: \(imouCameraCount) • Dahua: \(dahuaCameraCount)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))

                    // Chú thích Icon + nút Ẩn/Hiện IP offline + Quét lại + So sánh
                    VStack(spacing: 8) {
                        HStack(spacing: 14) {
                            legendItem(.imou)
                            legendItem(.dahua)
                            legendItem(.router)
                            legendItem(.other)
                            Spacer()
                        }

                        Divider()

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    hideOffline.toggle()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: hideOffline ? "eye.slash.fill" : "eye.fill")
                                            .font(.system(size: 11))
                                        Text(hideOffline ? "On" : "On/Off")
                                            .font(.system(size: 11.5, weight: .semibold))
                                    }
                                    .foregroundColor(hideOffline ? .white : ImouTheme.primaryBlue)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule().fill(hideOffline ? ImouTheme.primaryBlue : ImouTheme.primaryBlue.opacity(0.12))
                                    )
                                }

                                HStack(spacing: 5) {
                                    Toggle("Camera", isOn: $onlyCameras)
                                        .toggleStyle(.switch)
                                        .labelsHidden()
                                        .scaleEffect(0.75)
                                        .frame(width: 38, height: 22)
                                        .tint(ImouTheme.imouOrange)
                                    Text("Camera")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(onlyCameras ? ImouTheme.imouOrange : ImouTheme.c40TextPrimary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(onlyCameras ? ImouTheme.imouOrange.opacity(0.14) : ImouTheme.c54Background)
                                )
                                .onTapGesture {
                                    onlyCameras.toggle()
                                }

                                if !scanHistory.isEmpty || !controller.occupiedOctets.isEmpty {
                                    Button {
                                        scanHistory.removeAll()
                                        selectedSnapshotIDs.removeAll()
                                        compareResult = nil
                                        controller.clearAll()
                                    } label: {
                                        Label("Xóa hết", systemImage: "trash")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(ImouTheme.c30Error)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Capsule().fill(ImouTheme.c30Error.opacity(0.12)))
                                    }
                                }

                                if selectedSnapshotIDs.count == 2 {
                                    Button {
                                        runCompare(proxy: proxy)
                                    } label: {
                                        Label("So sánh (2)", systemImage: "arrow.left.arrow.right")
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Capsule().fill(ImouTheme.imouOrange))
                                    }
                                }

                                if !controller.isScanning {
                                    Button {
                                        controller.start(prefix: prefix, startOctet: startOctet, endOctet: endOctet)
                                    } label: {
                                        Label("Quét lại", systemImage: "arrow.clockwise")
                                            .font(.system(size: 11.5, weight: .bold))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Capsule().fill(occupiedColor))
                                    }

                                    if !controller.occupiedOctets.isEmpty || !scanHistory.isEmpty {
                                        Button {
                                            showSaveArchiveSheet = true
                                        } label: {
                                            Label("Lưu DS", systemImage: "square.and.arrow.down")
                                                .font(.system(size: 11.5, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(Capsule().fill(ImouTheme.primaryBlue))
                                        }
                                    }
                                }

                                Button {
                                    showSearchArchiveSheet = true
                                } label: {
                                    Label("Tìm DS", systemImage: "magnifyingglass")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(ImouTheme.primaryBlue)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(ImouTheme.primaryBlue.opacity(0.12)))
                                }
                            }
                        }

                        if scanHistory.count >= 2 && selectedSnapshotIDs.count < 2 {
                            Text("Tick 2 danh sách bên dưới rồi bấm \"So sánh (2)\"")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)

                // Khu vực danh sách kết quả cuộn độc lập bên dưới
                ScrollView {
                    VStack(spacing: 14) {
                        // Danh sách các lần quét đã hoàn thành (cũ ở trên, mới thêm ở dưới)
                        ForEach(scanHistory) { snap in
                            snapshotCard(snap)
                        }

                        // Khung đang quét live (hiển thị bên dưới các list cũ khi đang quét)
                        if controller.isScanning || scanHistory.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text(controller.isScanning
                                         ? "Đang quét Lần #\(scanHistory.count + 1) (\(prefix).X)…"
                                         : "Lần quét #\(scanHistory.count + 1) (\(prefix).X)")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    if controller.isScanning {
                                        Text("\(min(controller.scannedCount, allOctets.count))/\(allOctets.count)")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(ImouTheme.c41TextSecondary)
                                    }
                                }

                                if controller.isScanning {
                                    ProgressView(value: Double(controller.scannedCount), total: Double(max(1, allOctets.count)))
                                        .tint(occupiedColor)
                                }

                                if liveDisplayedOctets.isEmpty {
                                    Text(controller.isScanning ? "Đang tìm IP hoạt động..." : "Chưa có IP nào đang hoạt động.")
                                        .font(.system(size: 13))
                                        .foregroundColor(ImouTheme.c41TextSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 16)
                                } else {
                                    octetGrid(
                                        octets: liveDisplayedOctets,
                                        occupiedSet: controller.occupiedOctets,
                                        kinds: controller.deviceKinds,
                                        devices: controller.discoveredDevices
                                    )
                                }

                                Divider()

                                HStack {
                                    Text("Tổng số camera: \(totalCameraCount)")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    Text("Imou: \(imouCameraCount) • Dahua: \(dahuaCameraCount)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(ImouTheme.c41TextSecondary)
                                }
                            }
                            .padding(15)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                        }

                        // Kết quả so sánh 2 lần quét (luôn nằm ở dưới cùng)
                        if let result = compareResult {
                            compareResultCard(result)
                                .id("compareResultBottom")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .applyScrollBounceBasedOnSize()
            }
        }
        .background(ImouTheme.c54Background.ignoresSafeArea())
        .navigationTitle(controller.isScanning ? "Đang quét…" : "Kết quả quét IP")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if scanHistory.isEmpty && !controller.isScanning {
                controller.start(prefix: prefix, startOctet: startOctet, endOctet: endOctet)
            }
        }
        .onDisappear {
            controller.stop()
        }
        .onChange(of: controller.completedScanToken) { token in
            guard token != nil else { return }
            let newSnapshot = IPScanSnapshot(
                index: scanHistory.count + 1,
                timestamp: Date(),
                prefix: prefix,
                occupiedOctets: controller.occupiedOctets,
                deviceKinds: controller.deviceKinds,
                discoveredDevices: controller.discoveredDevices
            )
            scanHistory.append(newSnapshot)
        }
        .sheet(item: $inspectedTarget) { target in
            ScannedHostDetailSheet(
                ip: target.ip,
                kind: target.kind,
                initialDevice: target.initialDevice
            )
        }
        .sheet(isPresented: $showSaveArchiveSheet) {
            SaveIPScanSheet(
                prefix: prefix,
                items: buildSavedDeviceItems()
            )
        }
        .sheet(isPresented: $showSearchArchiveSheet) {
            SearchIPScanSheet()
        }
    }

    private func buildSavedDeviceItems() -> [SavedIPScanDeviceItem] {
        let occupied = scanHistory.last?.occupiedOctets ?? controller.occupiedOctets
        let kinds = scanHistory.last?.deviceKinds ?? controller.deviceKinds
        let devices = scanHistory.last?.discoveredDevices ?? controller.discoveredDevices

        return occupied.sorted().map { oct in
            let ip = "\(prefix).\(oct)"
            if let dev = devices[oct] {
                return SavedIPScanDeviceItem(
                    ip: dev.ip,
                    serialNo: dev.serialNo,
                    mac: dev.mac,
                    tcpPort: dev.tcpPort,
                    httpPort: dev.httpPort,
                    brand: dev.brand.rawValue,
                    deviceName: dev.displayName
                )
            } else {
                let kind = kinds[oct] ?? .other
                return SavedIPScanDeviceItem(
                    ip: ip,
                    serialNo: "",
                    mac: "",
                    tcpPort: 37777,
                    httpPort: 80,
                    brand: kind.rawValue,
                    deviceName: kind.rawValue
                )
            }
        }
    }

    private func snapshotCard(_ snap: IPScanSnapshot) -> some View {
        let isSelected = selectedSnapshotIDs.contains(snap.id)
        let displayed = filterOctets(occupiedSet: snap.occupiedOctets, kinds: snap.deviceKinds)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    toggleSnapshotSelection(snap.id)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                            .font(.system(size: 18))
                            .foregroundColor(isSelected ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lần quét #\(snap.index) • \(timeFormatter.string(from: snap.timestamp))")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Text("\(snap.prefix).X • \(snap.occupiedOctets.count) IP hoạt động")
                                .font(.system(size: 12))
                                .foregroundColor(occupiedColor)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if isSelected {
                    Text("Đã chọn")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ImouTheme.imouOrange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(ImouTheme.imouOrange.opacity(0.14)))
                }
            }

            if displayed.isEmpty {
                Text("Không có IP nào hoạt động trong lần quét này.")
                    .font(.system(size: 13))
                    .foregroundColor(ImouTheme.c41TextSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                octetGrid(
                    octets: displayed,
                    occupiedSet: snap.occupiedOctets,
                    kinds: snap.deviceKinds,
                    devices: snap.discoveredDevices
                )
            }

            let snapImou = snap.occupiedOctets.filter { snap.deviceKinds[$0] == .imou }.count
            let snapDahua = snap.occupiedOctets.filter { snap.deviceKinds[$0] == .dahua }.count
            Divider()
            HStack {
                Text("Tổng số camera: \(snapImou + snapDahua)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                Spacer()
                Text("Imou: \(snapImou) • Dahua: \(snapDahua)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(ImouTheme.c41TextSecondary)
            }
        }
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isSelected ? ImouTheme.imouOrange : Color.clear, lineWidth: 1.5)
                )
        )
    }

    private func octetGrid(
        octets: [Int],
        occupiedSet: Set<Int>,
        kinds: [Int: ScannedDeviceKind],
        devices: [Int: LANDevice]
    ) -> some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(octets, id: \.self) { octet in
                let isOccupied = occupiedSet.contains(octet)
                let kind = kinds[octet] ?? .other
                Button {
                    if isOccupied {
                        inspectedTarget = InspectedHostTarget(
                            ip: "\(prefix).\(octet)",
                            kind: kind,
                            initialDevice: devices[octet]
                        )
                    }
                } label: {
                    VStack(spacing: 2) {
                        if isOccupied {
                            Image(systemName: kind.iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(kind.tintColor)
                        }
                        Text("\(octet)")
                            .font(.system(size: 12, weight: isOccupied ? .bold : .medium))
                            .foregroundColor(isOccupied ? kind.tintColor : ImouTheme.c41TextSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isOccupied ? kind.bgColor : ImouTheme.c54Background)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(
                                isOccupied ? kind.tintColor : ImouTheme.c54Background,
                                lineWidth: (isOccupied && (kind == .imou || kind == .dahua)) ? 1.5 : 1
                            )
                    )
                    .overlay(alignment: .topTrailing) {
                        if isOccupied && (kind == .imou || kind == .dahua) {
                            BlinkingStatusDot(color: kind.tintColor)
                                .padding(4)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func compareResultCard(_ result: IPScanCompareResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Kết quả so sánh: Lần #\(result.olderIndex) → Lần #\(result.newerIndex)", systemImage: "arrow.left.arrow.right.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(ImouTheme.primaryBlue)
                Spacer()
                Button("Đóng") {
                    compareResult = nil
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(ImouTheme.c41TextSecondary)
            }

            Text("Vẫn hoạt động bình thường: \(result.unchangedOnlineCount) IP")
                .font(.system(size: 12))
                .foregroundColor(ImouTheme.c41TextSecondary)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "arrow.up.circle.fill")
                        .foregroundColor(occupiedColor)
                    Text("IP mới vừa hoạt động (\(result.newlyOnline.count))")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(occupiedColor)
                }
                if result.newlyOnline.isEmpty {
                    Text("Không có IP nào mới hoạt động.")
                        .font(.system(size: 12.5))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                } else {
                    VStack(spacing: 8) {
                        ForEach(result.newlyOnline, id: \.self) { octet in
                            let ip = "\(prefix).\(octet)"
                            let kind = result.newlyOnlineKinds[octet] ?? .other
                            let dev = result.newlyOnlineDevices[octet]
                            let isProbing = result.probingOctets.contains(octet)

                            Button {
                                inspectedTarget = InspectedHostTarget(
                                    ip: ip,
                                    kind: kind,
                                    initialDevice: dev
                                )
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Image(systemName: kind.iconName)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(kind.tintColor)
                                        Text(ip)
                                            .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                            .foregroundColor(ImouTheme.c40TextPrimary)
                                        Spacer()
                                        if isProbing {
                                            ProgressView()
                                                .scaleEffect(0.75)
                                        } else {
                                            Text(kind.rawValue)
                                                .font(.system(size: 10.5, weight: .bold))
                                                .foregroundColor(kind.tintColor)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(kind.bgColor))
                                        }
                                    }

                                    Text("Tên: \(dev?.displayName ?? (isProbing ? "Đang lấy tên..." : kind.rawValue))")
                                        .font(.system(size: 12))
                                        .foregroundColor(ImouTheme.c40TextPrimary)

                                    HStack(spacing: 12) {
                                        Text("SN: \(dev?.serialNo.isEmpty == false ? dev!.serialNo : "—")")
                                        Text("MAC: \(dev?.mac.isEmpty == false ? dev!.mac : "—")")
                                    }
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundColor(ImouTheme.c41TextSecondary)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(ImouTheme.c54Background)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundColor(ImouTheme.c30Error)
                    Text("IP vừa offline (\(result.newlyOffline.count))")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(ImouTheme.c30Error)
                }
                if result.newlyOffline.isEmpty {
                    Text("Không có IP nào bị offline.")
                        .font(.system(size: 12.5))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                } else {
                    Text(result.newlyOffline.map { "\(prefix).\($0)" }.joined(separator: ", "))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundColor(ImouTheme.c30Error)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(ImouTheme.primaryBlue.opacity(0.35), lineWidth: 1.5)
                )
        )
    }

    private func toggleSnapshotSelection(_ id: UUID) {
        if let idx = selectedSnapshotIDs.firstIndex(of: id) {
            selectedSnapshotIDs.remove(at: idx)
        } else {
            if selectedSnapshotIDs.count >= 2 {
                selectedSnapshotIDs.removeFirst()
            }
            selectedSnapshotIDs.append(id)
        }
    }

    private func runCompare(proxy: ScrollViewProxy) {
        let picked = scanHistory
            .filter { selectedSnapshotIDs.contains($0.id) }
            .sorted { $0.index < $1.index }
        guard picked.count == 2 else { return }
        let older = picked[0]
        let newer = picked[1]

        let newlyOnline = newer.occupiedOctets.subtracting(older.occupiedOctets).sorted()
        let newlyOffline = older.occupiedOctets.subtracting(newer.occupiedOctets).sorted()
        let unchanged = older.occupiedOctets.intersection(newer.occupiedOctets).count

        var devicesMap: [Int: LANDevice] = [:]
        var kindsMap: [Int: ScannedDeviceKind] = [:]
        var needProbe: [Int] = []
        for oct in newlyOnline {
            if let dev = newer.discoveredDevices[oct] {
                devicesMap[oct] = dev
                kindsMap[oct] = (dev.brand == .imou) ? .imou : .dahua
            } else {
                kindsMap[oct] = newer.deviceKinds[oct] ?? .other
                needProbe.append(oct)
            }
        }

        compareResult = IPScanCompareResult(
            olderIndex: older.index,
            newerIndex: newer.index,
            newlyOnline: newlyOnline,
            newlyOffline: newlyOffline,
            unchangedOnlineCount: unchanged,
            newlyOnlineKinds: kindsMap,
            newlyOnlineDevices: devicesMap,
            probingOctets: Set(needProbe)
        )

        for oct in needProbe {
            let ip = "\(prefix).\(oct)"
            Task.detached(priority: .userInitiated) {
                let fetched = DHDiscoverService.probeSingleDevice(ip: ip, timeoutSec: 1.0)
                await MainActor.run {
                    guard var current = compareResult,
                          current.olderIndex == older.index,
                          current.newerIndex == newer.index else { return }
                    current.probingOctets.remove(oct)
                    if let dev = fetched {
                        current.newlyOnlineDevices[oct] = dev
                        current.newlyOnlineKinds[oct] = (dev.brand == .imou) ? .imou : .dahua
                    }
                    compareResult = current
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation {
                proxy.scrollTo("compareResultBottom", anchor: .bottom)
            }
        }
    }

    private func legendItem(_ kind: ScannedDeviceKind) -> some View {
        HStack(spacing: 4) {
            Image(systemName: kind.iconName)
                .font(.system(size: 11))
                .foregroundColor(kind.tintColor)
            Text(kind.rawValue)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(ImouTheme.c40TextPrimary)
        }
    }
}

// MARK: - 2. Công cụ tính công suất (Capacity Calculator)
struct CapacityCalculatorView: View {
    @State private var channelCount: Int = 4
    @State private var resolutionIndex: Int = 1 // 1080P
    @State private var codecIndex: Int = 1 // H.265
    @State private var bitrateKbps: Double = 2048
    @State private var days: Int = 7
    @State private var hoursPerDay: Int = 24

    private let resolutions = ["720P (1MP)", "1080P (2MP)", "3MP / 4MP (2K)", "5MP", "8MP (4K)"]
    private let defaultBitrates: [Double] = [1024, 2048, 3072, 4096, 6144]
    private let codecs = ["H.264", "H.265", "Smart H.265"]
    private let codecFactors: [Double] = [1.0, 0.65, 0.5]

    private var effectiveBitrateKbps: Double {
        bitrateKbps * codecFactors[codecIndex]
    }

    private var totalGigabytes: Double {
        // (kbps / 8) KB/s * 3600 * hoursPerDay * days * channels / 1024 / 1024
        let kbPerSecond = effectiveBitrateKbps / 8.0
        let totalSeconds = Double(hoursPerDay) * 3600.0 * Double(days)
        let totalKB = kbPerSecond * totalSeconds * Double(channelCount)
        return totalKB / (1024.0 * 1024.0)
    }

    private var totalTerabytes: Double {
        totalGigabytes / 1024.0
    }

    var body: some View {
        Form {
            Section("Kết quả ước tính") {
                VStack(spacing: 8) {
                    Text(totalTerabytes >= 1.0
                         ? String(format: "%.2f TB", totalTerabytes)
                         : String(format: "%.1f GB", totalGigabytes))
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(ImouTheme.imouOrange)

                    Text("Tổng dung lượng lưu trữ cần thiết (\(channelCount) kênh • \(days) ngày)")
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }

            Section("Thông số camera") {
                Stepper("Số kênh: \(channelCount)", value: $channelCount, in: 1...64)

                Picker("Độ phân giải", selection: $resolutionIndex) {
                    ForEach(0..<resolutions.count, id: \.self) { i in
                        Text(resolutions[i]).tag(i)
                    }
                }
                .onChange(of: resolutionIndex) { idx in
                    bitrateKbps = defaultBitrates[idx]
                }

                Picker("Chuẩn nén", selection: $codecIndex) {
                    ForEach(0..<codecs.count, id: \.self) { i in
                        Text(codecs[i]).tag(i)
                    }
                }

                VStack(alignment: .leading) {
                    HStack {
                        Text("Tốc độ bit (kb/s)")
                        Spacer()
                        Text("\(Int(bitrateKbps)) kbps")
                            .foregroundColor(ImouTheme.primaryBlue)
                    }
                    Slider(value: $bitrateKbps, in: 256...16384, step: 128)
                        .tint(ImouTheme.imouOrange)
                }
            }

            Section("Thời gian lưu trữ") {
                Stepper("Số ngày lưu trữ: \(days) ngày", value: $days, in: 1...365)
                Stepper("Số giờ ghi hình / ngày: \(hoursPerDay) giờ", value: $hoursPerDay, in: 1...24)
            }
        }
        .navigationTitle("Công cụ tính công suất")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3. Công cụ tính toán mạng con IP (Subnet Calculator)
struct SubnetCalculatorView: View {
    @State private var ipInput: String = NetworkInterfaceHelper.currentWiFiInfo().ipAddress
    @State private var cidr: Int = 24

    private var maskInt: UInt32 {
        cidr == 0 ? 0 : (0xFFFFFFFF << (32 - cidr))
    }

    private var maskString: String {
        NetworkInterfaceHelper.uint32ToIPv4(maskInt)
    }

    private var wildcardString: String {
        NetworkInterfaceHelper.uint32ToIPv4(~maskInt)
    }

    private var networkString: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput) else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4(ip & maskInt)
    }

    private var broadcastString: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput) else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4((ip & maskInt) | (~maskInt))
    }

    private var firstHost: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput), cidr < 31 else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4((ip & maskInt) + 1)
    }

    private var lastHost: String {
        guard let ip = NetworkInterfaceHelper.ipv4ToUInt32(ipInput), cidr < 31 else { return "—" }
        return NetworkInterfaceHelper.uint32ToIPv4(((ip & maskInt) | (~maskInt)) - 1)
    }

    private var usableHosts: String {
        if cidr >= 31 { return cidr == 32 ? "1" : "2" }
        let count = (UInt64(1) << (32 - cidr)) - 2
        return "\(count)"
    }

    var body: some View {
        Form {
            Section("Đầu vào") {
                HStack {
                    Text("Địa chỉ IP")
                    Spacer()
                    IPSegmentInputView(ipAddress: $ipInput)
                }
                Stepper("CIDR: /\(cidr)", value: $cidr, in: 8...32)
            }

            Section("Kết quả mạng con") {
                resultRow("Mặt nạ mạng", maskString)
                resultRow("Địa chỉ mạng (Network)", networkString)
                resultRow("Địa chỉ Broadcast", broadcastString)
                resultRow("Host khả dụng đầu", firstHost)
                resultRow("Host khả dụng cuối", lastHost)
                resultRow("Số lượng Host khả dụng", usableHosts)
                resultRow("Wildcard Mask", wildcardString)
            }
        }
        .navigationTitle("Công cụ tính toán mạng con IP")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func resultRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundColor(ImouTheme.c41TextSecondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .foregroundColor(ImouTheme.c40TextPrimary)
                .textSelection(.enabled)
        }
        .font(.system(size: 14))
    }
}

// MARK: - 4. Ping Tool
struct PingToolView: View {
    @State private var hostInput: String = "192.168.1.1"
    @State private var portInput: Int = 80
    @State private var pingCount: Int = 4
    @State private var isRunning: Bool = false
    @State private var logs: [String] = []
    @State private var latencies: [Double] = []
    @State private var failedCount: Int = 0
    @State private var pingTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                HStack {
                    Text("Địa chỉ IP / Host")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    TextField("192.168.1.1", text: $hostInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 170)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(ImouTheme.c54Background))
                }

                HStack {
                    Stepper("Số gói: \(pingCount)", value: $pingCount, in: 1...20)
                }

                Button(isRunning ? "Dừng Ping" : "Bắt đầu Ping") {
                    if isRunning {
                        stopPing()
                    } else {
                        startPing()
                    }
                }
                .buttonStyle(ImouPrimaryButtonStyle())
            }
            .padding(16)
            .background(Color.white)

            if !latencies.isEmpty || failedCount > 0 {
                HStack(spacing: 12) {
                    statBox("Min", String(format: "%.1f ms", latencies.min() ?? 0))
                    statBox("Avg", String(format: "%.1f ms", latencies.isEmpty ? 0 : latencies.reduce(0, +) / Double(latencies.count)))
                    statBox("Max", String(format: "%.1f ms", latencies.max() ?? 0))
                    statBox("Mất gói", "\(failedCount)/\(latencies.count + failedCount)")
                }
                .padding(.horizontal, 16)
            }

            List(logs, id: \.self) { line in
                Text(line)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(line.contains("Timeout") ? ImouTheme.c30Error : ImouTheme.c40TextPrimary)
            }
            .listStyle(.plain)
        }
        .background(ImouTheme.c54Background)
        .navigationTitle("Ping")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { stopPing() }
    }

    private func statBox(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(ImouTheme.c41TextSecondary)
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(ImouTheme.c40TextPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
    }

    private func startPing() {
        stopPing()
        logs = []
        latencies = []
        failedCount = 0
        isRunning = true

        let target = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = pingCount
        let port = UInt16(portInput)

        pingTask = Task.detached(priority: .userInitiated) {
            for seq in 1...count {
                if Task.isCancelled { break }
                let start = Date()
                let ok = tcpConnect(ip: target, port: port, timeoutMs: 1500)
                let ms = Date().timeIntervalSince(start) * 1000.0
                await MainActor.run {
                    if ok {
                        latencies.append(ms)
                        logs.append(String(format: "#%d %@:%d — %.1f ms", seq, target, port, ms))
                    } else {
                        failedCount += 1
                        logs.append("#\(seq) \(target):\(port) — Timeout")
                    }
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            await MainActor.run { isRunning = false }
        }
    }

    private func stopPing() {
        pingTask?.cancel()
        pingTask = nil
        isRunning = false
    }
}

// MARK: - 5. Mạng WiFi (Wi-Fi Check)
struct WifiCheckView: View {
    @State private var localInfo = NetworkInterfaceHelper.currentWiFiInfo()
    @State private var isTesting: Bool = false
    @State private var pingMs: Double?
    @State private var downloadMbps: Double?
    @State private var uploadMbps: Double?
    @State private var qualityText: String = "Nhấn kiểm tra để đánh giá chất lượng mạng Wi-Fi."

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    Image(systemName: "wifi")
                        .font(.system(size: 46))
                        .foregroundColor(ImouTheme.primaryBlue)

                    Text("IP hiện tại: \(localInfo.ipAddress)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(ImouTheme.c40TextPrimary)

                    Text("Mặt nạ mạng: \(localInfo.subnetMask)")
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))

                HStack(spacing: 12) {
                    metricCard("Ping", pingMs.map { String(format: "%.0f ms", $0) } ?? "—")
                    metricCard("Tải về", downloadMbps.map { String(format: "%.1f Mbps", $0) } ?? "—")
                    metricCard("Tải lên", uploadMbps.map { String(format: "%.1f Mbps", $0) } ?? "—")
                }

                Text(qualityText)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(ImouTheme.c40TextPrimary)
                    .multilineTextAlignment(.center)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))

                Button(isTesting ? "Đang kiểm tra…" : "Bắt đầu kiểm tra") {
                    runWifiTest()
                }
                .buttonStyle(ImouPrimaryButtonStyle(isEnabled: !isTesting))
                .disabled(isTesting)
            }
            .padding(16)
        }
        .background(ImouTheme.c54Background.ignoresSafeArea())
        .navigationTitle("Mạng WiFi")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func metricCard(_ title: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(ImouTheme.c41TextSecondary)
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(ImouTheme.primaryBlue)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
    }

    private func runWifiTest() {
        localInfo = NetworkInterfaceHelper.currentWiFiInfo()
        isTesting = true
        qualityText = "Việc kiểm tra đang diễn ra, vui lòng kiên nhẫn chờ đợi…"

        Task.detached(priority: .userInitiated) {
            // 1. Đo Ping tới gateway hoặc 1.1.1.1
            let gatewayIP = "\(localInfo.prefix).1"
            let t0 = Date()
            _ = tcpConnect(ip: gatewayIP, port: 80, timeoutMs: 1200)
            let rtt = Date().timeIntervalSince(t0) * 1000.0
            await MainActor.run { pingMs = rtt }

            // 2. Đo tốc độ tải về nhanh
            var dlSpeed = 0.0
            if let url = URL(string: "https://speed.cloudflare.com/__down?bytes=2000000") {
                let start = Date()
                if let (data, _) = try? await URLSession.shared.data(from: url) {
                    let elapsed = max(0.05, Date().timeIntervalSince(start))
                    dlSpeed = (Double(data.count) * 8.0) / elapsed / 1_000_000.0
                }
            }

            // 3. Đo tốc độ tải lên nhanh
            var ulSpeed = 0.0
            if let url = URL(string: "https://speed.cloudflare.com/__up") {
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                let payload = Data(repeating: 0x55, count: 512_000)
                let start = Date()
                if let (_, resp) = try? await URLSession.shared.upload(for: req, from: payload),
                   (resp as? HTTPURLResponse)?.statusCode == 200 {
                    let elapsed = max(0.05, Date().timeIntervalSince(start))
                    ulSpeed = (Double(payload.count) * 8.0) / elapsed / 1_000_000.0
                }
            }

            await MainActor.run {
                downloadMbps = dlSpeed
                uploadMbps = ulSpeed
                isTesting = false
                if dlSpeed >= 15 && rtt < 60 {
                    qualityText = "Mạng Wi-Fi ổn định, phù hợp để lắp đặt và xem camera mượt mà."
                } else if dlSpeed > 0 {
                    qualityText = "Mạng yếu, khuyến nghị tối ưu hóa mạng hoặc di chuyển đến gần bộ định tuyến hơn."
                } else {
                    qualityText = "Không có kết nối Internet, chỉ hoạt động trong mạng LAN cục bộ."
                }
            }
        }
    }
}

// MARK: - Helper TCP Connect Non-blocking
func tcpConnect(ip: String, port: UInt16, timeoutMs: Int32) -> Bool {
    let sock = socket(AF_INET, SOCK_STREAM, 0)
    guard sock >= 0 else { return false }
    defer { close(sock) }

    let flags = fcntl(sock, F_GETFL, 0)
    _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = port.bigEndian
    guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else {
        return false
    }

    let res = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }

    if res == 0 { return true }
    if errno != EINPROGRESS { return false }

    var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
    let pollRes = poll(&pfd, 1, timeoutMs)
    if pollRes <= 0 { return false }

    var soError: Int32 = 0
    var len = socklen_t(MemoryLayout<Int32>.size)
    getsockopt(sock, SOL_SOCKET, SO_ERROR, &soError, &len)
    return soError == 0
}
