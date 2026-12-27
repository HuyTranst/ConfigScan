import SwiftUI

// MARK: - 1. Format thẻ nhớ / Lưu trữ

struct StorageFormatView: View {
    let rpc: RPC2Session?

    @State private var storageItems: [ImouStorageItem] = []
    @State private var isLoading: Bool = true
    @State private var isFormatting: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?
    @State private var pendingFormatItem: ImouStorageItem?

    var body: some View {
        List {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang kiểm tra thẻ nhớ / ổ lưu trữ…")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            } else if storageItems.isEmpty {
                Text("Không tìm thấy thẻ nhớ hoặc ổ cứng trên thiết bị.")
                    .font(.system(size: 14))
                    .foregroundColor(ImouTheme.c41TextSecondary)
            } else {
                ForEach(storageItems) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "sdcard.fill")
                                .foregroundColor(ImouTheme.imouOrange)
                            Text(item.name)
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text(item.status)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(item.status.lowercased() == "normal" ? ImouTheme.successGreen : ImouTheme.primaryBlue)
                        }

                        Text(String(format: "Loại: %@ • Đã dùng: %.2f GB / %.2f GB", item.type, item.usedGB, item.totalGB))
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        Button(role: .destructive) {
                            pendingFormatItem = item
                        } label: {
                            HStack {
                                Spacer()
                                if isFormatting { ProgressView() }
                                Text(isFormatting ? "Đang format…" : "Format thẻ nhớ này")
                                    .font(.system(size: 14, weight: .semibold))
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .disabled(isFormatting || rpc == nil)
                    }
                    .padding(.vertical, 4)
                }
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }
        }
        .navigationTitle("Format thẻ nhớ")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Tải lại") { loadStorage() }
                    .disabled(isLoading || isFormatting)
            }
        }
        .onAppear { loadStorage() }
        .alert("Xác nhận Format thẻ nhớ", isPresented: Binding(
            get: { pendingFormatItem != nil },
            set: { if !$0 { pendingFormatItem = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingFormatItem = nil }
            Button("Format ngay", role: .destructive) {
                if let item = pendingFormatItem {
                    performFormat(item: item)
                }
                pendingFormatItem = nil
            }
        } message: {
            Text("Toàn bộ video ghi hình trên \(pendingFormatItem?.name ?? "thẻ nhớ") sẽ bị xóa vĩnh viễn và không thể khôi phục.")
        }
    }

    private func loadStorage() {
        guard let rpc else {
            isLoading = false
            errorMsg = "Chưa có phiên đăng nhập thiết bị."
            return
        }
        isLoading = true
        errorMsg = nil
        Task {
            do {
                let items = try await DahuaRPC2Client.shared.fetchStorageList(rpc: rpc)
                await MainActor.run {
                    self.storageItems = items
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMsg = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    private func performFormat(item: ImouStorageItem) {
        guard let rpc else { return }
        isFormatting = true
        statusMsg = nil
        errorMsg = nil
        Task {
            do {
                try await DahuaRPC2Client.shared.formatStorage(rpc: rpc, storageName: item.name)
                await MainActor.run {
                    self.isFormatting = false
                    self.statusMsg = "Đã gửi lệnh Format \(item.name) thành công."
                    loadStorage()
                }
            } catch {
                await MainActor.run {
                    self.isFormatting = false
                    self.errorMsg = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 2. Connect / Đổi Port (37777 / HTTP 80 / RTSP 554)

struct DevicePortConfigView: View {
    let device: LANDevice
    let password: String
    let rpc: RPC2Session?

    @State private var tcpPortText: String = "37777"
    @State private var httpPortText: String = "80"
    @State private var rtspPortText: String = "554"
    @State private var isLoading: Bool = false
    @State private var isSaving: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?

    var body: some View {
        Form {
            Section("Thiết bị") {
                HStack {
                    Text(device.displayName)
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(device.ip)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(ImouTheme.primaryBlue)
                }
            }

            Section {
                HStack {
                    Text("Cổng TCP (mặc định 37777)")
                    Spacer()
                    TextField("37777", text: $tcpPortText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                HStack {
                    Text("Cổng HTTP (mặc định 80)")
                    Spacer()
                    TextField("80", text: $httpPortText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                HStack {
                    Text("Cổng RTSP (mặc định 554)")
                    Spacer()
                    TextField("554", text: $rtspPortText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
            } header: {
                Text("Connect / Cấu hình Port")
            } footer: {
                Text("Thử tự động 3 phương pháp: HTTP RPC2 -> HTTP CGI -> DHIP UDP 37810.")
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }

            Section {
                Button {
                    savePorts()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving { ProgressView() }
                        Text(isSaving ? "Đang đổi Port…" : "Lưu & Đổi Port")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                    }
                }
                .disabled(isSaving || isLoading)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Connect (Đổi Port)")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Load") { loadPorts() }
                    .disabled(isLoading || isSaving)
            }
        }
        .onAppear {
            tcpPortText = "\(device.tcpPort > 0 ? device.tcpPort : 37777)"
            httpPortText = "\(device.httpPort > 0 ? device.httpPort : 80)"
            rtspPortText = "554"
            loadPorts()
        }
    }

    private func loadPorts() {
        guard let rpc else { return }
        isLoading = true
        Task {
            let cfg = await DahuaRPC2Client.shared.getPortConfig(rpc: rpc)
            await MainActor.run {
                self.tcpPortText = "\(cfg.tcpPort)"
                self.httpPortText = "\(cfg.httpPort)"
                self.rtspPortText = "\(cfg.rtspPort)"
                self.isLoading = false
            }
        }
    }

    private func savePorts() {
        guard let tcp = Int(tcpPortText), (1...65535).contains(tcp),
              let http = Int(httpPortText), (1...65535).contains(http),
              let rtsp = Int(rtspPortText), (1...65535).contains(rtsp) else {
            errorMsg = "Giá trị Port phải nằm trong khoảng 1 – 65535."
            return
        }

        isSaving = true
        statusMsg = nil
        errorMsg = nil

        Task {
            var resolvedRpc = rpc
            var createdTempSession = false
            if resolvedRpc == nil {
                resolvedRpc = try? await DahuaRPC2Client.shared.login(ip: device.ip, port: device.httpPort, password: password)
                createdTempSession = resolvedRpc != nil
            }
            if let activeRpc = resolvedRpc {
                do {
                    let methodUsed = try await DahuaRPC2Client.shared.setPortConfig(
                        rpc: activeRpc,
                        password: password,
                        tcpPort: tcp,
                        httpPort: http,
                        rtspPort: rtsp
                    )
                    if createdTempSession { await DahuaRPC2Client.shared.logout(rpc: activeRpc) }
                    await MainActor.run {
                        self.isSaving = false
                        self.statusMsg = "Đổi Port thành công (\(methodUsed)). TCP=\(tcp), HTTP=\(http), RTSP=\(rtsp)."
                    }
                    return
                } catch {
                    if createdTempSession { await DahuaRPC2Client.shared.logout(rpc: activeRpc) }
                }
            }

            let (ok, msg) = await DHDiscoverService.modifyDevicePortViaDHIP(
                device: device,
                password: password,
                tcpPort: tcp,
                httpPort: http,
                rtspPort: rtsp
            )
            await MainActor.run {
                self.isSaving = false
                if ok {
                    self.statusMsg = "Đổi Port thành công (PP3: DHIP 37810). TCP=\(tcp), HTTP=\(http), RTSP=\(rtsp)."
                } else {
                    self.errorMsg = msg ?? "Không thể đổi Port qua RPC2, CGI và DHIP."
                }
            }
        }
    }
}

// MARK: - 3. Tự động bảo trì (AutoMaintain)

struct AutoMaintainView: View {
    let rpc: RPC2Session?

    @State private var config = ImouAutoMaintainConfig()
    @State private var isLoading: Bool = true
    @State private var isSaving: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?

    private let dayOptions: [(Int, String)] = [
        (0, "Hàng ngày"),
        (1, "Thứ Hai"),
        (2, "Thứ Ba"),
        (3, "Thứ Tư"),
        (4, "Thứ Năm"),
        (5, "Thứ Sáu"),
        (6, "Thứ Bảy"),
        (7, "Chủ Nhật")
    ]

    var body: some View {
        Form {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang tải lịch bảo trì…")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            }

            Section("Lịch tự động khởi động lại") {
                Toggle("Bật tự động bảo trì", isOn: $config.enabled)

                if config.enabled {
                    Picker("Ngày trong tuần", selection: $config.day) {
                        ForEach(dayOptions, id: \.0) { item in
                            Text(item.1).tag(item.0)
                        }
                    }

                    Stepper("Giờ: \(String(format: "%02d", config.hour))h", value: $config.hour, in: 0...23)
                    Stepper("Phút: \(String(format: "%02d", config.minute))p", value: $config.minute, in: 0...59)
                }
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }

            Section {
                Button {
                    saveConfig()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving { ProgressView() }
                        Text(isSaving ? "Đang lưu…" : "Lưu lịch tự bảo trì")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                    }
                }
                .disabled(isLoading || isSaving || rpc == nil)
            }
        }
        .navigationTitle("Tự động bảo trì")
        .onAppear { loadConfig() }
    }

    private func loadConfig() {
        guard let rpc else {
            isLoading = false
            errorMsg = "Chưa có phiên đăng nhập thiết bị."
            return
        }
        isLoading = true
        Task {
            let loaded = await DahuaRPC2Client.shared.getAutoMaintain(rpc: rpc)
            await MainActor.run {
                self.config = loaded
                self.isLoading = false
            }
        }
    }

    private func saveConfig() {
        guard let rpc else { return }
        isSaving = true
        statusMsg = nil
        errorMsg = nil
        Task {
            do {
                try await DahuaRPC2Client.shared.setAutoMaintain(rpc: rpc, config: config)
                await MainActor.run {
                    self.isSaving = false
                    self.statusMsg = "Đã lưu cấu hình tự bảo trì."
                }
            } catch {
                await MainActor.run {
                    self.isSaving = false
                    self.errorMsg = error.localizedDescription
                }
            }
        }
    }
}
