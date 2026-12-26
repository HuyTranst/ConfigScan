import SwiftUI

struct PingToolView: View {
    @Environment(\.dismiss) var dismiss
    let initialHost: String

    @State private var host: String = ""
    @State private var port: String = "80"
    @State private var count: Int = 5
    @State private var isRunning: Bool = false
    @State private var logs: [PingLogEntry] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Form {
                    Section("Mục tiêu kiểm tra") {
                        TextField("Địa chỉ IP (VD: 192.168.1.108)", text: $host)
                            .keyboardType(.decimalPad)
                        TextField("Cổng TCP (80 hoặc 37777)", text: $port)
                            .keyboardType(.numberPad)
                        Stepper("Số gói: \(count)", value: $count, in: 1...20)
                    }

                    Section {
                        Button {
                            Task { await runPing() }
                        } label: {
                            HStack {
                                Spacer()
                                if isRunning { ProgressView().tint(.white) }
                                Text(isRunning ? "Đang Ping..." : "Bắt đầu Ping")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .listRowBackground(host.isEmpty ? Color.gray.opacity(0.4) : DoLynkTheme.primaryBlue)
                        .disabled(host.isEmpty || isRunning)
                    }

                    if !logs.isEmpty {
                        Section("Thống kê") {
                            let successLogs = logs.compactMap(\.latencyMs)
                            let lossPct = Int((Double(logs.count - successLogs.count) / Double(logs.count)) * 100)
                            HStack {
                                statItem("Đã gửi", "\(logs.count)")
                                Spacer()
                                statItem("Mất gói", "\(lossPct)%")
                                Spacer()
                                if let avg = successLogs.isEmpty ? nil : successLogs.reduce(0, +) / Double(successLogs.count) {
                                    statItem("Trung bình", String(format: "%.1f ms", avg))
                                } else {
                                    statItem("Trung bình", "-")
                                }
                            }
                        }

                        Section("Chi tiết phản hồi") {
                            ForEach(logs) { entry in
                                HStack {
                                    Text("#\(entry.sequence)")
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(DoLynkTheme.textMuted)
                                    Text(entry.host)
                                        .font(.system(size: 13, design: .monospaced))
                                    Spacer()
                                    if let ms = entry.latencyMs {
                                        Text(String(format: "%.1f ms", ms))
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(DoLynkTheme.successGreen)
                                    } else {
                                        Text("Timeout")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(DoLynkTheme.dangerRed)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Công cụ Ping")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                host = initialHost
            }
        }
    }

    private func statItem(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundColor(DoLynkTheme.textSecondary)
            Text(value).font(.system(size: 14, weight: .bold)).foregroundColor(DoLynkTheme.textPrimary)
        }
    }

    private func runPing() async {
        isRunning = true
        logs = []
        let targetPort = UInt16(port) ?? 80
        for seq in 1...count {
            let ms = await NetworkToolsService.shared.tcpPing(host: host, port: targetPort)
            logs.append(PingLogEntry(sequence: seq, host: host, latencyMs: ms, success: ms != nil, timestamp: Date()))
            try? await Task.sleep(nanoseconds: 350_000_000)
        }
        isRunning = false
    }
}
