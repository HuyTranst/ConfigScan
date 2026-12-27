import SwiftUI

struct DeviceSyncTimeView: View {
    let devices: [LANDevice]
    let password: String
    let onDone: () -> Void

    @State private var syncWithPhone: Bool = true
    @State private var customDate: Date = Date()
    @State private var isLoadingInfo: Bool = false
    @State private var loadedInfo: ImouTimeNTPInfo?
    @State private var loadError: String?
    @State private var batchItems: [BatchResultItem] = []
    @State private var showResult: Bool = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Đồng bộ thời gian")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .padding(.horizontal, 24)
                            .padding(.top, 16)

                        VStack(spacing: 0) {
                            Button {
                                syncWithPhone = true
                            } label: {
                                HStack {
                                    Text("Đồng bộ với điện thoại thông minh này")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    Image(systemName: syncWithPhone ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(syncWithPhone ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)
                                }
                                .padding(20)
                            }
                            .buttonStyle(.plain)

                            Divider().padding(.horizontal, 20)

                            Button {
                                syncWithPhone = false
                            } label: {
                                HStack {
                                    Text("Tùy chỉnh")
                                        .font(.system(size: 16))
                                        .foregroundColor(ImouTheme.c40TextPrimary)
                                    Spacer()
                                    Image(systemName: !syncWithPhone ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(!syncWithPhone ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)
                                }
                                .padding(20)
                            }
                            .buttonStyle(.plain)

                            if !syncWithPhone {
                                DatePicker("Thời gian", selection: $customDate)
                                    .datePickerStyle(.graphical)
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 12)
                            }
                        }
                        .background(Color.white)

                        HStack(spacing: 8) {
                            Image(systemName: "clock.badge.checkmark.fill")
                                .foregroundColor(ImouTheme.primaryBlue)
                            Text("Tự động bật đồng bộ NTP (pool.ntp.org) và đặt múi giờ UTC+07:00.")
                                .font(.system(size: 13))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                        .padding(.horizontal, 24)

                        // Phần Load thông tin thiết bị & NTP
                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                loadCurrentTimeInfo()
                            } label: {
                                HStack(spacing: 8) {
                                    if isLoadingInfo {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "arrow.down.circle.fill")
                                            .foregroundColor(ImouTheme.primaryBlue)
                                    }
                                    Text(isLoadingInfo ? "Đang tải thông tin từ thiết bị..." : "Load thông tin thiết bị & NTP")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(ImouTheme.primaryBlue)
                                    Spacer()
                                }
                                .padding(16)
                                .background(Color.white)
                                .cornerRadius(12)
                            }
                            .buttonStyle(.plain)
                            .disabled(devices.isEmpty || isLoadingInfo)

                            if let info = loadedInfo {
                                VStack(spacing: 10) {
                                    infoLine("Giờ thiết bị", info.currentTime)
                                    Divider()
                                    infoLine("Trạng thái NTP", info.ntpEnabled ? "Đang bật" : "Đang tắt")
                                    Divider()
                                    infoLine("Máy chủ NTP", "\(info.ntpServer):\(info.ntpPort)")
                                    Divider()
                                    infoLine("Múi giờ (Index)", "\(info.timeZone)")
                                }
                                .padding(16)
                                .background(Color.white)
                                .cornerRadius(12)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }

                            if let loadError {
                                Text(loadError)
                                    .font(.system(size: 13))
                                    .foregroundColor(ImouTheme.c30Error)
                                    .padding(.horizontal, 4)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .background(ImouTheme.c54Background)

                Button("Bắt đầu đồng bộ hóa") {
                    startSync()
                }
                .buttonStyle(ImouPrimaryButtonStyle())
                .padding(16)
                .background(Color.white)
            }

            NavigationLink(
                destination: BatchExecutionResultView(
                    title: "Kết quả Thực thi Lệnh",
                    items: batchItems,
                    onDone: onDone
                ),
                isActive: $showResult
            ) { EmptyView() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startSync() {
        let targetDate = syncWithPhone ? Date() : customDate
        batchItems = devices.map { BatchResultItem(id: $0.id, device: $0, state: .running) }
        showResult = true

        Task {
            for idx in batchItems.indices {
                let dev = batchItems[idx].device
                do {
                    let rpc = try await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: password)
                    do {
                        try await DahuaRPC2Client.shared.syncTime(rpc: rpc, date: targetDate, enableNTPPlus7: true)
                        await DahuaRPC2Client.shared.logout(rpc: rpc)
                        await MainActor.run {
                            batchItems[idx].state = .success("Đã đồng bộ giờ, bật NTP & múi giờ +7")
                        }
                    } catch {
                        await DahuaRPC2Client.shared.logout(rpc: rpc)
                        throw error
                    }
                } catch {
                    await MainActor.run {
                        batchItems[idx].state = .failed(error.localizedDescription)
                    }
                }
            }
        }
    }

    private func infoLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(ImouTheme.c41TextSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(ImouTheme.c40TextPrimary)
        }
    }

    private func loadCurrentTimeInfo() {
        guard let dev = devices.first else { return }
        isLoadingInfo = true
        loadError = nil
        Task {
            do {
                let rpc = try await DahuaRPC2Client.shared.login(ip: dev.ip, port: dev.httpPort, password: password)
                let info = try await DahuaRPC2Client.shared.fetchTimeAndNTPInfo(rpc: rpc)
                await DahuaRPC2Client.shared.logout(rpc: rpc)
                await MainActor.run {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        self.loadedInfo = info
                        self.isLoadingInfo = false
                    }
                }
            } catch {
                await MainActor.run {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.loadError = "Không tải được thông tin (\(dev.ip)): \(error.localizedDescription)"
                        self.isLoadingInfo = false
                    }
                }
            }
        }
    }
}
