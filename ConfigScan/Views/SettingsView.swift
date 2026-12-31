import SwiftUI

/// Cấu trúc đồng bộ với `PresetPassword` của ConfigToolModule
private struct SyncedPresetPassword: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var label: String
    var username: String
    var password: String
}

struct SettingsView: View {
    private enum StorageKeys {
        static let defaultUsername = "ConfigScan.DefaultUsername"
        static let defaultPassword = "ConfigScan.DefaultPassword"
        static let configToolPresets = "ConfigManager.PresetPasswords.v1"
        static let imouLastPassword = "ImouConfig_LastPassword"
        static let companyName = "ConfigScan.CompanyName"
        static let companySubtitle = "ConfigScan.CompanySubtitle"
        static let companyPhone = "ConfigScan.CompanyPhone"
    }

    @State private var defaultUsername: String = "admin"
    @State private var defaultPassword: String = ""
    @State private var showPassword: Bool = false
    @State private var companyName: String = "QUỐC HUY CAMERA"
    @State private var companyPhone: String = "0909080119"
    @State private var companySubtitle: String = "Chuyên Lắp Đặt Camera & Hệ Thống Mạng"
    @State private var saveBannerMessage: String?
    @ObservedObject private var authStore = BaoHanhAuthStore.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Tên đăng nhập")
                            .frame(width: 120, alignment: .leading)
                        TextField("admin", text: $defaultUsername)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    HStack {
                        Text("Mật khẩu")
                            .frame(width: 120, alignment: .leading)
                        if showPassword {
                            TextField("Nhập mật khẩu mặc định", text: $defaultPassword)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Nhập mật khẩu mặc định", text: $defaultPassword)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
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
                        saveDefaultCredentials()
                    } label: {
                        HStack {
                            Spacer()
                            Label("Lưu mật khẩu mặc định", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .tint(.blue)
                } header: {
                    Text("Mật khẩu mặc định thiết bị")
                } footer: {
                    Text("Mật khẩu mặc định sẽ được lưu và đồng bộ cho cả ConfigTool (Dahua/DoLynk) và Imou Scan (Imou Installer).")
                }

                if let message = saveBannerMessage {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundColor(.green)
                            Text(message)
                                .font(.subheadline)
                                .foregroundColor(.primary)
                        }
                    }
                }

                Section {
                    HStack {
                        Text("Tên công ty")
                            .frame(width: 110, alignment: .leading)
                        TextField("QUỐC HUY CAMERA", text: $companyName)
                    }
                    HStack {
                        Text("SĐT / Hotline")
                            .frame(width: 110, alignment: .leading)
                        TextField("0909080119", text: $companyPhone)
                            .keyboardType(.phonePad)
                    }
                    HStack {
                        Text("Mô tả / Slogan")
                            .frame(width: 110, alignment: .leading)
                        TextField("Chuyên Lắp Đặt Camera & Hệ Thống Mạng", text: $companySubtitle)
                    }
                    Button {
                        saveCompanyInfo()
                    } label: {
                        HStack {
                            Spacer()
                            Label("Lưu thông tin công ty", systemImage: "building.2.fill")
                                .font(.subheadline.bold())
                            Spacer()
                        }
                    }
                    .tint(.indigo)
                } header: {
                    Text("Thông tin Công Ty (Hóa Đơn / Phiếu Thu)")
                }

                Section("Thao tác nhanh") {
                    if let user = authStore.currentUser {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tài khoản: \(user.tenNhanVien) (\(user.isAdmin ? "Admin" : "Nhân viên"))")
                                .font(.subheadline.bold())
                            Text("Hết hạn phiên 30 ngày: \(user.expiresAt.formatted(date: .numeric, time: .shortened))")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Button(role: .destructive) {
                            authStore.logout()
                        } label: {
                            Label("Đăng xuất tài khoản", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }

                    Button(role: .destructive) {
                        resetToFactoryDefaults()
                    } label: {
                        Label("Khôi phục mặc định (admin / trống)", systemImage: "arrow.counterclockwise")
                    }
                }

                Section("Thông tin kiến trúc") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ConfigTool (DoLynk-Care)")
                            .font(.subheadline.weight(.semibold))
                        Text("Tách riêng cho camera/đầu ghi Dahua sử dụng IP, HTTP/RPC2 và DHIP.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 2)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Imou Scan (Imou Installer)")
                            .font(.subheadline.weight(.semibold))
                        Text("Tách riêng cho thiết bị Imou với luồng cấu hình và API riêng biệt.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                Section("Ứng dụng") {
                    HStack {
                        Text("Tên ứng dụng")
                        Spacer()
                        Text("ConfigScan")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Phiên bản")
                        Spacer()
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Đóng gói")
                        Spacer()
                        Text("Unsigned IPA (TrollStore)")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Cài Đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .onAppear(perform: loadSavedCredentials)
        }
    }

    private func loadSavedCredentials() {
        let defaults = UserDefaults.standard
        if let savedUser = defaults.string(forKey: StorageKeys.defaultUsername), !savedUser.isEmpty {
            defaultUsername = savedUser
        } else {
            defaultUsername = "admin"
        }

        if let savedPass = defaults.string(forKey: StorageKeys.defaultPassword) {
            defaultPassword = savedPass
        } else if let imouPass = defaults.string(forKey: StorageKeys.imouLastPassword), !imouPass.isEmpty {
            defaultPassword = imouPass
        }

        if let cName = defaults.string(forKey: StorageKeys.companyName), !cName.isEmpty {
            companyName = cName
        }
        if let cPhone = defaults.string(forKey: StorageKeys.companyPhone), !cPhone.isEmpty {
            companyPhone = cPhone
        }
        if let cSub = defaults.string(forKey: StorageKeys.companySubtitle), !cSub.isEmpty {
            companySubtitle = cSub
        }
    }

    private func saveCompanyInfo() {
        let defaults = UserDefaults.standard
        defaults.set(companyName.trimmingCharacters(in: .whitespacesAndNewlines), forKey: StorageKeys.companyName)
        defaults.set(companyPhone.trimmingCharacters(in: .whitespacesAndNewlines), forKey: StorageKeys.companyPhone)
        defaults.set(companySubtitle.trimmingCharacters(in: .whitespacesAndNewlines), forKey: StorageKeys.companySubtitle)
        LocalInvoiceStore.shared.loadCompany()
        saveBannerMessage = "Đã lưu thông tin công ty & SĐT cho Hóa Đơn / Phiếu Thu."
    }

    private func saveDefaultCredentials() {
        let defaults = UserDefaults.standard
        let cleanUser = defaultUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalUser = cleanUser.isEmpty ? "admin" : cleanUser

        defaults.set(finalUser, forKey: StorageKeys.defaultUsername)
        defaults.set(defaultPassword, forKey: StorageKeys.defaultPassword)

        // Đồng bộ cho Imou Scan
        defaults.set(defaultPassword, forKey: StorageKeys.imouLastPassword)

        // Đồng bộ cho ConfigTool (danh sách preset passwords)
        var presets: [SyncedPresetPassword] = []
        if let data = defaults.data(forKey: StorageKeys.configToolPresets),
           let decoded = try? JSONDecoder().decode([SyncedPresetPassword].self, from: data) {
            presets = decoded
        }

        if let index = presets.firstIndex(where: { $0.label == "Mặc định admin" || $0.label == "Mặc định ConfigScan" }) {
            presets[index].username = finalUser
            presets[index].password = defaultPassword
        } else {
            presets.insert(
                SyncedPresetPassword(label: "Mặc định admin", username: finalUser, password: defaultPassword),
                at: 0
            )
        }

        if let encoded = try? JSONEncoder().encode(presets) {
            defaults.set(encoded, forKey: StorageKeys.configToolPresets)
        }

        saveBannerMessage = "Đã lưu mật khẩu mặc định và đồng bộ cho ConfigTool & Imou Scan."
    }

    private func resetToFactoryDefaults() {
        defaultUsername = "admin"
        defaultPassword = ""
        saveDefaultCredentials()
        saveBannerMessage = "Đã đặt lại tài khoản mặc định về admin."
    }
}
