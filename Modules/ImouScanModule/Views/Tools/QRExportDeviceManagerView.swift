import SwiftUI
import PhotosUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import CryptoKit
import zlib

// MARK: - Model & Storage (Đồng bộ KBView Plus)

struct KBViewSavedDevice: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var deviceName: String
    var sn: String
    var username: String = "admin"
    var password: String = ""
    var port: Int = 37777
    var channelCount: Int = 1
    var deviceType: Int = 0
    var moduleType: Int = 0
    var previewType: Int = 1
    var playbackType: Int = 2
    var isSupportZero: Bool = false
    var cloudStatus: String = "local"
    var deviceModel: String = ""
    var createdAt: Date = Date()
}

final class KBViewDeviceStore: ObservableObject {
    static let shared = KBViewDeviceStore()
    private let key = "ConfigScan.KBViewDevices.v1"

    @Published var devices: [KBViewSavedDevice] = [] {
        didSet { save() }
    }

    private init() {
        load()
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([KBViewSavedDevice].self, from: data) {
            devices = decoded
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(devices) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func upsert(_ dev: KBViewSavedDevice) {
        if let idx = devices.firstIndex(where: { $0.id == dev.id || $0.sn.caseInsensitiveCompare(dev.sn) == .orderedSame }) {
            devices[idx] = dev
        } else {
            devices.insert(dev, at: 0)
        }
    }

    func delete(id: UUID) {
        devices.removeAll { $0.id == id }
    }
}

// MARK: - GZIP + DMSS QR Codec (Tương thích 100% KBView Plus)

private enum KBViewQRCodec {
    static func md5Upper(_ text: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    static func gzipCompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        let initStatus = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            MAX_WBITS + 16,
            MAX_MEM_LEVEL,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else { return nil }
        defer { deflateEnd(&stream) }

        var output = Data(capacity: data.count)
        let chunkSize = 16384
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let ok = data.withUnsafeBytes { rawPtr -> Bool in
            guard let base = rawPtr.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: base)
            stream.avail_in = uInt(data.count)

            var status: Int32 = Z_OK
            repeat {
                buffer.withUnsafeMutableBytes { outRaw in
                    stream.next_out = outRaw.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    status = deflate(&stream, Z_FINISH)
                }
                let written = chunkSize - Int(stream.avail_out)
                if written > 0 {
                    output.append(buffer, count: written)
                }
            } while status == Z_OK

            return status == Z_STREAM_END
        }
        return ok ? output : nil
    }

    static func gzipDecompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            MAX_WBITS + 16,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else { return nil }
        defer { inflateEnd(&stream) }

        var output = Data(capacity: data.count * 2)
        let chunkSize = 16384
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let ok = data.withUnsafeBytes { rawPtr -> Bool in
            guard let base = rawPtr.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: base)
            stream.avail_in = uInt(data.count)

            var status: Int32 = Z_OK
            repeat {
                buffer.withUnsafeMutableBytes { outRaw in
                    stream.next_out = outRaw.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    status = inflate(&stream, Z_NO_FLUSH)
                }
                let written = chunkSize - Int(stream.avail_out)
                if written > 0 {
                    output.append(buffer, count: written)
                }
            } while status == Z_OK

            return status == Z_STREAM_END
        }
        return ok ? output : nil
    }

    static func encodePayload(devices: [KBViewSavedDevice], qrPassword: String) throws -> String {
        guard !devices.isEmpty else {
            throw NSError(domain: "QR", code: -1, userInfo: [NSLocalizedDescriptionKey: "Chưa chọn thiết bị để xuất QR."])
        }
        let arr: [[String: Any]] = devices.map { d in
            [
                "moduleType": d.moduleType,
                "deviceType": d.deviceType,
                "ip": d.sn,
                "port": d.port > 0 ? d.port : 37777,
                "deviceName": d.deviceName,
                "userName": d.username.isEmpty ? "admin" : d.username,
                "passWord": d.password,
                "previewType": d.previewType,
                "playbackType": max(0, d.playbackType - 1),
                "channelCount": max(1, d.channelCount),
                "isSupportZero": d.isSupportZero
            ]
        }
        let jsonData = try JSONSerialization.data(withJSONObject: arr, options: [])
        guard let gz = gzipCompress(jsonData) else {
            throw NSError(domain: "QR", code: -2, userInfo: [NSLocalizedDescriptionKey: "Không thể nén dữ liệu GZIP."])
        }
        let b64 = gz.base64EncodedString()
        let pwd = qrPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        if pwd.isEmpty {
            return b64
        }
        return "DMSS:\(md5Upper(pwd)):\(b64)"
    }

    static func decodePayload(qrText: String, qrPassword: String) throws -> [[String: Any]] {
        var payload = qrText.trimmingCharacters(in: .whitespacesAndNewlines)
        if payload.contains("DMSS:") {
            let parts = payload.components(separatedBy: ":")
            guard parts.count >= 3, parts[0] == "DMSS" else {
                throw NSError(domain: "QR", code: -3, userInfo: [NSLocalizedDescriptionKey: "Định dạng DMSS header không hợp lệ."])
            }
            let pwd = qrPassword.trimmingCharacters(in: .whitespacesAndNewlines)
            if !pwd.isEmpty && md5Upper(pwd) != parts[1] {
                throw NSError(domain: "QR", code: -66, userInfo: [NSLocalizedDescriptionKey: "Sai mật khẩu giải mã QR (-66)."])
            }
            payload = parts[2]
        }
        guard let rawGzip = Data(base64Encoded: payload, options: .ignoreUnknownCharacters),
              let jsonBytes = gzipDecompress(rawGzip),
              let arr = try JSONSerialization.jsonObject(with: jsonBytes) as? [[String: Any]] else {
            throw NSError(domain: "QR", code: -4, userInfo: [NSLocalizedDescriptionKey: "Không thể giải mã chuỗi QR KBView Plus."])
        }
        return arr
    }

    static func parseDeviceLabelQR(_ qrText: String) -> (sn: String, password: String, deviceName: String, username: String)? {
        let text = qrText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        // Thử giải mã QR Backup KBView Plus không mật khẩu
        if !text.hasPrefix("{"), !text.contains("DMSS:"), text.count > 40,
           let devices = try? decodePayload(qrText: text, qrPassword: ""),
           let first = devices.first {
            let sn = ((first["ip"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let pwd = (first["passWord"] as? String) ?? ""
            let name = (first["deviceName"] as? String) ?? ""
            let user = (first["userName"] as? String) ?? "admin"
            if !sn.isEmpty {
                return (sn, pwd, name, user.isEmpty ? "admin" : user)
            }
        }

        let inner: String
        if text.hasPrefix("{") && text.hasSuffix("}") && text.count >= 2 {
            inner = String(text.dropFirst().dropLast())
        } else {
            inner = text
        }

        var sn = ""
        var password = ""
        var deviceName = ""

        if inner.contains(",") || inner.contains(";") {
            let sep: Character = inner.contains(",") ? "," : ";"
            let parts = inner.split(separator: sep).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            var kv: [String: String] = [:]
            for part in parts {
                if let colon = part.firstIndex(of: ":") {
                    let k = String(part[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    let v = String(part[part.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    kv[k] = v
                }
            }
            sn = kv["SN"] ?? kv["S"] ?? ""
            password = kv["SC"] ?? kv["PWD"] ?? kv["PASSWORD"] ?? kv["RC"] ?? ""
            deviceName = kv["DT"] ?? kv["MODEL"] ?? ""
            if sn.isEmpty && parts.count == 4 && !parts[0].contains(":") {
                sn = parts[0]
                deviceName = parts[1]
            }
        } else if let colon = inner.firstIndex(of: ":") {
            let k = String(inner[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let v = String(inner[inner.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            sn = (k == "SN") ? v : k
        } else {
            sn = inner
        }

        let cleanSn = sn.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression).uppercased()
        guard !cleanSn.isEmpty else { return nil }
        return (cleanSn, password, deviceName, "admin")
    }

    static func generateQRImage(from text: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "L"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        let targetSize = CGSize(width: 420, height: 420)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { ctx in
            ctx.cgContext.interpolationQuality = .none
            UIImage(cgImage: cgImage).draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    static func detectQRString(in image: UIImage) -> String? {
        guard let ciImage = CIImage(image: image) else { return nil }
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let features = detector?.features(in: ciImage) as? [CIQRCodeFeature]
        return features?.first?.messageString
    }
}

// MARK: - Easy4IP Cloud Auth Client (Xác thực SN giống cloud_auth.py)

private final class Easy4IPCloudVerifier {
    static let shared = Easy4IPCloudVerifier()
    private let host = "https://openapi.easy4ip.com:443"
    private let appId = "lc25abd8154e3242de"
    private let appSecret = "28da51443e2b4e979715eecdf8e0a1"

    func verifyDevice(sn: String) async -> (onlineStatus: String, model: String, channelCount: Int) {
        do {
            let tokenUrl = URL(string: "\(host)/openapi/accessToken")!
            let ts = "\(Int(Date().timeIntervalSince1970))"
            let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let sign = md5Lower("time:\(ts),nonce:\(nonce),appSecret:\(appSecret)")
            let body1: [String: Any] = [
                "id": "\(Int.random(in: 1000...999999))",
                "system": ["ver": "1.0", "sign": sign, "appId": appId, "time": ts, "nonce": nonce],
                "params": [:]
            ]
            var req1 = URLRequest(url: tokenUrl)
            req1.httpMethod = "POST"
            req1.timeoutInterval = 8
            req1.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req1.httpBody = try JSONSerialization.data(withJSONObject: body1)
            let (d1, _) = try await URLSession.shared.data(for: req1)
            guard let j1 = try JSONSerialization.jsonObject(with: d1) as? [String: Any],
                  let res1 = j1["result"] as? [String: Any],
                  let data1 = res1["data"] as? [String: Any],
                  let token = data1["accessToken"] as? String else {
                return ("local", "", 1)
            }
            let domain = (data1["currentDomain"] as? String) ?? host
            let onlineUrl = URL(string: "\(domain)/openapi/deviceOnline")!
            let ts2 = "\(Int(Date().timeIntervalSince1970))"
            let nonce2 = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let sign2 = md5Lower("time:\(ts2),nonce:\(nonce2),appSecret:\(appSecret)")
            let body2: [String: Any] = [
                "id": "\(Int.random(in: 1000...999999))",
                "system": ["ver": "1.0", "sign": sign2, "appId": appId, "time": ts2, "nonce": nonce2],
                "params": ["token": token, "deviceId": sn]
            ]
            var req2 = URLRequest(url: onlineUrl)
            req2.httpMethod = "POST"
            req2.timeoutInterval = 8
            req2.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req2.httpBody = try JSONSerialization.data(withJSONObject: body2)
            let (d2, _) = try await URLSession.shared.data(for: req2)
            if let j2 = try JSONSerialization.jsonObject(with: d2) as? [String: Any],
               let res2 = j2["result"] as? [String: Any],
               let data2 = res2["data"] as? [String: Any] {
                let onLine = (data2["onLine"] as? String) == "1" || (data2["onLine"] as? Int) == 1
                return (onLine ? "online" : "offline", "", 1)
            }
        } catch {
        }
        return ("local", "", 1)
    }

    private func md5Lower(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Camera QR Scanner View (AVCaptureSession)

private struct CameraQRScannerSheet: UIViewControllerRepresentable {
    let onScanned: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> QRScannerController {
        let vc = QRScannerController()
        vc.onCodeFound = { code in
            onScanned(code)
            dismiss()
        }
        vc.onCancel = { dismiss() }
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerController, context: Context) {}

    final class QRScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCodeFound: ((String) -> Void)?
        var onCancel: (() -> Void)?
        private let session = AVCaptureSession()
        private var previewLayer: AVCaptureVideoPreviewLayer?
        private var didEmit = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black

            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                showFallbackLabel("Không thể mở Camera trên thiết bị này.")
                return
            }
            session.addInput(input)

            let output = AVCaptureMetadataOutput()
            if session.canAddOutput(output) {
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr, .ean13, .code128]
            }

            let preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            preview.frame = view.bounds
            view.layer.addSublayer(preview)
            previewLayer = preview

            let closeBtn = UIButton(type: .system)
            closeBtn.setTitle("Đóng", for: .normal)
            closeBtn.setTitleColor(.white, for: .normal)
            closeBtn.backgroundColor = UIColor.black.withAlphaComponent(0.65)
            closeBtn.layer.cornerRadius = 8
            closeBtn.frame = CGRect(x: 20, y: 54, width: 84, height: 38)
            closeBtn.addTarget(self, action: #selector(didTapClose), for: .touchUpInside)
            view.addSubview(closeBtn)

            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.session.startRunning()
            }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            previewLayer?.frame = view.bounds
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            if session.isRunning {
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    self?.session.stopRunning()
                }
            }
        }

        @objc private func didTapClose() {
            onCancel?()
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !didEmit,
                  let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let val = obj.stringValue, !val.isEmpty else { return }
            didEmit = true
            AudioServicesPlaySystemSound(SystemSoundID(kSystemSoundID_Vibrate))
            onCodeFound?(val)
        }

        private func showFallbackLabel(_ msg: String) {
            let lbl = UILabel(frame: CGRect(x: 24, y: 200, width: view.bounds.width - 48, height: 80))
            lbl.text = msg
            lbl.textColor = .white
            lbl.numberOfLines = 0
            lbl.textAlignment = .center
            view.addSubview(lbl)
        }
    }
}

// MARK: - Main View: Device Manager & QR Export

private struct ExportedQRItem: Identifiable {
    let id = UUID()
    let image: UIImage
    let payloadString: String
    let deviceCount: Int
    let hasPassword: Bool
}

struct QRExportDeviceManagerView: View {
    @StateObject private var store = KBViewDeviceStore.shared
    @State private var searchQuery: String = ""
    @State private var selectedIDs: Set<UUID> = []
    @State private var qrPassword: String = ""
    @State private var showQRPassword: Bool = false

    @State private var editingDevice: KBViewSavedDevice?
    @State private var showAddSheet: Bool = false
    @State private var exportedQRItem: ExportedQRItem?
    @State private var bannerMessage: String?
    @State private var errorMessage: String?

    private var filteredDevices: [KBViewSavedDevice] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return store.devices }
        return store.devices.filter {
            $0.deviceName.lowercased().contains(q) || $0.sn.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Thanh tìm kiếm + Add Device
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(ImouTheme.c41TextSecondary)
                        TextField("Tìm tên hoặc SN...", text: $searchQuery)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(ImouTheme.c54Background)
                    .cornerRadius(10)

                    Button {
                        editingDevice = nil
                        showAddSheet = true
                    } label: {
                        Label("Thêm", systemImage: "plus.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(ImouTheme.imouOrange)
                            .cornerRadius(10)
                    }
                }

                Text("Xuất mã QR để thêm vào phần mềm DMSS và KBView Plus")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(ImouTheme.primaryBlue)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !store.devices.isEmpty {
                    HStack(spacing: 10) {
                        Button {
                            if selectedIDs.count == filteredDevices.count {
                                selectedIDs.removeAll()
                            } else {
                                selectedIDs = Set(filteredDevices.map(\.id))
                            }
                        } label: {
                            Text(selectedIDs.count == filteredDevices.count && !filteredDevices.isEmpty ? "Bỏ chọn tất cả" : "Chọn tất cả (\(filteredDevices.count))")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(ImouTheme.primaryBlue)
                        }
                        Spacer()
                        Text("Đã chọn: \(selectedIDs.count)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(ImouTheme.imouOrange)
                    }
                }
            }
            .padding(14)
            .background(Color.white)

            if filteredDevices.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 48))
                        .foregroundColor(ImouTheme.c41TextSecondary.opacity(0.6))
                    Text("Chưa có thiết bị nào")
                        .font(.headline)
                        .foregroundColor(ImouTheme.c40TextPrimary)
                    Text("Nhấn \"Thêm\" để thêm thiết bị bằng quét Camera, chọn ảnh QR từ thư viện hoặc nhập SN.")
                        .font(.caption)
                        .foregroundColor(ImouTheme.c41TextSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(ImouTheme.c54Background)
            } else {
                List {
                    ForEach(filteredDevices) { dev in
                        let isSel = selectedIDs.contains(dev.id)
                        HStack(spacing: 10) {
                            Button {
                                if isSel { selectedIDs.remove(dev.id) } else { selectedIDs.insert(dev.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: isSel ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 20))
                                        .foregroundColor(isSel ? ImouTheme.imouOrange : ImouTheme.c41TextSecondary)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(dev.deviceName)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(ImouTheme.c40TextPrimary)
                                        Text("SN: \(dev.sn) • Port: \(dev.port)")
                                            .font(.system(size: 12.5, design: .monospaced))
                                            .foregroundColor(ImouTheme.primaryBlue)
                                        Text("User: \(dev.username) • Kênh: \(dev.channelCount) • \(dev.cloudStatus)")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(ImouTheme.c41TextSecondary)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                editingDevice = dev
                            } label: {
                                Image(systemName: "pencil.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundColor(ImouTheme.primaryBlue)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            let id = filteredDevices[idx].id
                            selectedIDs.remove(id)
                            store.delete(id: id)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }

            // Footer: Mật khẩu bảo vệ QR + Xuất QR Code
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    if showQRPassword {
                        TextField("Mật khẩu bảo vệ QR (tùy chọn)", text: $qrPassword)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("Mật khẩu bảo vệ QR (tùy chọn)", text: $qrPassword)
                    }
                    Button { showQRPassword.toggle() } label: {
                        Image(systemName: showQRPassword ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(ImouTheme.c54Background)
                .cornerRadius(10)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption.bold())
                        .foregroundColor(.red)
                }

                Button {
                    exportSelectedQR()
                } label: {
                    Label("Xuất QR Code (\(selectedIDs.count) thiết bị)", systemImage: "qrcode")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedIDs.isEmpty ? Color.gray.opacity(0.45) : ImouTheme.primaryBlue)
                        .cornerRadius(12)
                }
                .disabled(selectedIDs.isEmpty)
            }
            .padding(14)
            .background(Color.white)
        }
        .navigationTitle("Device Manager & QR Export DMSS-KBPlus")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAddSheet) {
            AddKBViewDeviceSheet(initialDevice: nil) { newDev in
                store.upsert(newDev)
                selectedIDs.insert(newDev.id)
            }
        }
        .sheet(item: $editingDevice) { dev in
            AddKBViewDeviceSheet(initialDevice: dev) { updated in
                store.upsert(updated)
            }
        }
        .sheet(item: $exportedQRItem) { item in
            ExportedQRPreviewSheet(
                image: item.image,
                payloadString: item.payloadString,
                deviceCount: item.deviceCount,
                hasPassword: item.hasPassword
            )
        }
    }

    private func exportSelectedQR() {
        errorMessage = nil
        let picked = store.devices.filter { selectedIDs.contains($0.id) }
        do {
            let text = try KBViewQRCodec.encodePayload(devices: picked, qrPassword: qrPassword)
            guard let img = KBViewQRCodec.generateQRImage(from: text) else {
                errorMessage = "Không tạo được hình ảnh QR."
                return
            }
            exportedQRItem = ExportedQRItem(
                image: img,
                payloadString: text,
                deviceCount: picked.count,
                hasPassword: !qrPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Add / Edit Device Sheet (Quét ảnh Camera + Lấy ảnh từ Bộ sưu tập + Xác thực Cloud)

private struct AddKBViewDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let initialDevice: KBViewSavedDevice?
    let onSave: (KBViewSavedDevice) -> Void

    @State private var deviceName: String = ""
    @State private var sn: String = ""
    @State private var username: String = "admin"
    @State private var password: String = ""
    @State private var showPass: Bool = false
    @State private var portText: String = "37777"
    @State private var channelText: String = "1"

    @State private var showCameraScanner: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isCheckingCloud: Bool = false
    @State private var statusBanner: String?
    @State private var errorMsg: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Quét / Đọc mã QR thiết bị") {
                    HStack(spacing: 10) {
                        Button {
                            showCameraScanner = true
                        } label: {
                            Label("Quét QR Camera", systemImage: "camera.viewfinder")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(ImouTheme.imouOrange)
                                .cornerRadius(10)
                        }
                        .buttonStyle(.plain)

                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("Chọn ảnh QR", systemImage: "photo.on.rectangle")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(ImouTheme.primaryBlue)
                                .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }

                Section("Thông tin thiết bị") {
                    TextField("Device Name (VD: Cam Cổng)", text: $deviceName)
                    TextField("Serial Number (SN)", text: $sn)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("Username (mặc định admin)", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack {
                        if showPass {
                            TextField("Device Password", text: $password)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            SecureField("Device Password", text: $password)
                        }
                        Button { showPass.toggle() } label: {
                            Image(systemName: showPass ? "eye.slash.fill" : "eye.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack {
                        Text("Port")
                        Spacer()
                        TextField("37777", text: $portText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    HStack {
                        Text("Số kênh")
                        Spacer()
                        TextField("1", text: $channelText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                }

                if let statusBanner {
                    Section {
                        Text(statusBanner).font(.caption.bold()).foregroundColor(.green)
                    }
                }
                if let errorMsg {
                    Section {
                        Text(errorMsg).font(.caption.bold()).foregroundColor(.red)
                    }
                }

                Section {
                    Button {
                        saveDevice()
                    } label: {
                        HStack {
                            Spacer()
                            if isCheckingCloud { ProgressView() }
                            Text(isCheckingCloud ? "Đang kiểm tra Cloud..." : "Lưu thiết bị")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(isCheckingCloud)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(initialDevice == nil ? "Thêm thiết bị" : "Sửa thiết bị")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .onAppear {
                if let dev = initialDevice {
                    deviceName = dev.deviceName
                    sn = dev.sn
                    username = dev.username
                    password = dev.password
                    portText = "\(dev.port)"
                    channelText = "\(dev.channelCount)"
                } else if password.isEmpty,
                          let saved = UserDefaults.standard.string(forKey: "ConfigScan.DefaultPassword") {
                    password = saved
                }
            }
            .sheet(isPresented: $showCameraScanner) {
                CameraQRScannerSheet { scannedText in
                    applyQRString(scannedText)
                }
            }
            .onChange(of: selectedPhotoItem) { newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let img = UIImage(data: data),
                       let qrStr = KBViewQRCodec.detectQRString(in: img) {
                        await MainActor.run {
                            applyQRString(qrStr)
                        }
                    } else {
                        await MainActor.run {
                            errorMsg = "Không nhận diện được mã QR trong ảnh đã chọn."
                        }
                    }
                }
            }
        }
    }

    private func applyQRString(_ text: String) {
        errorMsg = nil
        if let parsed = KBViewQRCodec.parseDeviceLabelQR(text) {
            sn = parsed.sn
            if !parsed.password.isEmpty { password = parsed.password }
            if !parsed.deviceName.isEmpty && deviceName.isEmpty { deviceName = parsed.deviceName }
            if deviceName.isEmpty { deviceName = "Camera \(parsed.sn.suffix(4))" }
            statusBanner = "Đã đọc QR thành công: SN \(parsed.sn)"
        } else {
            errorMsg = "Không tìm thấy mã SN hợp lệ trong mã QR."
        }
    }

    private func saveDevice() {
        errorMsg = nil
        let cleanName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSn = sn.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanName.isEmpty else { errorMsg = "Vui lòng nhập Device Name."; return }
        guard !cleanSn.isEmpty else { errorMsg = "Vui lòng nhập Serial Number (SN)."; return }

        isCheckingCloud = true
        Task {
            let cloud = await Easy4IPCloudVerifier.shared.verifyDevice(sn: cleanSn)
            await MainActor.run {
                let dev = KBViewSavedDevice(
                    id: initialDevice?.id ?? UUID(),
                    deviceName: cleanName,
                    sn: cleanSn,
                    username: username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "admin" : username,
                    password: password,
                    port: Int(portText) ?? 37777,
                    channelCount: max(1, Int(channelText) ?? cloud.channelCount),
                    cloudStatus: cloud.onlineStatus,
                    deviceModel: cloud.model,
                    createdAt: initialDevice?.createdAt ?? Date()
                )
                onSave(dev)
                isCheckingCloud = false
                dismiss()
            }
        }
    }
}

// MARK: - Preview & Share Exported QR

private struct ExportedQRPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let payloadString: String
    let deviceCount: Int
    let hasPassword: Bool

    @State private var savedBanner: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("QR Export tương thích KBView Plus")
                    .font(.headline)
                Text("\(deviceCount) thiết bị • \(hasPassword ? "Có mật khẩu (DMSS)" : "Không mật khẩu")")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 260, height: 260)
                    .padding(12)
                    .background(Color.white)
                    .cornerRadius(14)
                    .shadow(color: .black.opacity(0.1), radius: 8)

                if let savedBanner {
                    Text(savedBanner)
                        .font(.caption.bold())
                        .foregroundColor(.green)
                }

                HStack(spacing: 12) {
                    ShareLink(
                        item: Image(uiImage: image),
                        preview: SharePreview("KBView Plus QR Export", image: Image(uiImage: image))
                    ) {
                        Label("Chia sẻ QR", systemImage: "square.and.arrow.up")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(ImouTheme.primaryBlue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }

                    Button {
                        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                        savedBanner = "Đã lưu ảnh QR vào Thư viện Ảnh!"
                    } label: {
                        Label("Lưu Ảnh", systemImage: "arrow.down.to.line")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(ImouTheme.imouOrange)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 20)
            .navigationTitle("QR Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
