import SwiftUI

struct ModifyPasswordView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var username: String = "admin"
    @State private var oldPassword: String = ""
    @State private var newPassword: String = ""
    @State private var confirmPassword: String = ""
    @State private var isProcessing: Bool = false
    @State private var results: [BatchProcessItem] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Thiết bị áp dụng (\(targetDevices.count))") {
                    ForEach(targetDevices) { dev in
                        HStack {
                            Text(dev.displayName).font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Text(dev.ip).font(.system(size: 13, design: .monospaced)).foregroundColor(DoLynkTheme.textSecondary)
                        }
                    }
                }

                Section("Thông tin mật khẩu") {
                    TextField("Tài khoản", text: $username)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    DoLynkPasswordField(placeholder: "Mật khẩu cũ (để trống nếu dùng mật khẩu lưu sẵn)", text: $oldPassword)
                    DoLynkPasswordField(placeholder: "Mật khẩu mới", text: $newPassword)
                    DoLynkPasswordField(placeholder: "Nhập lại mật khẩu mới", text: $confirmPassword)
                }

                if !results.isEmpty {
                    Section("Kết quả") {
                        ForEach(results) { item in
                            BatchResultRow(item: item)
                        }
                    }
                }

                Section {
                    Button {
                        Task { await changePasswords() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang đổi mật khẩu..." : "Xác nhận đổi mật khẩu")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(canSubmit ? DoLynkTheme.primaryBlue : Color.gray.opacity(0.4))
                    .disabled(!canSubmit || isProcessing)
                }
            }
            .navigationTitle("Đổi mật khẩu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private var canSubmit: Bool {
        !targetDevices.isEmpty && newPassword.count >= 6 && newPassword == confirmPassword
    }

    private func changePasswords() async {
        isProcessing = true
        results = targetDevices.map {
            BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang xử lý...")
        }

        for idx in results.indices {
            let dev = results[idx].device
            do {
                let (sid, u, usedOldPass) = try await store.resolveSession(
                    for: dev,
                    overrideUsername: username,
                    overridePassword: oldPassword.isEmpty ? nil : oldPassword
                )
                try await DahuaRPC2Service.shared.modifyPassword(
                    ip: dev.ip,
                    port: dev.httpPort,
                    sessionId: sid,
                    username: u,
                    oldPass: usedOldPass,
                    newPass: newPassword
                )
                store.updateDeviceCredentials(id: dev.id, username: u, password: newPassword, authenticated: true)
                results[idx].status = .success
                results[idx].message = "Đổi mật khẩu thành công"
            } catch {
                results[idx].status = .failed
                results[idx].message = error.localizedDescription
            }
        }
        isProcessing = false
    }
}
