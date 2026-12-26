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
    @State private var isProcessing: Bool = false
    @State private var isLoadingInfo: Bool = false
    @State private var loadedDeviceTime: String?
    @State private var loadedNTPStatus: String?
    @State private var loadError: String?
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
                        Task { await loadCurrentTimeSettings() }
                    } label: {
                        HStack {
                            if isLoadingInfo {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundColor(DoLynkTheme.primaryBlue)
                            }
                            Text(isLoadingInfo ? "Đang tải thông số từ thiết bị..." : "Load thông số hiện tại")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(DoLynkTheme.primaryBlue)
                        }
                    }
                    .disabled(targetDevices.isEmpty || isLoadingInfo || isProcessing)

                    if let devTime = loadedDeviceTime {
                        HStack {
                            Text("Giờ trên thiết bị")
                            Spacer()
                            Text(devTime)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(.primary)
                        }
                    }
                    if let ntpStatus = loadedNTPStatus {
                        HStack {
                            Text("Trạng thái NTP")
                            Spacer()
                            Text(ntpStatus)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(DoLynkTheme.textSecondary)
                        }
                    }
                    if let err = loadError {
                        Text(err)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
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

    private func loadCurrentTimeSettings() async {
        guard let dev = targetDevices.first else { return }
        isLoadingInfo = true
        loadError = nil
        do {
            let (sid, _, _) = try await store.resolveSession(for: dev)
            let info = try await DahuaRPC2Service.shared.fetchTimeAndNTPConfig(
                ip: dev.ip,
                port: dev.httpPort,
                sessionId: sid
            )
            loadedDeviceTime = info.currentTime
            loadedNTPStatus = "\(info.ntpEnabled ? "Đang bật" : "Đang tắt") (\(info.ntpServer):\(info.ntpPort))"
            enableNTP = info.ntpEnabled
            ntpServer = info.ntpServer
            ntpPort = info.ntpPort
            if timeZones.contains(where: { $0.id == info.timeZoneIndex }) {
                selectedTimeZoneIndex = info.timeZoneIndex
            }
        } catch {
            loadError = "Không tải được thông số (\(dev.ip)): \(error.localizedDescription)"
        }
        isLoadingInfo = false
    }
}
