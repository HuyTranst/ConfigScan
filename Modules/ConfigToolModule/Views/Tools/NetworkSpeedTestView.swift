import SwiftUI

struct NetworkSpeedTestView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let devices: [DiscoveredDevice]

    @State private var selectedIP: String = ""
    @State private var isTesting: Bool = false
    @State private var avgLatencyMs: Double?
    @State private var throughputMbps: Double?
    @State private var statusMessage: String = "Chọn thiết bị hoặc nhập IP để đo độ ổn định kết nối LAN."

    var body: some View {
        NavigationStack {
            Form {
                Section("Thiết bị kiểm tra") {
                    if !devices.isEmpty {
                        Picker("Chọn từ danh sách", selection: $selectedIP) {
                            ForEach(devices) { dev in
                                Text("\(dev.displayName) (\(dev.ip))").tag(dev.ip)
                            }
                        }
                    }
                    TextField("Hoặc nhập IP", text: $selectedIP)
                        .keyboardType(.decimalPad)
                }

                Section("Kết quả đo LAN") {
                    HStack {
                        Text("Độ trễ trung bình (RTT)")
                        Spacer()
                        Text(avgLatencyMs.map { String(format: "%.2f ms", $0) } ?? "--")
                            .fontWeight(.bold)
                            .foregroundColor(DoLynkTheme.primaryBlue)
                    }
                    HStack {
                        Text("Tốc độ tải phản hồi")
                        Spacer()
                        Text(throughputMbps.map { String(format: "%.2f Mbps", $0) } ?? "--")
                            .fontWeight(.bold)
                            .foregroundColor(DoLynkTheme.successGreen)
                    }
                    Text(statusMessage)
                        .font(.system(size: 12))
                        .foregroundColor(DoLynkTheme.textSecondary)
                }

                Section {
                    Button {
                        Task { await runSpeedTest() }
                    } label: {
                        HStack {
                            Spacer()
                            if isTesting { ProgressView().tint(.white) }
                            Text(isTesting ? "Đang đo tốc độ..." : "Bắt đầu đo")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(selectedIP.isEmpty ? Color.gray.opacity(0.4) : DoLynkTheme.primaryBlue)
                    .disabled(selectedIP.isEmpty || isTesting)
                }
            }
            .navigationTitle("Đo tốc độ mạng LAN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                selectedIP = devices.first?.ip ?? "\(store.networkInfo.subnetPrefix).1"
            }
        }
    }

    private func runSpeedTest() async {
        isTesting = true
        statusMessage = "Đang kiểm tra RTT và băng thông HTTP..."
        var rtts: [Double] = []
        for _ in 0..<5 {
            if let ms = await NetworkToolsService.shared.tcpPing(host: selectedIP, port: 80) {
                rtts.append(ms)
            }
        }
        avgLatencyMs = rtts.isEmpty ? nil : rtts.reduce(0, +) / Double(rtts.count)

        if let dev = devices.first(where: { $0.ip == selectedIP }) {
            let start = CFAbsoluteTimeGetCurrent()
            var totalBytes = 0
            for _ in 0..<3 {
                if let data = await DahuaRPC2Service.shared.fetchSnapshot(
                    ip: dev.ip,
                    port: dev.httpPort,
                    username: dev.username,
                    password: dev.password.isEmpty ? (store.presetPasswords.first?.password ?? "admin") : dev.password
                ) {
                    totalBytes += data.count
                }
            }
            let elapsed = max(CFAbsoluteTimeGetCurrent() - start, 0.01)
            if totalBytes > 0 {
                throughputMbps = (Double(totalBytes) * 8.0) / (elapsed * 1_000_000.0)
                statusMessage = "Kiểm tra hoàn tất (\(totalBytes / 1024) KB)"
            } else {
                throughputMbps = nil
                statusMessage = "Đã đo độ trễ TCP (cần mật khẩu đúng để đo tải ảnh snapshot)"
            }
        } else {
            statusMessage = avgLatencyMs != nil ? "Đã đo xong độ trễ TCP" : "Không thể kết nối tới \(selectedIP)"
        }
        isTesting = false
    }
}
