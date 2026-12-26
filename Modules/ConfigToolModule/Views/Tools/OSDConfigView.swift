import SwiftUI

struct OSDConfigView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var settings = OSDSettings()
    @State private var isProcessing = false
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

                Section("Hiển thị OSD") {
                    Toggle("Hiển thị tên kênh", isOn: $settings.showChannelTitle)
                    TextField("Tên kênh hiển thị", text: $settings.channelTitle)
                    Toggle("Hiển thị ngày giờ", isOn: $settings.showTimeTitle)
                }

                if !results.isEmpty {
                    Section("Kết quả") {
                        ForEach(results) { item in BatchResultRow(item: item) }
                    }
                }

                Section {
                    Button {
                        Task { await applyOSD() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang lưu..." : "Lưu cấu hình OSD")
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
            .navigationTitle("Cấu hình OSD")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                if let first = targetDevices.first {
                    settings.channelTitle = first.displayName
                }
            }
        }
    }

    private func applyOSD() async {
        isProcessing = true
        results = targetDevices.map { BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang cập nhật OSD...") }
        for idx in results.indices {
            let dev = results[idx].device
            do {
                let (sid, _, _) = try await store.resolveSession(for: dev)
                try await DahuaRPC2Service.shared.setOSDConfig(ip: dev.ip, port: dev.httpPort, sessionId: sid, settings: settings)
                results[idx].status = .success
                results[idx].message = "Đã cập nhật OSD"
            } catch {
                results[idx].status = .failed
                results[idx].message = error.localizedDescription
            }
        }
        isProcessing = false
    }
}
