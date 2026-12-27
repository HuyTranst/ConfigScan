import SwiftUI

struct BatchModifyIPView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var useDHCP: Bool = false
    @State private var startIP: String = "192.168.1.101"
    @State private var subnetMask: String = "255.255.255.0"
    @State private var gateway: String = "192.168.1.1"
    @State private var username: String = "admin"
    @State private var password: String = ""
    @State private var isProcessing: Bool = false
    @State private var results: [BatchProcessItem] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Thiết bị áp dụng (\(targetDevices.count))") {
                    ForEach(targetDevices) { dev in
                        HStack {
                            Text(dev.displayName)
                                .font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Text(dev.ip)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(DoLynkTheme.primaryBlue)
                        }
                    }
                }

                Section("Cấu hình mạng mới") {
                    Toggle("Tự động cấp IP (DHCP)", isOn: $useDHCP)
                    if !useDHCP {
                        TextField(targetDevices.count > 1 ? "IP bắt đầu (tự tăng +1)" : "Địa chỉ IP mới", text: $startIP)
                            .keyboardType(.decimalPad)
                        TextField("Subnet Mask", text: $subnetMask)
                            .keyboardType(.decimalPad)
                        TextField("Default Gateway", text: $gateway)
                            .keyboardType(.decimalPad)
                    }
                }

                Section("Thông tin xác thực") {
                    TextField("Tài khoản", text: $username)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    DoLynkPasswordField(placeholder: "Mật khẩu (để trống nếu dùng mật khẩu đã lưu)", text: $password)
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
                        Task { await applyModifyIP() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang cập nhật IP..." : "Áp dụng thay đổi IP")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(targetDevices.isEmpty ? Color.gray.opacity(0.4) : DoLynkTheme.primaryBlue)
                    .disabled(targetDevices.isEmpty || isProcessing)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Sửa IP thiết bị")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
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
                if let first = targetDevices.first {
                    startIP = first.ip
                    subnetMask = first.subnetMask.isEmpty ? store.networkInfo.subnetMask : first.subnetMask
                    gateway = first.gateway.isEmpty ? "\(store.networkInfo.subnetPrefix).1" : first.gateway
                    useDHCP = first.dhcpEnabled
                    username = first.username
                    password = first.password
                } else {
                    startIP = "\(store.networkInfo.subnetPrefix).101"
                    subnetMask = store.networkInfo.subnetMask
                    gateway = "\(store.networkInfo.subnetPrefix).1"
                }
            }
        }
    }

    private func applyModifyIP() async {
        isProcessing = true
        results = targetDevices.map {
            BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang gửi cấu hình IP...")
        }

        var currentIPVal = NetworkToolsService.ipToUInt32(startIP)

        for idx in results.indices {
            let dev = results[idx].device
            let assignedIP = useDHCP ? dev.ip : NetworkToolsService.uint32ToIP(currentIPVal)
            if !useDHCP { currentIPVal += 1 }

            let effectivePass = !password.isEmpty ? password : (!dev.password.isEmpty ? dev.password : (store.presetPasswords.first?.password ?? "admin"))

            var verified = false
            for attempt in 1...5 {
                results[idx].message = "Đang đổi & kiểm tra IP (lần \(attempt)/5)..."

                // 1. Gửi qua DHIP UDP 37810 (hoạt động cả khi khác subnet)
                _ = await DHIPScannerService.shared.modifyIPViaDHIP(
                    device: dev,
                    newIP: assignedIP,
                    subnetMask: subnetMask,
                    gateway: gateway,
                    dhcp: useDHCP,
                    username: username,
                    password: effectivePass
                )

                // 2. Gửi bổ sung qua HTTP RPC2
                if let (sid, _, _) = try? await store.resolveSession(for: dev, overrideUsername: username, overridePassword: effectivePass) {
                    try? await DahuaRPC2Service.shared.setNetworkConfig(
                        ip: dev.ip,
                        port: dev.httpPort,
                        sessionId: sid,
                        newIP: assignedIP,
                        subnetMask: subnetMask,
                        gateway: gateway,
                        dhcp: useDHCP
                    )
                }

                // Chờ thiết bị áp dụng cấu hình mạng
                try? await Task.sleep(nanoseconds: 1_500_000_000)

                // 3. Kiểm tra lại xem IP đã thực sự đổi chưa
                if await DHIPScannerService.shared.verifyDeviceIPChange(device: dev, expectedIP: assignedIP, dhcp: useDHCP) {
                    verified = true
                    results[idx].status = .success
                    results[idx].message = useDHCP
                        ? "Đã bật DHCP (xác nhận lần \(attempt))"
                        : "Đã đổi sang \(assignedIP) (xác nhận lần \(attempt))"
                    break
                }
            }

            if !verified {
                results[idx].status = .failed
                results[idx].message = "Đã thử 5 lần nhưng chưa xác nhận được IP mới"
            }
        }
        isProcessing = false
    }
}
