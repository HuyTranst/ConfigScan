import SwiftUI

struct DahuaTimeZoneOption: Identifiable, Hashable {
    let id: Int // SDK_TIME_ZONE_TYPE index
    let title: String
}

struct TimeSyncView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var syncWithPhone: Bool = true
    @State private var enableNTP: Bool = true
    @State private var selectedTimeZoneIndex: Int = 12 // Mặc định UTC+07:00 (Bangkok, Hà Nội, Jakarta)
    @State private var ntpServer: String = "time.windows.com"
    @State private var ntpPort: Int = 123
    @State private var isLoadingInfo: Bool = false
    @State private var loadedInfoText: String?
    @State private var loadErrorText: String?
    @State private var isProcessing: Bool = false
    @State private var results: [BatchProcessItem] = []

    private let timeZones: [DahuaTimeZoneOption] = [
        DahuaTimeZoneOption(id: 0, title: "UTC+00:00 (London, Dublin)"),
        DahuaTimeZoneOption(id: 1, title: "UTC+01:00 (Berlin, Paris)"),
        DahuaTimeZoneOption(id: 2, title: "UTC+02:00 (Cairo, Athens)"),
        DahuaTimeZoneOption(id: 3, title: "UTC+03:00 (Moscow, Riyadh)"),
        DahuaTimeZoneOption(id: 5, title: "UTC+04:00 (Dubai, Baku)"),
        DahuaTimeZoneOption(id: 7, title: "UTC+05:00 (Tashkent)"),
        DahuaTimeZoneOption(id: 10, title: "UTC+06:00 (Dhaka)"),
        DahuaTimeZoneOption(id: 12, title: "UTC+07:00 (Hà Nội, Bangkok, Jakarta)"),
        DahuaTimeZoneOption(id: 13, title: "UTC+08:00 (Bắc Kinh, Singapore)"),
        DahuaTimeZoneOption(id: 14, title: "UTC+09:00 (Tokyo, Seoul)"),
        DahuaTimeZoneOption(id: 16, title: "UTC+10:00 (Sydney)"),
        DahuaTimeZoneOption(id: 19, title: "UTC+12:00 (Auckland)")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Thiết bị đồng bộ (\(targetDevices.count))") {
                    ForEach(targetDevices) { dev in
                        HStack {
                            Text(dev.displayName).font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Text(dev.ip).font(.system(size: 13, design: .monospaced)).foregroundColor(DoLynkTheme.textSecondary)
                        }
                    }
                }

                Section("Tùy chọn thời gian & NTP") {
                    Button {
                        Task { await loadCurrentInfo() }
                    } label: {
                        HStack(spacing: 8) {
                            if isLoadingInfo {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundColor(DoLynkTheme.primaryBlue)
                            }
                            Text(isLoadingInfo ? "Đang tải thông số..." : "Load thông số hiện tại")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(DoLynkTheme.primaryBlue)
                            Spacer()
                        }
                    }
                    .disabled(targetDevices.isEmpty || isLoadingInfo)

                    if let loadedInfoText {
                        Text(loadedInfoText)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(DoLynkTheme.textPrimary)
                            .padding(.vertical, 4)
                    }

                    if let loadErrorText {
                        Text(loadErrorText)
                            .font(.system(size: 12.5))
                            .foregroundColor(DoLynkTheme.dangerRed)
                    }

                    Toggle("Đồng bộ theo giờ điện thoại", isOn: $syncWithPhone)
                    Toggle("Tự động bật máy chủ NTP", isOn: $enableNTP)
                    Picker("Múi giờ (TimeZone)", selection: $selectedTimeZoneIndex) {
                        ForEach(timeZones) { tz in
                            Text(tz.title).tag(tz.id)
                        }
                    }
                    if enableNTP {
                        TextField("NTP Server", text: $ntpServer)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Stepper("Cổng NTP: \(ntpPort)", value: $ntpPort, in: 1...65535)
                    }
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
                        Task { await runTimeSync() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang đồng bộ..." : "Đồng bộ ngay (Bật NTP + UTC+7)")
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
            .navigationTitle("Đồng bộ thời gian")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private func loadCurrentInfo() async {
        guard let dev = targetDevices.first else { return }
        isLoadingInfo = true
        loadErrorText = nil
        do {
            let (sid, _, _) = try await store.resolveSession(for: dev)
            let info = try await DahuaRPC2Service.shared.getNTPConfigAndTime(
                ip: dev.ip,
                port: dev.httpPort,
                sessionId: sid
            )
            enableNTP = info.enabled
            ntpServer = info.server
            ntpPort = info.ntpPort
            if timeZones.contains(where: { $0.id == info.timeZone }) {
                selectedTimeZoneIndex = info.timeZone
            }
            let tzLabel = timeZones.first(where: { $0.id == info.timeZone })?.title ?? "Index \(info.timeZone)"
            loadedInfoText = """
            • Thiết bị: \(dev.ip)
            • Giờ trên cam: \(info.currentTime)
            • NTP: \(info.enabled ? "Đang bật" : "Đang tắt")
            • Máy chủ: \(info.server):\(info.ntpPort)
            • Múi giờ: \(tzLabel)
            """
        } catch {
            loadErrorText = "Không đọc được thông số từ \(dev.ip): \(error.localizedDescription)"
        }
        isLoadingInfo = false
    }

    private func runTimeSync() async {
        isProcessing = true
        results = targetDevices.map {
            BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang bật NTP & đồng bộ giờ...")
        }

        for idx in results.indices {
            let dev = results[idx].device
            do {
                let (sid, _, _) = try await store.resolveSession(for: dev)
                try await DahuaRPC2Service.shared.setNTPConfig(
                    ip: dev.ip,
                    port: dev.httpPort,
                    sessionId: sid,
                    enabled: enableNTP,
                    server: ntpServer,
                    ntpPort: ntpPort,
                    timeZoneIndex: selectedTimeZoneIndex
                )
                if syncWithPhone {
                    try await DahuaRPC2Service.shared.syncTime(ip: dev.ip, port: dev.httpPort, sessionId: sid, date: Date())
                }
                results[idx].status = .success
                results[idx].message = "Đã đồng bộ giờ (NTP: \(enableNTP ? "Bật" : "Tắt"), UTC+7)"
            } catch {
                results[idx].status = .failed
                results[idx].message = error.localizedDescription
            }
        }
        isProcessing = false
    }
}
