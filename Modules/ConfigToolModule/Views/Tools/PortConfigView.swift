import SwiftUI

struct PortConfigView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var tcpPortText: String = "37777"
    @State private var httpPortText: String = "80"
    @State private var rtspPortText: String = "554"
    @State private var isLoading: Bool = false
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
                            Text("\(dev.ip):\(dev.tcpPort)")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(DoLynkTheme.textSecondary)
                        }
                    }
                }

                Section {
                    Button {
                        Task { await loadCurrentPorts() }
                    } label: {
                        HStack {
                            if isLoading { ProgressView() }
                            else { Image(systemName: "arrow.down.circle.fill").foregroundColor(DoLynkTheme.primaryBlue) }
                            Text(isLoading ? "Đang tải Port hiện tại..." : "Load Port hiện tại")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(DoLynkTheme.primaryBlue)
                        }
                    }
                    .disabled(targetDevices.isEmpty || isLoading || isProcessing)

                    HStack {
                        Text("Cổng TCP (37777)")
                        Spacer()
                        TextField("37777", text: $tcpPortText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    HStack {
                        Text("Cổng HTTP (80)")
                        Spacer()
                        TextField("80", text: $httpPortText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    HStack {
                        Text("Cổng RTSP (554)")
                        Spacer()
                        TextField("554", text: $rtspPortText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                } header: {
                    Text("Cấu hình cổng dịch vụ")
                } footer: {
                    Text("Thử tự động 3 phương pháp: HTTP RPC2 -> HTTP CGI -> DHIP UDP 37810.")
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
                        Task { await applyPortChange() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang cập nhật Port..." : "Lưu & Đổi Port")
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
            .navigationTitle("Đổi Port (37777)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                if let first = targetDevices.first {
                    tcpPortText = "\(first.tcpPort > 0 ? first.tcpPort : 37777)"
                    httpPortText = "\(first.httpPort > 0 ? first.httpPort : 80)"
                    rtspPortText = "\(first.rtspPort > 0 ? first.rtspPort : 554)"
                }
            }
        }
    }

    private func loadCurrentPorts() async {
        guard let dev = targetDevices.first else { return }
        isLoading = true
        if let (sid, _, _) = try? await store.resolveSession(for: dev) {
            let cfg = await DahuaRPC2Service.shared.fetchPortConfig(ip: dev.ip, port: dev.httpPort, sessionId: sid)
            tcpPortText = "\(cfg.tcpPort)"
            httpPortText = "\(cfg.httpPort)"
            rtspPortText = "\(cfg.rtspPort)"
        }
        isLoading = false
    }

    private func applyPortChange() async {
        guard let tcp = Int(tcpPortText), (1...65535).contains(tcp),
              let http = Int(httpPortText), (1...65535).contains(http),
              let rtsp = Int(rtspPortText), (1...65535).contains(rtsp) else {
            return
        }

        isProcessing = true
        results = targetDevices.map {
            BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang đổi Port (PP1->PP2->PP3)...")
        }

        for idx in results.indices {
            let dev = results[idx].device
            var done = false

            if let (sid, user, pass) = try? await store.resolveSession(for: dev) {
                if let methodUsed = try? await DahuaRPC2Service.shared.setPortConfig(
                    ip: dev.ip,
                    port: dev.httpPort,
                    sessionId: sid,
                    username: user,
                    password: pass,
                    tcpPort: tcp,
                    httpPort: http,
                    rtspPort: rtsp
                ) {
                    done = true
                    results[idx].status = .success
                    results[idx].message = "Đã đổi Port (\(methodUsed)): TCP=\(tcp)"
                }
            }

            if !done {
                let pass = !dev.password.isEmpty ? dev.password : (store.presetPasswords.first?.password ?? "admin")
                let ok = await DHIPScannerService.shared.modifyPortViaDHIP(
                    device: dev,
                    tcpPort: tcp,
                    httpPort: http,
                    rtspPort: rtsp,
                    username: dev.username.isEmpty ? "admin" : dev.username,
                    password: pass
                )
                if ok {
                    results[idx].status = .success
                    results[idx].message = "Đã đổi Port (PP3: DHIP 37810): TCP=\(tcp)"
                } else {
                    results[idx].status = .failed
                    results[idx].message = "Không thể đổi Port qua RPC2, CGI và DHIP."
                }
            }
        }
        isProcessing = false
    }
}
