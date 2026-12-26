import SwiftUI

struct NightVisionConfigView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var selectedMode: NightVisionMode = .smartDualLight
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

                Section("Chế độ hình ảnh ban đêm") {
                    ForEach(NightVisionMode.allCases) { mode in
                        Button {
                            selectedMode = mode
                        } label: {
                            HStack {
                                Text(mode.rawValue)
                                    .foregroundColor(DoLynkTheme.textPrimary)
                                Spacer()
                                if selectedMode == mode {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(DoLynkTheme.primaryBlue)
                                }
                            }
                        }
                    }
                }

                if !results.isEmpty {
                    Section("Kết quả") {
                        ForEach(results) { item in BatchResultRow(item: item) }
                    }
                }

                Section {
                    Button {
                        Task { await applyNightVision() }
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang áp dụng..." : "Lưu chế độ ban đêm")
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
            .navigationTitle("Cấu hình ban đêm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private func applyNightVision() async {
        isProcessing = true
        results = targetDevices.map { BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang cấu hình...") }
        for idx in results.indices {
            let dev = results[idx].device
            do {
                let (sid, _, _) = try await store.resolveSession(for: dev)
                try await DahuaRPC2Service.shared.setNightVisionConfig(ip: dev.ip, port: dev.httpPort, sessionId: sid, mode: selectedMode)
                results[idx].status = .success
                results[idx].message = "Đã đặt \(selectedMode.rawValue)"
            } catch {
                results[idx].status = .failed
                results[idx].message = error.localizedDescription
            }
        }
        isProcessing = false
    }
}
