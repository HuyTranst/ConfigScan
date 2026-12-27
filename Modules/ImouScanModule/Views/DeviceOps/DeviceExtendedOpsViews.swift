import SwiftUI
import CoreImage.CIFilterBuiltins

// MARK: - 1. Format thẻ nhớ / Lưu trữ

struct StorageFormatView: View {
    let rpc: RPC2Session?

    @State private var storageItems: [ImouStorageItem] = []
    @State private var isLoading: Bool = true
    @State private var isFormatting: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?
    @State private var pendingFormatItem: ImouStorageItem?

    var body: some View {
        List {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang kiểm tra thẻ nhớ / ổ lưu trữ…")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            } else if storageItems.isEmpty {
                Text("Không tìm thấy thẻ nhớ hoặc ổ cứng trên thiết bị.")
                    .font(.system(size: 14))
                    .foregroundColor(ImouTheme.c41TextSecondary)
            } else {
                ForEach(storageItems) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "sdcard.fill")
                                .foregroundColor(ImouTheme.imouOrange)
                            Text(item.name)
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text(item.status)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(item.status.lowercased() == "normal" ? ImouTheme.successGreen : ImouTheme.primaryBlue)
                        }

                        Text(String(format: "Loại: %@ • Đã dùng: %.2f GB / %.2f GB", item.type, item.usedGB, item.totalGB))
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)

                        Button(role: .destructive) {
                            pendingFormatItem = item
                        } label: {
                            HStack {
                                Spacer()
                                if isFormatting { ProgressView() }
                                Text(isFormatting ? "Đang format…" : "Format thẻ nhớ này")
                                    .font(.system(size: 14, weight: .semibold))
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .disabled(isFormatting || rpc == nil)
                    }
                    .padding(.vertical, 4)
                }
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }
        }
        .navigationTitle("Format thẻ nhớ")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Tải lại") { loadStorage() }
                    .disabled(isLoading || isFormatting)
            }
        }
        .onAppear { loadStorage() }
        .alert("Xác nhận Format thẻ nhớ", isPresented: Binding(
            get: { pendingFormatItem != nil },
            set: { if !$0 { pendingFormatItem = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingFormatItem = nil }
            Button("Format ngay", role: .destructive) {
                if let item = pendingFormatItem {
                    performFormat(item: item)
                }
                pendingFormatItem = nil
            }
        } message: {
            Text("Toàn bộ video ghi hình trên \(pendingFormatItem?.name ?? "thẻ nhớ") sẽ bị xóa vĩnh viễn và không thể khôi phục.")
        }
    }

    private func loadStorage() {
        guard let rpc else {
            isLoading = false
            errorMsg = "Chưa có phiên đăng nhập thiết bị."
            return
        }
        isLoading = true
        errorMsg = nil
        Task {
            do {
                let items = try await DahuaRPC2Client.shared.fetchStorageList(rpc: rpc)
                await MainActor.run {
                    self.storageItems = items
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMsg = error.localizedDescription
                    self.isLoading = false
                }
            }
        }
    }

    private func performFormat(item: ImouStorageItem) {
        guard let rpc else { return }
        isFormatting = true
        statusMsg = nil
        errorMsg = nil
        Task {
            do {
                try await DahuaRPC2Client.shared.formatStorage(rpc: rpc, storageName: item.name)
                await MainActor.run {
                    self.isFormatting = false
                    self.statusMsg = "Đã gửi lệnh Format \(item.name) thành công."
                    loadStorage()
                }
            } catch {
                await MainActor.run {
                    self.isFormatting = false
                    self.errorMsg = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 2. Thông báo, Chuyển động & WDR

struct CameraFeaturesView: View {
    let rpc: RPC2Session?

    @State private var pushEnabled: Bool = false
    @State private var motionEnabled: Bool = false
    @State private var wdrEnabled: Bool = false
    @State private var isLoading: Bool = true
    @State private var isSaving: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?

    var body: some View {
        Form {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang đọc trạng thái từ thiết bị…")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            }

            Section("Cảnh báo & Thông báo") {
                Toggle("Tin nhắn thông báo (Push)", isOn: $pushEnabled)
                Toggle("Phát hiện chuyển động", isOn: $motionEnabled)
            }

            Section("Hình ảnh") {
                Toggle("Chống ngược sáng thực (WDR)", isOn: $wdrEnabled)
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }

            Section {
                Button {
                    saveAll()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving { ProgressView() }
                        Text(isSaving ? "Đang áp dụng…" : "Áp dụng cấu hình")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                    }
                }
                .disabled(isLoading || isSaving || rpc == nil)
            }
        }
        .navigationTitle("Tính năng & Cảnh báo")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Load") { loadAll() }
                    .disabled(isLoading || isSaving)
            }
        }
        .onAppear { loadAll() }
    }

    private func loadAll() {
        guard let rpc else {
            isLoading = false
            errorMsg = "Chưa có phiên đăng nhập thiết bị."
            return
        }
        isLoading = true
        errorMsg = nil
        Task {
            async let p = DahuaRPC2Client.shared.getPushNotification(rpc: rpc)
            async let m = DahuaRPC2Client.shared.getMotionDetect(rpc: rpc)
            async let w = DahuaRPC2Client.shared.getWDR(rpc: rpc)
            let (pVal, mVal, wVal) = await (p, m, w)
            await MainActor.run {
                self.pushEnabled = pVal
                self.motionEnabled = mVal
                self.wdrEnabled = wVal
                self.isLoading = false
            }
        }
    }

    private func saveAll() {
        guard let rpc else { return }
        isSaving = true
        statusMsg = nil
        errorMsg = nil
        Task {
            var errors: [String] = []
            do { try await DahuaRPC2Client.shared.setPushNotification(rpc: rpc, enabled: pushEnabled) }
            catch { errors.append("Thông báo: \(error.localizedDescription)") }

            do { try await DahuaRPC2Client.shared.setMotionDetect(rpc: rpc, enabled: motionEnabled) }
            catch { errors.append("Chuyển động: \(error.localizedDescription)") }

            do { try await DahuaRPC2Client.shared.setWDR(rpc: rpc, enabled: wdrEnabled) }
            catch { errors.append("WDR: \(error.localizedDescription)") }

            await MainActor.run {
                self.isSaving = false
                if errors.isEmpty {
                    self.statusMsg = "Đã lưu toàn bộ cấu hình thành công."
                } else {
                    self.errorMsg = errors.joined(separator: "\n")
                }
            }
        }
    }
}

// MARK: - 3. Tự bảo trì theo thời gian (AutoMaintain)

struct AutoMaintainView: View {
    let rpc: RPC2Session?

    @State private var config = ImouAutoMaintainConfig()
    @State private var isLoading: Bool = true
    @State private var isSaving: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?

    private let dayOptions: [(Int, String)] = [
        (0, "Hàng ngày"),
        (1, "Thứ Hai"),
        (2, "Thứ Ba"),
        (3, "Thứ Tư"),
        (4, "Thứ Năm"),
        (5, "Thứ Sáu"),
        (6, "Thứ Bảy"),
        (7, "Chủ Nhật")
    ]

    var body: some View {
        Form {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang tải lịch bảo trì…")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            }

            Section("Lịch tự động khởi động lại") {
                Toggle("Bật tự bảo trì theo thời gian", isOn: $config.enabled)

                if config.enabled {
                    Picker("Ngày thực hiện", selection: $config.day) {
                        ForEach(dayOptions, id: \.0) { item in
                            Text(item.1).tag(item.0)
                        }
                    }

                    Stepper("Giờ: \(String(format: "%02d", config.hour))h", value: $config.hour, in: 0...23)
                    Stepper("Phút: \(String(format: "%02d", config.minute))p", value: $config.minute, in: 0...59)
                }
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }

            Section {
                Button {
                    saveConfig()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving { ProgressView() }
                        Text(isSaving ? "Đang lưu…" : "Lưu lịch tự bảo trì")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                    }
                }
                .disabled(isLoading || isSaving || rpc == nil)
            }
        }
        .navigationTitle("Tự bảo trì theo thời gian")
        .onAppear { loadConfig() }
    }

    private func loadConfig() {
        guard let rpc else {
            isLoading = false
            errorMsg = "Chưa có phiên đăng nhập thiết bị."
            return
        }
        isLoading = true
        Task {
            let loaded = await DahuaRPC2Client.shared.getAutoMaintain(rpc: rpc)
            await MainActor.run {
                self.config = loaded
                self.isLoading = false
            }
        }
    }

    private func saveConfig() {
        guard let rpc else { return }
        isSaving = true
        statusMsg = nil
        errorMsg = nil
        Task {
            do {
                try await DahuaRPC2Client.shared.setAutoMaintain(rpc: rpc, config: config)
                await MainActor.run {
                    self.isSaving = false
                    self.statusMsg = "Đã lưu cấu hình tự bảo trì."
                }
            } catch {
                await MainActor.run {
                    self.isSaving = false
                    self.errorMsg = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 4. Quy tắc lưu trữ ghi hình (Lịch trình / Liên tục / AOR)

struct RecordRuleView: View {
    let rpc: RPC2Session?

    @State private var selectedMode: ImouRecordRuleMode = .schedule
    @State private var isLoading: Bool = true
    @State private var isSaving: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?

    var body: some View {
        List {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Đang đọc quy tắc lưu trữ…")
                        .font(.system(size: 14))
                        .foregroundColor(ImouTheme.c41TextSecondary)
                }
            }

            Section("Chọn chế độ ghi hình") {
                ForEach(ImouRecordRuleMode.allCases) { mode in
                    Button {
                        applyMode(mode)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(mode.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                Spacer()
                                if selectedMode == mode {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(ImouTheme.imouOrange)
                                }
                            }
                            Text(mode.subtitle)
                                .font(.system(size: 12))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .disabled(isSaving || rpc == nil)
                }
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }
        }
        .navigationTitle("Quy tắc lưu trữ ghi hình")
        .onAppear { loadRule() }
    }

    private func loadRule() {
        guard let rpc else {
            isLoading = false
            errorMsg = "Chưa có phiên đăng nhập thiết bị."
            return
        }
        isLoading = true
        Task {
            let mode = await DahuaRPC2Client.shared.getRecordRule(rpc: rpc)
            await MainActor.run {
                self.selectedMode = mode
                self.isLoading = false
            }
        }
    }

    private func applyMode(_ mode: ImouRecordRuleMode) {
        selectedMode = mode
        guard let rpc else { return }
        isSaving = true
        statusMsg = nil
        errorMsg = nil
        Task {
            do {
                try await DahuaRPC2Client.shared.setRecordRule(rpc: rpc, mode: mode)
                await MainActor.run {
                    self.isSaving = false
                    self.statusMsg = "Đã áp dụng: \(mode.title)"
                }
            } catch {
                await MainActor.run {
                    self.isSaving = false
                    self.errorMsg = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - 5. Trích xuất mã QR thiết bị

struct DeviceQRCodeView: View {
    let device: LANDevice

    @State private var securityCode: String = ""
    @State private var useImouJSONFormat: Bool = true
    @State private var copiedBanner: Bool = false

    private let context = CIContext()
    private let filter = CIFilter.qrCodeGenerator()

    private var qrPayload: String {
        let sn = device.serialNo.trimmingCharacters(in: .whitespacesAndNewlines)
        let sc = securityCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if useImouJSONFormat {
            var dict: [String: String] = ["SN": sn]
            if !device.deviceType.isEmpty { dict["DT"] = device.deviceType }
            if !sc.isEmpty { dict["SC"] = sc }
            if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
               let str = String(data: data, encoding: .utf8) {
                return str
            }
        }
        return sc.isEmpty ? sn : "\(sn)|\(sc)"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 12) {
                    if let qrImage = generateQRCode(from: qrPayload) {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 220, height: 220)
                            .padding(16)
                            .background(Color.white)
                            .cornerRadius(16)
                            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
                    }

                    Text(device.displayName)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(ImouTheme.c40TextPrimary)

                    Text("SN: \(device.serialNo)")
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundColor(ImouTheme.primaryBlue)
                }
                .padding(.top, 16)

                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Định dạng QR chuẩn Imou (JSON)", isOn: $useImouJSONFormat)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mã an toàn / Safety Code (nếu có)")
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                        TextField("Nhập mã SC trên tem thiết bị (tùy chọn)", text: $securityCode)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Chuỗi dữ liệu QR")
                            .font(.system(size: 13))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                        Text(qrPayload)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(ImouTheme.c40TextPrimary)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ImouTheme.c54Background)
                            .cornerRadius(8)
                    }
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(14)
                .padding(.horizontal, 16)

                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = qrPayload
                        copiedBanner = true
                    } label: {
                        Label("Copy chuỗi QR", systemImage: "doc.on.doc")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(ImouTheme.primaryBlue.opacity(0.12))
                            .foregroundColor(ImouTheme.primaryBlue)
                            .cornerRadius(10)
                    }

                    if let qrImage = generateQRCode(from: qrPayload) {
                        ShareLink(item: Image(uiImage: qrImage), preview: SharePreview("QR \(device.serialNo)", image: Image(uiImage: qrImage))) {
                            Label("Chia sẻ ảnh QR", systemImage: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(ImouTheme.imouOrange)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                    }
                }
                .padding(.horizontal, 16)

                if copiedBanner {
                    Text("Đã sao chép chuỗi QR vào khay nhớ tạm.")
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            .padding(.bottom, 24)
        }
        .background(ImouTheme.c54Background.ignoresSafeArea())
        .navigationTitle("Mã QR thiết bị")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func generateQRCode(from string: String) -> UIImage? {
        filter.message = Data(string.utf8)
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        if let cgimg = context.createCGImage(scaled, from: scaled.extent) {
            return UIImage(cgImage: cgimg)
        }
        return nil
    }
}

// MARK: - 6. Đổi Port thiết bị (37777 / HTTP / RTSP)

struct DevicePortConfigView: View {
    let device: LANDevice
    let password: String
    let rpc: RPC2Session?

    @State private var tcpPortText: String = "37777"
    @State private var httpPortText: String = "80"
    @State private var rtspPortText: String = "554"
    @State private var isLoading: Bool = false
    @State private var isSaving: Bool = false
    @State private var statusMsg: String?
    @State private var errorMsg: String?

    var body: some View {
        Form {
            Section("Thiết bị") {
                HStack {
                    Text(device.displayName)
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(device.ip)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(ImouTheme.primaryBlue)
                }
            }

            Section {
                HStack {
                    Text("Cổng TCP (mặc định 37777)")
                    Spacer()
                    TextField("37777", text: $tcpPortText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                HStack {
                    Text("Cổng HTTP (mặc định 80)")
                    Spacer()
                    TextField("80", text: $httpPortText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
                HStack {
                    Text("Cổng RTSP (mặc định 554)")
                    Spacer()
                    TextField("554", text: $rtspPortText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                }
            } header: {
                Text("Cấu hình Port")
            } footer: {
                Text("Hệ thống sẽ tự động thử lần lượt 3 phương pháp: HTTP RPC2 -> HTTP CGI -> DHIP UDP 37810.")
            }

            if let statusMsg {
                Section {
                    Text(statusMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.successGreen)
                }
            }
            if let errorMsg {
                Section {
                    Text(errorMsg)
                        .font(.system(size: 13))
                        .foregroundColor(ImouTheme.c30Error)
                }
            }

            Section {
                Button {
                    savePorts()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving { ProgressView() }
                        Text(isSaving ? "Đang đổi Port…" : "Lưu & Đổi Port")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                    }
                }
                .disabled(isSaving || isLoading)
            }
        }
        .navigationTitle("Đổi Port (37777)")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Load") { loadPorts() }
                    .disabled(isLoading || isSaving)
            }
        }
        .onAppear {
            tcpPortText = "\(device.tcpPort > 0 ? device.tcpPort : 37777)"
            httpPortText = "\(device.httpPort > 0 ? device.httpPort : 80)"
            rtspPortText = "554"
            loadPorts()
        }
    }

    private func loadPorts() {
        guard let rpc else { return }
        isLoading = true
        Task {
            let cfg = await DahuaRPC2Client.shared.getPortConfig(rpc: rpc)
            await MainActor.run {
                self.tcpPortText = "\(cfg.tcpPort)"
                self.httpPortText = "\(cfg.httpPort)"
                self.rtspPortText = "\(cfg.rtspPort)"
                self.isLoading = false
            }
        }
    }

    private func savePorts() {
        guard let tcp = Int(tcpPortText), (1...65535).contains(tcp),
              let http = Int(httpPortText), (1...65535).contains(http),
              let rtsp = Int(rtspPortText), (1...65535).contains(rtsp) else {
            errorMsg = "Giá trị Port phải nằm trong khoảng 1 – 65535."
            return
        }

        isSaving = true
        statusMsg = nil
        errorMsg = nil

        Task {
            // PP1 & PP2: HTTP RPC2 -> HTTP CGI
            var resolvedRpc = rpc
            if resolvedRpc == nil {
                resolvedRpc = try? await DahuaRPC2Client.shared.login(ip: device.ip, port: device.httpPort, password: password)
            }
            if let activeRpc = resolvedRpc {
                do {
                    let methodUsed = try await DahuaRPC2Client.shared.setPortConfig(
                        rpc: activeRpc,
                        password: password,
                        tcpPort: tcp,
                        httpPort: http,
                        rtspPort: rtsp
                    )
                    await MainActor.run {
                        self.isSaving = false
                        self.statusMsg = "Đổi Port thành công (\(methodUsed)). TCP=\(tcp), HTTP=\(http), RTSP=\(rtsp)."
                    }
                    return
                } catch {
                    // Tiếp tục thử PP3 qua DHIP
                }
            }

            // PP3: DHIP UDP 37810 (DHDiscover.setConfig)
            let (ok, msg) = await DHDiscoverService.modifyDevicePortViaDHIP(
                device: device,
                password: password,
                tcpPort: tcp,
                httpPort: http,
                rtspPort: rtsp
            )
            await MainActor.run {
                self.isSaving = false
                if ok {
                    self.statusMsg = "Đổi Port thành công (PP3: DHIP 37810). TCP=\(tcp), HTTP=\(http), RTSP=\(rtsp)."
                } else {
                    self.errorMsg = msg ?? "Không thể đổi Port qua RPC2, CGI và DHIP."
                }
            }
        }
    }
}
