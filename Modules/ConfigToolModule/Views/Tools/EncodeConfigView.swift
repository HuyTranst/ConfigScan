import SwiftUI

struct EncodeConfigView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var settings = VideoEncodeSettings()
    @State private var isProcessing = false
    @State private var results: [BatchProcessItem] = []

    private let codecs = ["H.265", "H.264", "H.264H"]
    private let fpsOptions = [10, 15, 20, 25, 30]
    private let mainBitrates = [512, 1024, 2048, 4096, 6144, 8192]
    private let subBitrates = [128, 256, 512, 1024]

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

                Section("Luồng chính (Main Stream)") {
                    Picker("Chuẩn nén", selection: $settings.mainCodec) {
                        ForEach(codecs, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Tốc độ khung hình (FPS)", selection: $settings.mainFPS) {
                        ForEach(fpsOptions, id: \.self) { Text("\($0) fps").tag($0) }
                    }
                    Picker("Bitrate (Kb/s)", selection: $settings.mainBitrate) {
                        ForEach(mainBitrates, id: \.self) { Text("\($0) Kb/s").tag($0) }
                    }
                }

                Section("Luồng phụ (Sub Stream)") {
                    Picker("Chuẩn nén", selection: $settings.subCodec) {
                        ForEach(codecs, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Tốc độ khung hình (FPS)", selection: $settings.subFPS) {
                        ForEach(fpsOptions, id: \.self) { Text("\($0) fps").tag($0) }
                    }
                    Picker("Bitrate (Kb/s)", selection: $settings.subBitrate) {
                        ForEach(subBitrates, id: \.self) { Text("\($0) Kb/s").tag($0) }
                    }
                }

                if !results.isEmpty {
                    Section("Kết quả") {
                        ForEach(results) { item in BatchResultRow(item: item) }
                    }
                }

                Section {
                    Button {
                        Task { await applyEncode() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang áp dụng..." : "Lưu cấu hình mã hóa")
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
            .navigationTitle("Cấu hình mã hóa Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private func applyEncode() async {
        isProcessing = true
        results = targetDevices.map { BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang cấu hình...") }
        for idx in results.indices {
            let dev = results[idx].device
            do {
                let (sid, _, _) = try await store.resolveSession(for: dev)
                try await DahuaRPC2Service.shared.setEncodeConfig(ip: dev.ip, port: dev.httpPort, sessionId: sid, settings: settings)
                results[idx].status = .success
                results[idx].message = "Đã lưu cấu hình mã hóa"
            } catch {
                results[idx].status = .failed
                results[idx].message = error.localizedDescription
            }
        }
        isProcessing = false
    }
}
