import SwiftUI

struct FactoryResetView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    let targetDevices: [DiscoveredDevice]

    @State private var keepNetworkConfig: Bool = true
    @State private var showConfirm: Bool = false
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
                            Text(dev.ip).font(.system(size: 13, design: .monospaced)).foregroundColor(DoLynkTheme.textSecondary)
                        }
                    }
                }

                Section("Tùy chọn khôi phục") {
                    Toggle("Giữ lại cấu hình IP / Mạng", isOn: $keepNetworkConfig)
                    Text("Cảnh báo: Khôi phục cài đặt gốc sẽ đưa toàn bộ thông số hình ảnh, OSD, lịch ghi hình về mặc định.")
                        .font(.system(size: 12))
                        .foregroundColor(DoLynkTheme.dangerRed)
                }

                if !results.isEmpty {
                    Section("Kết quả") {
                        ForEach(results) { item in BatchResultRow(item: item) }
                    }
                }

                Section {
                    Button {
                        showConfirm = true
                    } label: {
                        HStack {
                            Spacer()
                            if isProcessing { ProgressView().tint(.white) }
                            Text(isProcessing ? "Đang khôi phục..." : "Khôi phục cài đặt gốc")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(targetDevices.isEmpty ? Color.gray.opacity(0.4) : DoLynkTheme.dangerRed)
                    .disabled(targetDevices.isEmpty || isProcessing)
                }
            }
            .navigationTitle("Khôi phục cài đặt gốc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .alert("Xác nhận khôi phục gốc?", isPresented: $showConfirm) {
                Button("Hủy", role: .cancel) {}
                Button("Khôi phục", role: .destructive) {
                    Task { await runReset() }
                }
            } message: {
                Text("Hành động này sẽ khôi phục \(targetDevices.count) thiết bị về mặc định nhà sản xuất.")
            }
        }
    }

    private func runReset() async {
        isProcessing = true
        results = targetDevices.map { BatchProcessItem(id: $0.id, device: $0, status: .processing, message: "Đang gửi lệnh...") }
        for idx in results.indices {
            let dev = results[idx].device
            do {
                let (sid, _, _) = try await store.resolveSession(for: dev)
                try await DahuaRPC2Service.shared.factoryReset(ip: dev.ip, port: dev.httpPort, sessionId: sid, keepNetwork: keepNetworkConfig)
                results[idx].status = .success
                results[idx].message = "Đã gửi lệnh khôi phục gốc"
            } catch {
                results[idx].status = .failed
                results[idx].message = error.localizedDescription
            }
        }
        isProcessing = false
    }
}
