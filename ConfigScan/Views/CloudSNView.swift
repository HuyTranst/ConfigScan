import SwiftUI

struct CloudSNView: View {
    @State private var serialNo: String = ""
    @State private var hostOverride: String = ""
    @State private var portText: String = "80"
    @State private var username: String = "admin"
    @State private var password: String = ""
    @State private var showPassword: Bool = false
    @State private var isConnecting: Bool = false
    @State private var session: CloudSNSession?
    @State private var statusBanner: String?
    @State private var errorBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Số SN thiết bị (ví dụ: 4A00BCB...)", text: $serialNo)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("IP hoặc Domain DDNS (để trống nếu quét LAN theo SN)", text: $hostOverride)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        Text("Cổng HTTP")
                        Spacer()
                        TextField("80", text: $portText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    TextField("Tài khoản", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    HStack {
                        if showPassword {
                            TextField("Mật khẩu thiết bị", text: $password)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Mật khẩu thiết bị", text: $password)
                        }
                        Button {
                            showPassword.toggle()
                        } label: {
                            Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        loginDevice()
                    } label: {
                        HStack {
                            Spacer()
                            if isConnecting { ProgressView() }
                            Text(isConnecting ? "Đang kết nối..." : "Đăng nhập bằng SN")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(isConnecting)
                } header: {
                    Text("Kết nối thiết bị Cloud / SN (SmartPSS)")
                } footer: {
                    Text("Tự động tìm SN trong mạng LAN (DHIP/Multicast) hoặc kết nối trực tiếp qua Domain DDNS / IP.")
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner)
                            .font(.subheadline)
                            .foregroundColor(.green)
                    }
                }
                if let errorBanner {
                    Section {
                        Text(errorBanner)
                            .font(.subheadline)
                            .foregroundColor(.red)
                    }
                }

                if let activeSession = session {
                    Section("Thông tin thiết bị đã kết nối") {
                        LabeledContent("Tên thiết bị", value: activeSession.machineName)
                        LabeledContent("Số SN", value: activeSession.serialNo)
                        LabeledContent("Địa chỉ", value: "\(activeSession.ip):\(activeSession.port)")
                        LabeledContent("Phương thức", value: activeSession.connectionMode)
                    }

                    Section("Chức năng cấu hình SmartPSS") {
                        NavigationLink("Đồng bộ thời gian NTP (+7)") {
                            CloudSNTimeNTPView(session: activeSession)
                        }
                        NavigationLink("Tự động bảo trì (AutoMaintain)") {
                            CloudSNAutoMaintainView(session: activeSession)
                        }
                        NavigationLink("Set DDNS (6 dòng + Enable)") {
                            CloudSNDDNSView(session: activeSession)
                        }
                        NavigationLink("Connect (Đổi Port 37777 / HTTP / RTSP)") {
                            CloudSNPortView(session: activeSession)
                        }
                        NavigationLink("Change IP (Đổi địa chỉ IP)") {
                            CloudSNChangeIPView(session: activeSession)
                        }
                        NavigationLink("Overlay Channel Display") {
                            CloudSNOverlayView(session: activeSession)
                        }
                        NavigationLink("Chống ngược sáng WDR") {
                            CloudSNWDRView(session: activeSession)
                        }
                        Button("Reboot thiết bị", role: .destructive) {
                            Task {
                                try? await CloudSNService.shared.reboot(s: activeSession)
                                statusBanner = "Đã gửi lệnh khởi động lại thiết bị."
                            }
                        }
                    }
                }
            }
            .navigationTitle("CloudSN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        KeyboardDismissManager.dismissKeyboard()
                    } label: {
                        Label("Ẩn bàn phím", systemImage: "keyboard.chevron.compact.down")
                    }
                }
            }
            .onAppear {
                if password.isEmpty,
                   let saved = UserDefaults.standard.string(forKey: "ConfigScan.DefaultPassword"),
                   !saved.isEmpty {
                    password = saved
                }
            }
        }
    }

    private func loginDevice() {
        isConnecting = true
        statusBanner = nil
        errorBanner = nil
        let portVal = Int(portText) ?? 80
        Task {
            do {
                let res = try await CloudSNService.shared.loginBySN(
                    serialNo: serialNo,
                    hostOverride: hostOverride,
                    portOverride: portVal,
                    username: username.isEmpty ? "admin" : username,
                    password: password
                )
                await MainActor.run {
                    withAnimation {
                        self.session = res
                        self.statusBanner = "Đăng nhập thành công: \(res.machineName) (\(res.serialNo))"
                        self.isConnecting = false
                    }
                }
            } catch {
                await MainActor.run {
                    self.errorBanner = error.localizedDescription
                    self.isConnecting = false
                }
            }
        }
    }
}

// MARK: - Subviews cho CloudSN

private struct CloudSNTimeNTPView: View {
    let session: CloudSNSession
    @State private var ntpServer: String = "pool.ntp.org"
    @State private var currentTime: String = "—"
    @State private var ntpStatus: String = "—"
    @State private var msg: String?

    var body: some View {
        Form {
            Section("Thông tin hiện tại") {
                Button("Load thông số NTP & Giờ") {
                    Task {
                        let info = await CloudSNService.shared.fetchTimeAndNTP(s: session)
                        currentTime = info.time
                        ntpStatus = "\(info.ntpEnabled ? "Đang bật" : "Đang tắt") (\(info.server):\(info.port))"
                        ntpServer = info.server
                    }
                }
                LabeledContent("Giờ thiết bị", value: currentTime)
                LabeledContent("NTP", value: ntpStatus)
            }
            Section("Đồng bộ NTP +7") {
                TextField("NTP Server", text: $ntpServer)
                Button("Đồng bộ ngay (NTP + UTC+07:00)") {
                    Task {
                        do {
                            try await CloudSNService.shared.syncTimeNTPPlus7(s: session, ntpServer: ntpServer)
                            msg = "Đã đồng bộ giờ và bật NTP (+7)."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("Đồng bộ NTP (+7)")
    }
}

private struct CloudSNAutoMaintainView: View {
    let session: CloudSNSession
    @State private var cfg = CloudSNAutoMaintain()
    @State private var msg: String?
    private let days = [(0, "Hàng ngày"), (1, "Thứ 2"), (2, "Thứ 3"), (3, "Thứ 4"), (4, "Thứ 5"), (5, "Thứ 6"), (6, "Thứ 7"), (7, "Chủ nhật")]

    var body: some View {
        Form {
            Section("Tự động bảo trì") {
                Toggle("Bật tự động khởi động lại", isOn: $cfg.enabled)
                if cfg.enabled {
                    Picker("Ngày", selection: $cfg.day) {
                        ForEach(days, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    Stepper("Giờ: \(String(format: "%02d", cfg.hour))", value: $cfg.hour, in: 0...23)
                    Stepper("Phút: \(String(format: "%02d", cfg.minute))", value: $cfg.minute, in: 0...59)
                }
            }
            Section {
                Button("Lưu tự động bảo trì") {
                    Task {
                        do {
                            try await CloudSNService.shared.setAutoMaintain(s: session, cfg: cfg)
                            msg = "Đã lưu cấu hình AutoMaintain."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("Tự bảo trì")
        .task { cfg = await CloudSNService.shared.getAutoMaintain(s: session) }
    }
}

private struct CloudSNDDNSView: View {
    let session: CloudSNSession
    @State private var cfg = CloudSNDDNSConfig()
    @State private var showDDNSPassword = false
    @State private var isLoading = false
    @State private var msg: String?

    var body: some View {
        Form {
            Section {
                Button("Đọc thông số DDNS từ thiết bị") {
                    Task {
                        isLoading = true
                        if let loaded = try? await CloudSNService.shared.getDDNSConfig(s: session) {
                            cfg = loaded
                            msg = "Đã tải cấu hình DDNS."
                        } else {
                            msg = "Không đọc được DDNS từ thiết bị."
                        }
                        isLoading = false
                    }
                }
                .disabled(isLoading)

                Toggle("Check Enable (Bật DDNS)", isOn: $cfg.enabled)
            }

            Section("6 thông số DDNS") {
                LabeledContent("1. Server Type") {
                    TextField("DHDDNS", text: $cfg.serverType).multilineTextAlignment(.trailing)
                }
                LabeledContent("2. Server IP") {
                    TextField("www.dahuaddns.com", text: $cfg.serverIP).multilineTextAlignment(.trailing)
                }
                LabeledContent("3. Domain Name") {
                    TextField("domain", text: $cfg.domainName).multilineTextAlignment(.trailing)
                }
                LabeledContent("4. User") {
                    TextField("username", text: $cfg.username).multilineTextAlignment(.trailing)
                }
                LabeledContent("5. Password") {
                    HStack(spacing: 8) {
                        if showDDNSPassword {
                            TextField("password", text: $cfg.password)
                                .multilineTextAlignment(.trailing)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("password", text: $cfg.password)
                                .multilineTextAlignment(.trailing)
                        }
                        Button {
                            showDDNSPassword.toggle()
                        } label: {
                            Image(systemName: showDDNSPassword ? "eye.slash.fill" : "eye.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Stepper("6. Time (Phút): \(cfg.timeAlive)", value: $cfg.timeAlive, in: 1...1440)
            }

            Section {
                Button("Lưu cấu hình DDNS") {
                    Task {
                        do {
                            try await CloudSNService.shared.saveDDNSConfig(s: session, cfg: cfg)
                            msg = "Đã lưu cấu hình DDNS thành công."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("Set DDNS")
        .task {
            if let loaded = try? await CloudSNService.shared.getDDNSConfig(s: session) {
                cfg = loaded
            }
        }
    }
}

private struct CloudSNPortView: View {
    let session: CloudSNSession
    @State private var tcpText = "37777"
    @State private var httpText = "80"
    @State private var rtspText = "554"
    @State private var msg: String?

    var body: some View {
        Form {
            Section("Cổng kết nối (Connect)") {
                LabeledContent("TCP Port") { TextField("37777", text: $tcpText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                LabeledContent("HTTP Port") { TextField("80", text: $httpText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                LabeledContent("RTSP Port") { TextField("554", text: $rtspText).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
            }
            Section {
                Button("Lưu đổi Port") {
                    Task {
                        let cfg = CloudSNPortConfig(
                            tcpPort: Int(tcpText) ?? 37777,
                            httpPort: Int(httpText) ?? 80,
                            rtspPort: Int(rtspText) ?? 554
                        )
                        do {
                            try await CloudSNService.shared.savePortConfig(s: session, cfg: cfg)
                            msg = "Đã cập nhật Port thành công."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("Connect / Đổi Port")
        .task {
            let cfg = await CloudSNService.shared.getPortConfig(s: session)
            tcpText = "\(cfg.tcpPort)"; httpText = "\(cfg.httpPort)"; rtspText = "\(cfg.rtspPort)"
        }
    }
}

private struct CloudSNChangeIPView: View {
    let session: CloudSNSession
    @State private var dhcp = false
    @State private var ip = ""
    @State private var mask = "255.255.255.0"
    @State private var gw = "192.168.1.1"
    @State private var msg: String?

    var body: some View {
        Form {
            Section("Cấu hình IP") {
                Toggle("DHCP", isOn: $dhcp)
                if !dhcp {
                    TextField("IP mới", text: $ip).keyboardType(.decimalPad)
                    TextField("Subnet Mask", text: $mask).keyboardType(.decimalPad)
                    TextField("Gateway", text: $gw).keyboardType(.decimalPad)
                }
            }
            Section {
                Button("Lưu thay đổi IP") {
                    Task {
                        do {
                            try await CloudSNService.shared.changeIP(s: session, newIP: ip, mask: mask, gateway: gw, dhcp: dhcp)
                            msg = "Đã gửi lệnh đổi IP."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("Change IP")
        .onAppear {
            ip = session.ip
            mask = session.subnetMask
            gw = session.gateway
        }
    }
}

private struct CloudSNOverlayView: View {
    let session: CloudSNSession
    @State private var cfg = CloudSNOverlayConfig()
    @State private var msg: String?

    var body: some View {
        Form {
            Section("Overlay Channel Display") {
                Toggle("Hiển thị tên kênh", isOn: $cfg.showChannelName)
                TextField("Tên kênh", text: $cfg.channelName)
                Toggle("Hiển thị thời gian", isOn: $cfg.showTimeTitle)
            }
            Section {
                Button("Lưu Overlay") {
                    Task {
                        do {
                            try await CloudSNService.shared.saveOverlayConfig(s: session, cfg: cfg)
                            msg = "Đã lưu cấu hình Overlay."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("Overlay Channel")
        .task { cfg = await CloudSNService.shared.getOverlayConfig(s: session) }
    }
}

private struct CloudSNWDRView: View {
    let session: CloudSNSession
    @State private var wdrEnabled = false
    @State private var msg: String?

    var body: some View {
        Form {
            Section("Chống ngược sáng") {
                Toggle("Bật WDR", isOn: $wdrEnabled)
            }
            Section {
                Button("Áp dụng WDR") {
                    Task {
                        do {
                            try await CloudSNService.shared.setWDR(s: session, enabled: wdrEnabled)
                            msg = "Đã cập nhật WDR: \(wdrEnabled ? "Bật" : "Tắt")."
                        } catch { msg = error.localizedDescription }
                    }
                }
            }
            if let msg { Section { Text(msg).font(.footnote) } }
        }
        .navigationTitle("WDR")
        .task { wdrEnabled = await CloudSNService.shared.getWDR(s: session) }
    }
}
