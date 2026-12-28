import SwiftUI
import SafariServices

private struct IdentifiedURL: Identifiable {
    let id = UUID()
    let url: URL
}

private struct SafariBrowserSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

struct DDNSTestView: View {
    @ObservedObject private var launchBridge = DDNSLaunchBridge.shared

    @State private var deviceIP: String = "192.168.1.108"
    @State private var httpPortText: String = "80"
    @State private var authUsername: String = "admin"
    @State private var authPassword: String = ""
    @State private var showAuthPassword: Bool = false

    @State private var ddnsConfig = DDNSFormConfig()
    @State private var showDDNSPassword: Bool = false
    @State private var selectedServerPreset: String = "Tùy chỉnh"
    @State private var browseItem: IdentifiedURL?

    @State private var isLoading: Bool = false
    @State private var isSaving: Bool = false
    @State private var statusBanner: String?
    @State private var errorBanner: String?

    private let serverTypes = ["DHDDNS", "FastDDNS", "NO-IP", "DynDNS", "PRIVATE DDNS", "CN99"]
    private let serverIPPresets = ["vantechddns.com", "fastddns.net", "vinaddns.com", "easterndns.com", "Tùy chỉnh"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Kết nối thiết bị") {
                    TextField("IP thiết bị", text: $deviceIP)
                        .keyboardType(.decimalPad)
                        .autocorrectionDisabled()
                    HStack {
                        Text("Cổng HTTP")
                        Spacer()
                        TextField("80", text: $httpPortText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    TextField("Tài khoản đăng nhập", text: $authUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack(spacing: 8) {
                        if showAuthPassword {
                            TextField("Mật khẩu đăng nhập", text: $authPassword)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Mật khẩu đăng nhập", text: $authPassword)
                        }
                        Button {
                            showAuthPassword.toggle()
                        } label: {
                            Image(systemName: showAuthPassword ? "eye.slash.fill" : "eye.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        loadDDNS()
                    } label: {
                        HStack {
                            Spacer()
                            if isLoading { ProgressView() }
                            Text(isLoading ? "Đang đọc DDNS..." : "Đọc thông tin DDNS")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(isLoading || isSaving)
                }

                Section {
                    Toggle("Check Enable (Bật DDNS)", isOn: $ddnsConfig.enabled)
                }

                Section("Cấu hình DDNS (6 dòng)") {
                    HStack {
                        Text("1. Server Type")
                        Spacer()
                        TextField("DHDDNS", text: $ddnsConfig.serverType)
                            .multilineTextAlignment(.trailing)
                        Menu {
                            ForEach(serverTypes, id: \.self) { t in
                                Button(t) { ddnsConfig.serverType = t }
                            }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                                .foregroundColor(.blue)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("2. Server IP")
                            Spacer()
                            Menu {
                                ForEach(serverIPPresets, id: \.self) { preset in
                                    Button {
                                        selectedServerPreset = preset
                                        if preset != "Tùy chỉnh" {
                                            ddnsConfig.serverIP = preset
                                        }
                                    } label: {
                                        if selectedServerPreset == preset {
                                            Label(preset, systemImage: "checkmark")
                                        } else {
                                            Text(preset)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(selectedServerPreset)
                                        .font(.caption.bold())
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption2)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.blue.opacity(0.1))
                                .foregroundColor(.blue)
                                .cornerRadius(8)
                            }

                            Button {
                                openServerWebsite()
                            } label: {
                                Label("Duyệt", systemImage: "safari.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }

                        TextField("Nhập hoặc chọn Server IP / tên miền...", text: $ddnsConfig.serverIP)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .onChange(of: ddnsConfig.serverIP) { newVal in
                                let clean = newVal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                                if let matched = serverIPPresets.first(where: { $0 != "Tùy chỉnh" && $0 == clean }) {
                                    selectedServerPreset = matched
                                } else {
                                    selectedServerPreset = "Tùy chỉnh"
                                }
                            }
                    }

                    HStack {
                        Text("3. Domain Name")
                        Spacer()
                        TextField("domain", text: $ddnsConfig.domainName)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }

                    HStack {
                        Text("4. User")
                        Spacer()
                        TextField("username", text: $ddnsConfig.user)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }

                    HStack(spacing: 8) {
                        Text("5. Password")
                        Spacer()
                        if showDDNSPassword {
                            TextField("password", text: $ddnsConfig.password)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .multilineTextAlignment(.trailing)
                        } else {
                            SecureField("password", text: $ddnsConfig.password)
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

                    HStack {
                        Text("6. Time (Phút)")
                        Spacer()
                        TextField("10", text: $ddnsConfig.timeAlive)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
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

                Section {
                    Button {
                        saveDDNS()
                    } label: {
                        HStack {
                            Spacer()
                            if isSaving { ProgressView() }
                            Text(isSaving ? "Đang lưu DDNS..." : "Lưu cấu hình DDNS")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(isLoading || isSaving)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Tùy chỉnh tên miền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        dismissKeyboard()
                    }
                }
            }
            .sheet(item: $browseItem) { item in
                SafariBrowserSheet(url: item.url)
                    .ignoresSafeArea()
            }
            .onAppear {
                if authPassword.isEmpty,
                   let saved = UserDefaults.standard.string(forKey: "ConfigScan.DefaultPassword"),
                   !saved.isEmpty {
                    authPassword = saved
                }
                if let savedUser = UserDefaults.standard.string(forKey: "ConfigScan.DefaultUsername"),
                   !savedUser.isEmpty {
                    authUsername = savedUser
                }
                consumeLaunchBridgeIfNeeded()
            }
            .onChange(of: launchBridge.triggerToken) { _ in
                consumeLaunchBridgeIfNeeded()
            }
        }
    }

    private func consumeLaunchBridgeIfNeeded() {
        guard launchBridge.triggerToken != nil else { return }
        if let ip = launchBridge.pendingIP, !ip.isEmpty {
            deviceIP = ip
        }
        if let port = launchBridge.pendingPort {
            httpPortText = "\(port)"
        }
        if let user = launchBridge.pendingUsername, !user.isEmpty {
            authUsername = user
        }
        if let pass = launchBridge.pendingPassword, !pass.isEmpty {
            authPassword = pass
        }
        launchBridge.pendingIP = nil
        launchBridge.pendingPort = nil
        launchBridge.pendingUsername = nil
        launchBridge.pendingPassword = nil
        launchBridge.triggerToken = nil
        statusBanner = "Đã nhận IP \(deviceIP) từ ConfigTool."
        errorBanner = nil
        loadDDNS()
    }

    private func openServerWebsite() {
        let raw = ddnsConfig.serverIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostOrURL: String
        if !raw.isEmpty {
            hostOrURL = raw
        } else if selectedServerPreset != "Tùy chỉnh" {
            hostOrURL = selectedServerPreset
        } else {
            hostOrURL = "vantechddns.com"
        }

        let urlString: String
        if hostOrURL.lowercased().hasPrefix("http://") || hostOrURL.lowercased().hasPrefix("https://") {
            urlString = hostOrURL
        } else {
            urlString = "https://\(hostOrURL)"
        }

        if let url = URL(string: urlString) {
            browseItem = IdentifiedURL(url: url)
        } else {
            errorBanner = "Địa chỉ trang web không hợp lệ: \(urlString)"
        }
    }

    private func loadDDNS() {
        dismissKeyboard()
        isLoading = true
        statusBanner = nil
        errorBanner = nil
        let port = Int(httpPortText) ?? 80
        Task {
            do {
                let (cfg, method) = try await DDNSConfigService.shared.fetchDDNS(
                    ip: deviceIP,
                    port: port,
                    username: authUsername.isEmpty ? "admin" : authUsername,
                    password: authPassword
                )
                await MainActor.run {
                    self.ddnsConfig = cfg
                    self.statusBanner = "Đã đọc thông tin DDNS (\(method))."
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorBanner = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    private func saveDDNS() {
        dismissKeyboard()
        isSaving = true
        statusBanner = nil
        errorBanner = nil
        let port = Int(httpPortText) ?? 80
        Task {
            do {
                let msg = try await DDNSConfigService.shared.saveDDNS(
                    ip: deviceIP,
                    port: port,
                    username: authUsername.isEmpty ? "admin" : authUsername,
                    password: authPassword,
                    config: ddnsConfig
                )
                await MainActor.run {
                    self.statusBanner = msg
                    self.isSaving = false
                }
            } catch {
                await MainActor.run {
                    self.errorBanner = error.localizedDescription
                    self.isSaving = false
                }
            }
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
