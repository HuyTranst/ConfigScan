import SwiftUI
import UIKit

struct DeviceDetailView: View {
    @EnvironmentObject var store: ConfigToolStore
    let device: DiscoveredDevice

    @State private var username: String = "admin"
    @State private var password: String = ""
    @State private var isAuthenticating: Bool = false
    @State private var authStatusMessage: String?
    @State private var storageDisks: [StorageDiskInfo] = []
    @State private var snapshotImage: UIImage?
    @State private var isPreviewing: Bool = false
    @State private var previewTask: Task<Void, Never>?

    @State private var activeTool: QuickToolDestination?
    @State private var showRebootAlert: Bool = false
    @State private var toastMessage: String?

    var currentDevice: DiscoveredDevice {
        store.devices.first(where: { $0.id == device.id }) ?? device
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                livePreviewCard
                authCard
                overviewCard
                actionsGridCard
                if !storageDisks.isEmpty {
                    storageCard
                }
            }
            .padding(14)
        }
        .background(DoLynkTheme.background.ignoresSafeArea())
        .navigationTitle(currentDevice.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if let toast = toastMessage {
                Text(toast)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(20)
                    .padding(.bottom, 20)
            }
        }
        .onAppear {
            username = currentDevice.username.isEmpty ? "admin" : currentDevice.username
            password = currentDevice.password
            if password.isEmpty, let firstPreset = store.presetPasswords.first {
                password = firstPreset.password
            }
            autoAuthenticateIfNeeded()
        }
        .onDisappear {
            stopPreview()
        }
        .sheet(item: $activeTool) { tool in
            switch tool {
            case .activate: BatchActivateView(targetDevices: [currentDevice])
            case .modifyIP: BatchModifyIPView(targetDevices: [currentDevice])
            case .modifyPassword: ModifyPasswordView(targetDevices: [currentDevice])
            case .timeSync: TimeSyncView(targetDevices: [currentDevice])
            case .encode: EncodeConfigView(targetDevices: [currentDevice])
            case .osd: OSDConfigView(targetDevices: [currentDevice])
            case .nightVision: NightVisionConfigView(targetDevices: [currentDevice])
            case .ping: PingToolView(initialHost: currentDevice.ip)
            case .speedTest: NetworkSpeedTestView(devices: [currentDevice])
            case .restore: FactoryResetView(targetDevices: [currentDevice])
            case .warrantyCheck(let sn): CTWarrantyCheckView(initialSN: sn)
            default: EmptyView()
            }
        }
        .alert("Khởi động lại thiết bị?", isPresented: $showRebootAlert) {
            Button("Hủy", role: .cancel) {}
            Button("Khởi động lại", role: .destructive) {
                Task { await rebootDevice() }
            }
        } message: {
            Text("Thiết bị \(currentDevice.ip) sẽ tạm ngắt kết nối trong khoảng 30-60 giây.")
        }
    }

    // MARK: - Live Preview Card

    private var livePreviewCard: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black)
                    .frame(height: 200)

                if let img = snapshotImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 200)
                        .cornerRadius(12)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: isPreviewing ? "video.fill" : "play.circle.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.white.opacity(0.85))
                        Text(isPreviewing ? "Đang tải luồng xem trước..." : "Chạm để xem trước LAN")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
            }
            .onTapGesture {
                if isPreviewing { stopPreview() } else { startPreview() }
            }

            HStack {
                Button {
                    if isPreviewing { stopPreview() } else { startPreview() }
                } label: {
                    Label(isPreviewing ? "Dừng xem" : "Xem trước (Snapshot)", systemImage: isPreviewing ? "stop.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(isPreviewing ? DoLynkTheme.dangerRed : DoLynkTheme.primaryBlue)
                        .cornerRadius(8)
                }

                Spacer()

                Button {
                    let rtsp = "rtsp://\(username):\(password)@\(currentDevice.ip):\(currentDevice.rtspPort)/cam/realmonitor?channel=1&subtype=0"
                    UIPasteboard.general.string = rtsp
                    showToast("Đã sao chép link RTSP")
                } label: {
                    Label("Copy RTSP", systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DoLynkTheme.primaryBlue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(DoLynkTheme.primaryBlue.opacity(0.1))
                        .cornerRadius(8)
                }
            }
        }
        .padding(12)
        .doLynkCard()
    }

    // MARK: - Auth Card

    private var authCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Xác thực thiết bị")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(DoLynkTheme.textPrimary)
                Spacer()
                if currentDevice.isAuthenticated {
                    Label("Đã kết nối", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(DoLynkTheme.successGreen)
                }
            }

            HStack(spacing: 8) {
                TextField("Tài khoản", text: $username)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                DoLynkPasswordField(placeholder: "Mật khẩu", text: $password, roundedBorder: true)
                Button {
                    Task { await testLogin() }
                } label: {
                    if isAuthenticating {
                        ProgressView()
                            .frame(width: 68, height: 34)
                    } else {
                        Text("Kết nối")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 68, height: 34)
                            .background(DoLynkTheme.primaryBlue)
                            .cornerRadius(8)
                    }
                }
                .disabled(isAuthenticating)
            }

            if let msg = authStatusMessage {
                Text(msg)
                    .font(.system(size: 12))
                    .foregroundColor(currentDevice.isAuthenticated ? DoLynkTheme.successGreen : DoLynkTheme.dangerRed)
            }
        }
        .padding(14)
        .doLynkCard()
    }

    // MARK: - Overview Card

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Thông tin tổng quan")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(DoLynkTheme.textPrimary)

            infoRow("Hãng / Loại", "\(currentDevice.brand.rawValue) • \(currentDevice.category.rawValue)")
            infoRow("Model", currentDevice.deviceType.isEmpty ? currentDevice.displayName : currentDevice.deviceType)
            infoRow("Serial (SN)", currentDevice.serialNo, copyable: true)
            infoRow("Địa chỉ IP", currentDevice.ip, copyable: true)
            infoRow("Subnet Mask", currentDevice.subnetMask)
            infoRow("Gateway", currentDevice.gateway.isEmpty ? "-" : currentDevice.gateway)
            infoRow("DHCP", currentDevice.dhcpEnabled ? "Đang bật" : "IP tĩnh")
            infoRow("MAC", currentDevice.mac.isEmpty ? "-" : currentDevice.mac, copyable: !currentDevice.mac.isEmpty)
            infoRow("Firmware", currentDevice.firmwareVersion.isEmpty ? "-" : currentDevice.firmwareVersion)
            infoRow("Cổng (TCP / HTTP / RTSP)", "\(currentDevice.tcpPort) / \(currentDevice.httpPort) / \(currentDevice.rtspPort)")
        }
        .padding(14)
        .doLynkCard()
    }

    private func infoRow(_ label: String, _ value: String, copyable: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(DoLynkTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(DoLynkTheme.textPrimary)
            if copyable {
                Button {
                    UIPasteboard.general.string = value
                    showToast("Đã sao chép \(value)")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 12))
                        .foregroundColor(DoLynkTheme.primaryBlue)
                }
            }
        }
    }

    // MARK: - Actions Grid

    private var actionsGridCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cấu hình thiết bị")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(DoLynkTheme.textPrimary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                if !currentDevice.isInitialized {
                    actionCell("Kích hoạt", "checkmark.shield.fill", DoLynkTheme.primaryBlue) { activeTool = .activate }
                }
                actionCell("Sửa IP", "network", Color(hex: 0x0EA5E9)) { activeTool = .modifyIP }
                actionCell("Đổi mật khẩu", "key.fill", DoLynkTheme.warningOrange) { activeTool = .modifyPassword }
                actionCell("Đồng bộ giờ", "clock.arrow.2.circlepath", DoLynkTheme.successGreen) { activeTool = .timeSync }
                actionCell("Mã hóa Video", "film.stack.fill", Color(hex: 0x6366F1)) { activeTool = .encode }
                actionCell("Cấu hình OSD", "textformat.abc", Color(hex: 0x8B5CF6)) { activeTool = .osd }
                actionCell("Ban đêm", "moon.stars.fill", Color(hex: 0x1E293B)) { activeTool = .nightVision }
                actionCell("Ping", "waveform.path.ecg", Color(hex: 0x14B8A6)) { activeTool = .ping }
                actionCell("Set DDNS", "globe", Color(hex: 0x0284C7)) {
                    NotificationCenter.default.post(
                        name: Notification.Name("ConfigScan.OpenDDNSWithDevice"),
                        object: nil,
                        userInfo: [
                            "ip": currentDevice.ip,
                            "port": currentDevice.httpPort,
                            "username": username.isEmpty ? "admin" : username,
                            "password": password
                        ]
                    )
                    showToast("Đang chuyển \(currentDevice.ip) sang Tùy chỉnh tên miền...")
                }
                actionCell("Check BH", "checkmark.seal.fill", Color(hex: 0x059669)) { activeTool = .warrantyCheck(currentDevice.serialNo) }
                actionCell("Khởi động lại", "power", DoLynkTheme.warningOrange) { showRebootAlert = true }
                actionCell("Khôi phục gốc", "arrow.counterclockwise.circle.fill", DoLynkTheme.dangerRed) { activeTool = .restore }
            }
        }
        .padding(14)
        .doLynkCard()
    }

    private func actionCell(_ title: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(color)
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.12))
                    .cornerRadius(10)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(DoLynkTheme.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(DoLynkTheme.background)
            .cornerRadius(10)
        }
    }

    // MARK: - Storage Card

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lưu trữ (HDD / Thẻ nhớ)")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(DoLynkTheme.textPrimary)

            ForEach(storageDisks) { disk in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(disk.name)
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(disk.status)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(DoLynkTheme.successGreen)
                    }
                    ProgressView(value: disk.totalGB > 0 ? disk.usedGB / disk.totalGB : 0)
                        .tint(DoLynkTheme.primaryBlue)
                    Text(String(format: "Đã dùng %.1f GB / %.1f GB", disk.usedGB, disk.totalGB))
                        .font(.system(size: 11))
                        .foregroundColor(DoLynkTheme.textSecondary)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(14)
        .doLynkCard()
    }

    // MARK: - Logic

    private func autoAuthenticateIfNeeded() {
        guard currentDevice.isInitialized else { return }
        Task {
            if let (sid, u, p) = try? await store.resolveSession(for: currentDevice) {
                await MainActor.run {
                    username = u
                    password = p
                    authStatusMessage = "Đã tự động xác thực bằng mật khẩu lưu sẵn"
                }
                if let disks = try? await DahuaRPC2Service.shared.fetchStorageInfo(ip: currentDevice.ip, port: currentDevice.httpPort, sessionId: sid) {
                    await MainActor.run { storageDisks = disks }
                }
            }
        }
    }

    private func testLogin() async {
        isAuthenticating = true
        defer { isAuthenticating = false }
        do {
            let sid = try await DahuaRPC2Service.shared.login(ip: currentDevice.ip, port: currentDevice.httpPort, username: username, password: password)
            store.updateDeviceCredentials(id: currentDevice.id, username: username, password: password, authenticated: true)
            authStatusMessage = "Kết nối RPC2 thành công"
            if let disks = try? await DahuaRPC2Service.shared.fetchStorageInfo(ip: currentDevice.ip, port: currentDevice.httpPort, sessionId: sid) {
                storageDisks = disks
            }
        } catch {
            store.updateDeviceCredentials(id: currentDevice.id, username: username, password: password, authenticated: false)
            authStatusMessage = error.localizedDescription
        }
    }

    private func startPreview() {
        isPreviewing = true
        previewTask?.cancel()
        previewTask = Task {
            while !Task.isCancelled && isPreviewing {
                if let data = await DahuaRPC2Service.shared.fetchSnapshot(
                    ip: currentDevice.ip,
                    port: currentDevice.httpPort,
                    username: username,
                    password: password
                ), let img = UIImage(data: data) {
                    await MainActor.run { snapshotImage = img }
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func stopPreview() {
        isPreviewing = false
        previewTask?.cancel()
        previewTask = nil
    }

    private func rebootDevice() async {
        do {
            let (sid, _, _) = try await store.resolveSession(for: currentDevice, overrideUsername: username, overridePassword: password)
            try await DahuaRPC2Service.shared.rebootDevice(ip: currentDevice.ip, port: currentDevice.httpPort, sessionId: sid)
            showToast("Đã gửi lệnh khởi động lại")
        } catch {
            showToast("Lỗi: \(error.localizedDescription)")
        }
    }

    private func showToast(_ text: String) {
        toastMessage = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if toastMessage == text { toastMessage = nil }
        }
    }
}
