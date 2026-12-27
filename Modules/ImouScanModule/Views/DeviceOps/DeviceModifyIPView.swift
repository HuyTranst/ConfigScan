import SwiftUI

struct DeviceModifyIPView: View {
    let devices: [LANDevice]
    let password: String
    let onDone: () -> Void

    @State private var dhcpEnabled: Bool = false
    @State private var startIP: String = "192.168.1.100"
    @State private var subnetMask: String = "255.255.255.0"
    @State private var gateway: String = "192.168.1.1"
    @State private var errorMsg: String?
    @State private var batchItems: [BatchResultItem] = []
    @State private var progressValue: Double = 0.0
    @State private var progressStatusText: String = "Đang chuẩn bị..."
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Sửa đổi IP")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.horizontal, 24)
                            .padding(.top, 16)

                        HStack {
                            Text("DHCP")
                                .font(.system(size: 16))
                                .foregroundColor(ImouTheme.c40TextPrimary)
                            Spacer()
                            Toggle("", isOn: $dhcpEnabled)
                                .labelsHidden()
                                .tint(ImouTheme.imouOrange)
                        }
                        .padding(.horizontal, 24)
                        .frame(minHeight: 68)
                        .background(Color.white)

                        if !dhcpEnabled {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack {
                                    Text(devices.count > 1 ? "IP bắt đầu" : "Địa chỉ IP")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    IPSegmentInputView(ipAddress: $startIP)
                                }

                                if devices.count > 1 {
                                    Text("Đặt địa chỉ IP bắt đầu; các địa chỉ IP tiếp theo sẽ tự động tăng thêm 1.")
                                        .font(.system(size: 12))
                                        .foregroundColor(ImouTheme.c41TextSecondary)
                                }

                                Divider()

                                HStack {
                                    Text("Mặt nạ mạng")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    IPSegmentInputView(ipAddress: $subnetMask)
                                }

                                Divider()

                                HStack {
                                    Text("Cổng thông tin")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    IPSegmentInputView(ipAddress: $gateway)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 16)
                            .background(Color.white)
                        }

                        if let errorMsg {
                            Text(errorMsg)
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c30Error)
                                .padding(.horizontal, 24)
                        }
                    }
                }
                .background(ImouTheme.c54Background)

                Button("Bắt đầu sửa đổi") {
                    startModify()
                }
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(16)
                .background(Color.white)
            }

            NavigationLink(
                destination: BatchExecutionResultView(
                    title: "Kết quả thực thi lệnh",
                    items: batchItems,
                    progress: progressValue,
                    statusText: progressStatusText,
                    onDone: onDone
                ),
                isActive: $showResult
            ) { EmptyView() }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Ẩn bàn phím") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .onAppear {
            if let first = devices.first {
                dhcpEnabled = first.dhcpEnabled
                startIP = first.ip
                subnetMask = first.subnetMask.isEmpty ? "255.255.255.0" : first.subnetMask
                gateway = first.gateway.isEmpty ? "192.168.1.1" : first.gateway
            }
        }
    }

    private func startModify() {
        if !dhcpEnabled {
            guard NetworkInterfaceHelper.isValidIPv4(startIP) else {
                errorMsg = "Định dạng địa chỉ IP không đúng. Vui lòng kiểm tra và nhập lại."
                return
            }
            guard NetworkInterfaceHelper.isValidSubnetMask(subnetMask) else {
                errorMsg = "Định dạng mặt nạ mạng con không đúng, vui lòng kiểm tra và nhập lại."
                return
            }
            guard NetworkInterfaceHelper.isValidIPv4(gateway) else {
                errorMsg = "Định dạng địa chỉ cổng vào không đúng, vui lòng kiểm tra và nhập lại."
                return
            }
            guard NetworkInterfaceHelper.isValidGateway(gateway, ip: startIP, mask: subnetMask) else {
                errorMsg = "Địa chỉ IP, mặt nạ mạng con hoặc cổng mặc định không khớp."
                return
            }
        }

        errorMsg = nil
        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        progressValue = 0.05
        progressStatusText = "Đang bắt đầu sửa đổi IP..."
        showResult = true

        Task {
            let totalDevices = max(Double(batchItems.count), 1.0)
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                let targetIP = dhcpEnabled ? dev.ip : (NetworkInterfaceHelper.incrementIP(startIP, by: idx) ?? startIP)

                var success = false
                var lastError: String?

                for attempt in 1...5 {
                    let baseP = Double(idx) / totalDevices
                    let stepP = (Double(attempt - 1) / 5.0) / totalDevices
                    await MainActor.run {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            progressValue = min(0.95, max(0.05, baseP + stepP + 0.05))
                            progressStatusText = "Đang cấu hình \(dev.ip) (lần \(attempt)/5)..."
                        }
                    }

                    var (ok, msg) = await DHDiscoverService.modifyDeviceIP(
                        device: dev,
                        password: password,
                        newIP: targetIP,
                        subnetMask: subnetMask,
                        gateway: gateway,
                        dhcp: dhcpEnabled
                    )
                    var methodTag = ok ? (msg ?? "DHIP") : ""

                    if !ok {
                        if let rpc = try? await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: password) {
                            do {
                                try await DahuaRPC2Client.shared.setNetworkConfig(
                                    rpc: rpc,
                                    newIP: targetIP,
                                    subnetMask: subnetMask,
                                    gateway: gateway,
                                    dhcp: dhcpEnabled
                                )
                                await DahuaRPC2Client.shared.logout(rpc: rpc)
                                ok = true
                                methodTag = "PP4: HTTP RPC2"
                            } catch {
                                await DahuaRPC2Client.shared.logout(rpc: rpc)
                                lastError = error.localizedDescription
                            }
                        } else if let m = msg {
                            lastError = m
                        }
                    }

                    if let err = lastError?.lowercased(),
                       err.contains("mật khẩu") || err.contains("password") || err.contains("khóa") || err.contains("locked") || err.contains("2686320") {
                        break
                    }

                    if dhcpEnabled {
                        if ok {
                            success = true
                            await MainActor.run {
                                batchItems[idx].state = .success("Đã bật DHCP (\(methodTag))")
                            }
                            break
                        }
                    } else {
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        let verified = await DHDiscoverService.verifyDeviceIP(mac: dev.mac, expectedIP: targetIP)
                        if verified {
                            success = true
                            let tag = methodTag.isEmpty ? "lần \(attempt)" : methodTag
                            await MainActor.run {
                                batchItems[idx].state = .success("IP mới: \(targetIP) (\(tag))")
                            }
                            break
                        }
                    }

                    if attempt < 5 {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                }

                if !success {
                    await MainActor.run {
                        let fallback = dhcpEnabled
                            ? (lastError ?? "Bật DHCP thất bại sau 5 lần thử.")
                            : (lastError ?? "Đã thử 5 lần nhưng chưa xác nhận được IP mới \(targetIP).")
                        batchItems[idx].state = .failed(fallback)
                    }
                }

                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        progressValue = Double(idx + 1) / totalDevices
                    }
                }
            }

            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) {
                    progressValue = 1.0
                    progressStatusText = "Hoàn tất sửa đổi IP"
                }
            }
        }
    }
}
