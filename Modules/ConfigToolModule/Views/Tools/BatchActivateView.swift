import SwiftUI

struct BatchActivateView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var newPassword: String = ""
    @State private var confirmPassword: String = ""
    @State private var reservedEmail: String = ""
    @State private var isProcessing: Bool = false
    @State private var results: [BatchProcessItem] = []

    private var uninitializedDevices: [DiscoveredDevice] {
        let filtered = targetDevices.filter { !$0.isInitialized }
        return filtered.isEmpty ? targetDevices : filtered
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thiết bị mục tiêu (\(uninitializedDevices.count))") {
                    ForEach(uninitializedDevices) { dev in
                        HStack {
                            Text(dev.displayName)
                                .font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Text(dev.ip)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(DoLynkTheme.textSecondary)
                        }
                    }
                }

                Section("Đặt mật khẩu kích hoạt") {
                    DoLynkPasswordField(placeholder: "Mật khẩu mới (8-32 ký tự)", text: $newPassword)
                    DoLynkPasswordField(placeholder: "Xác nhận mật khẩu", text: $confirmPassword)
                    TextField("Email khôi phục (tùy chọn)", text: $reservedEmail)
                        .keyboardType(.emailAddress)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                if !results.isEmpty {
                    Section("Kết quả xử lý") {
                        ForEach(results) { item in
                            BatchResultRow(item: item)
                        }
                    }
                }

                Section {
                    Button {
                        Task { await runActivation() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang kích hoạt..." : "Bắt đầu kích hoạt")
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
            .navigationTitle("Kích hoạt thiết bị")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private var canSubmit: Bool {
        !uninitializedDevices.isEmpty &&
        newPassword.count >= 6 &&
        newPassword == confirmPassword
    }

    private func runActivation() async {
        isProcessing = true
        results = uninitializedDevices.map {
            BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang gửi lệnh DHIP...")
        }

        for idx in results.indices {
            let dev = results[idx].device
            let ok = await DHIPScannerService.shared.activateDeviceViaDHIP(
                device: dev,
                newPassword: newPassword,
                reservedEmail: reservedEmail
            )
            results[idx].status = ok ? .success : .failed
            results[idx].message = ok ? "Kích hoạt thành công" : "Thiết bị không phản hồi hoặc đã kích hoạt"
            if ok {
                store.markDeviceInitialized(id: dev.id, password: newPassword)
            }
        }
        isProcessing = false
    }
}

struct BatchResultRow: View {
    let item: BatchProcessItem

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.device.ip)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                Text(item.message)
                    .font(.system(size: 12))
                    .foregroundColor(DoLynkTheme.textSecondary)
            }
            Spacer()
            switch item.status {
            case .pending:
                Image(systemName: "clock").foregroundColor(.gray)
            case .processing:
                ProgressView()
            case .success:
                Image(systemName: "checkmark.circle.fill").foregroundColor(DoLynkTheme.successGreen)
            case .failed:
                Image(systemName: "xmark.circle.fill").foregroundColor(DoLynkTheme.dangerRed)
            }
        }
    }
}
