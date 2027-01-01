import CoreLocation
import SwiftUI
import UIKit

// MARK: - Models cho Lưu & Tìm kiếm Danh sách Quét IP

struct SavedIPScanDeviceItem: Codable, Identifiable, Hashable {
    var id: String { "\(ip)_\(serialNo)" }
    var ip: String
    var serialNo: String
    var mac: String
    var tcpPort: Int
    var httpPort: Int
    var brand: String
    var deviceName: String

    var portSummary: String {
        "TCP \(tcpPort) / HTTP \(httpPort)"
    }
}

struct SavedIPScanRecord: Codable, Identifiable, Hashable {
    var id: String
    var customerName: String
    var phone: String
    var address: String = ""
    var note: String
    var subnetPrefix: String
    var createdAt: TimeInterval
    var lat: Double?
    var lng: Double?
    var googleMapLink: String
    var devices: [SavedIPScanDeviceItem]
    var cloudSnKey: String?
    var cloudImageUrl: String?
    var isSyncedToGoogle: Bool

    var formattedDate: String {
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy HH:mm"
        return df.string(from: Date(timeIntervalSince1970: createdAt))
    }

    var hasCoordinates: Bool {
        lat != nil && lng != nil
    }
}

// MARK: - Haversine Distance Helper

enum IPScanGeoHelper {
    static func distanceMeters(lat1: Double, lng1: Double, lat2: Double, lng2: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLng = (lng2 - lng1) * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0)
            * sin(dLng / 2) * sin(dLng / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return r * c
    }

    static func formatDistance(_ meters: Double) -> String {
        if meters < 1000 {
            return String(format: "%.0f m", meters)
        }
        return String(format: "%.2f km", meters / 1000.0)
    }

    static func parseDouble(_ raw: String) -> Double? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }
}

// MARK: - CoreLocation Auto Check-in Helper

final class IPScanLocationHelper: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var latText: String = ""
    @Published var lngText: String = ""
    @Published var isLocating: Bool = false
    @Published var statusMessage: String = "Chưa lấy vị trí"

    var coordinates: (lat: Double, lng: Double)? {
        guard let la = IPScanGeoHelper.parseDouble(latText),
              let ln = IPScanGeoHelper.parseDouble(lngText) else {
            return nil
        }
        return (la, ln)
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestLocation() {
        isLocating = true
        statusMessage = "Đang tự động định vị GPS..."
        let status = manager.authorizationStatus
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            manager.requestLocation()
        } else {
            isLocating = false
            statusMessage = "Chưa cấp quyền Vị trí trong Cài đặt iPhone."
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if isLocating && (status == .authorizedWhenInUse || status == .authorizedAlways) {
            manager.requestLocation()
        } else if status == .denied || status == .restricted {
            DispatchQueue.main.async {
                self.isLocating = false
                self.statusMessage = "Quyền Vị trí bị từ chối."
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        DispatchQueue.main.async {
            self.latText = String(format: "%.6f", loc.coordinate.latitude)
            self.lngText = String(format: "%.6f", loc.coordinate.longitude)
            self.isLocating = false
            self.statusMessage = "Đã định vị thành công (±\(Int(max(1, loc.horizontalAccuracy)))m)"
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.isLocating = false
            self.statusMessage = "Không lấy được GPS: \(error.localizedDescription)"
        }
    }
}

// MARK: - Local Store & Google Apps Script Sync

@MainActor
final class IPScanArchiveStore: ObservableObject {
    static let shared = IPScanArchiveStore()

    private let storageKey = "ImouScan.SavedIPScanList.v1"
    private let gasUrl = "https://script.google.com/macros/s/AKfycby5NW2LmAup0J0aP8-_wRiwxuaYuirhrXS2LkR9maiJM7TObvTH_-Xot-QOBsmgwO4l/exec"

    @Published var localRecords: [SavedIPScanRecord] = []
    @Published var cloudRecords: [SavedIPScanRecord] = []
    @Published var isSyncing: Bool = false

    private init() {
        loadLocal()
    }

    func loadLocal() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SavedIPScanRecord].self, from: data) else {
            localRecords = []
            return
        }
        localRecords = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func persistLocal() {
        localRecords.sort { $0.createdAt > $1.createdAt }
        if let data = try? JSONEncoder().encode(localRecords) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func saveLocal(_ record: SavedIPScanRecord) {
        if let idx = localRecords.firstIndex(where: { $0.id == record.id }) {
            localRecords[idx] = record
        } else {
            localRecords.insert(record, at: 0)
        }
        persistLocal()
    }

    func deleteLocal(id: String) {
        localRecords.removeAll { $0.id == id }
        persistLocal()
    }

    private func currentUserName() -> String {
        struct SessionUser: Decodable {
            var username: String?
            var tenNhanVien: String?
        }
        if let data = UserDefaults.standard.data(forKey: "ConfigScan.BaoHanhUserSession.v1"),
           let u = try? JSONDecoder().decode(SessionUser.self, from: data) {
            return u.tenNhanVien ?? u.username ?? "App iOS"
        }
        return "App iOS"
    }

    func saveRecordToGoogle(_ record: SavedIPScanRecord) async throws -> SavedIPScanRecord {
        guard let url = URL(string: gasUrl) else {
            throw NSError(domain: "IPScanArchive", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL Google Script không hợp lệ."])
        }

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let installDate = df.string(from: Date(timeIntervalSince1970: record.createdAt))

        let snDf = DateFormatter()
        snDf.dateFormat = "yyyyMMddHHmmss"
        let snKey = record.cloudSnKey ?? "IPSCAN-\(snDf.string(from: Date(timeIntervalSince1970: record.createdAt)))"

        let summaryLines = record.devices.enumerated().map { idx, d in
            "\(idx + 1). IP: \(d.ip) | SN: \(d.serialNo.isEmpty ? "-" : d.serialNo) | MAC: \(d.mac.isEmpty ? "-" : d.mac) | Port: TCP \(d.tcpPort) / HTTP \(d.httpPort) | \(d.brand) \(d.deviceName)"
        }.joined(separator: "\n")

        let notePrefix = record.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let workText = "[IPSCAN_V1]\n"
            + (notePrefix.isEmpty ? "" : "Ghi chú: \(notePrefix)\n")
            + "Dải mạng: \(record.subnetPrefix).X • Số thiết bị: \(record.devices.count)\n"
            + summaryLines

        // Không lưu hình ảnh lên Google Drive để tiết kiệm dung lượng Google
        let imagesPayload: [[String: String]] = []

        let latStr = record.lat.map { String(format: "%.6f", $0) } ?? ""
        let lngStr = record.lng.map { String(format: "%.6f", $0) } ?? ""
        let mapLink = (!latStr.isEmpty && !lngStr.isEmpty)
            ? "https://www.google.com/maps?q=\(latStr),\(lngStr)"
            : record.googleMapLink
        let trimmedAddr = record.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let addrValue = trimmedAddr.isEmpty
            ? "Quét IP LAN (\(record.devices.count) cam) - \(record.subnetPrefix).X"
            : trimmedAddr

        let payload: [String: Any] = [
            "so_sn": snKey,
            "ten_khach_hang": record.customerName,
            "dia_chi": addrValue,
            "so_dien_thoai": record.phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "IPSCAN" : record.phone.trimmingCharacters(in: .whitespacesAndNewlines),
            "cong_viec": workText,
            "ngay_lap_dat": installDate,
            "password_cam": "",
            "thoi_han_bao_hanh": 24,
            "lat": latStr,
            "lng": lngStr,
            "google_map_link": mapLink,
            "nguoi_nhap": currentUserName(),
            "images": imagesPayload
        ]

        let body: [String: Any] = [
            "action": "saveInstallation",
            "payload": payload
        ]

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: request)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "IPScanArchive", code: -2, userInfo: [NSLocalizedDescriptionKey: "Phản hồi Google Script không hợp lệ."])
        }
        let ok = (json["ok"] as? Bool) ?? false
        if !ok {
            let msg = (json["message"] as? String) ?? "Không thể lưu lên Google."
            throw NSError(domain: "IPScanArchive", code: -3, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let links = (json["imageLinks"] as? [String]) ?? []
        var updated = record
        updated.cloudSnKey = snKey
        updated.cloudImageUrl = links.first
        updated.googleMapLink = mapLink
        updated.isSyncedToGoogle = true
        saveLocal(updated)
        return updated
    }

    func fetchFromGoogle(query: String) async throws -> [SavedIPScanRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlString: String
        if trimmed.isEmpty {
            urlString = "\(gasUrl)?action=getLatestInstallations&limit=100"
        } else {
            let q = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            urlString = "\(gasUrl)?action=searchInstallations&query=\(q)"
        }
        guard let url = URL(string: urlString) else { return [] }
        let (data, _) = try await URLSession.shared.data(from: url)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["rows"] as? [[String: Any]] else {
            return []
        }

        var parsed: [SavedIPScanRecord] = []
        for row in rows {
            let sn = (row["so_sn"] as? String) ?? ""
            let work = (row["cong_viec"] as? String) ?? ""
            guard sn.uppercased().hasPrefix("IPSCAN") || work.contains("[IPSCAN_V1]") else {
                continue
            }
            let recordId = (row["id"] as? String) ?? UUID().uuidString
            let customer = (row["ten_khach_hang"] as? String) ?? "Không tên"
            let phone = (row["so_dien_thoai"] as? String) ?? ""
            let lat = IPScanGeoHelper.parseDouble((row["lat"] as? String) ?? "")
            let lng = IPScanGeoHelper.parseDouble((row["lng"] as? String) ?? "")
            let mapLink = (row["google_map_link"] as? String) ?? ""
            let anh1 = (row["anh_1"] as? String) ?? ""
            let dateStr = (row["ngay_lap_dat"] as? String) ?? ""

            let parsedDevices = parseDevicesFromWorkText(work)
            let createdTs = parseDateTimestamp(dateStr)

            parsed.append(
                SavedIPScanRecord(
                    id: recordId,
                    customerName: customer,
                    phone: phone == "IPSCAN" ? "" : phone,
                    note: extractNoteFromWorkText(work),
                    subnetPrefix: extractSubnetFromWorkText(work),
                    createdAt: createdTs,
                    lat: lat,
                    lng: lng,
                    googleMapLink: mapLink,
                    devices: parsedDevices,
                    cloudSnKey: sn,
                    cloudImageUrl: anh1.isEmpty ? nil : anh1,
                    isSyncedToGoogle: true
                )
            )
        }
        cloudRecords = parsed.sorted { $0.createdAt > $1.createdAt }
        return cloudRecords
    }

    private func parseDateTimestamp(_ raw: String) -> TimeInterval {
        let f1 = DateFormatter()
        f1.dateFormat = "yyyy-MM-dd"
        if let d = f1.date(from: raw.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return d.timeIntervalSince1970
        }
        return Date().timeIntervalSince1970
    }

    private func extractNoteFromWorkText(_ text: String) -> String {
        for line in text.components(separatedBy: .newlines) {
            if line.hasPrefix("Ghi chú:") {
                return line.replacingOccurrences(of: "Ghi chú:", with: "").trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    private func extractSubnetFromWorkText(_ text: String) -> String {
        for line in text.components(separatedBy: .newlines) {
            if let range = line.range(of: "Dải mạng: ") {
                let after = String(line[range.upperBound...])
                if let dotX = after.range(of: ".X") {
                    return String(after[..<dotX.lowerBound]).trimmingCharacters(in: .whitespaces)
                }
            }
        }
        return ""
    }

    private func parseDevicesFromWorkText(_ text: String) -> [SavedIPScanDeviceItem] {
        var result: [SavedIPScanDeviceItem] = []
        for line in text.components(separatedBy: .newlines) {
            guard line.contains("IP:") && line.contains("|") else { continue }
            let parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            var ip = ""
            var sn = ""
            var mac = ""
            var tcp = 37777
            var http = 80
            var brandAndName = ""

            for p in parts {
                if let r = p.range(of: "IP:") {
                    ip = String(p[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                } else if p.hasPrefix("SN:") {
                    let val = p.replacingOccurrences(of: "SN:", with: "").trimmingCharacters(in: .whitespaces)
                    sn = val == "-" ? "" : val
                } else if p.hasPrefix("MAC:") {
                    let val = p.replacingOccurrences(of: "MAC:", with: "").trimmingCharacters(in: .whitespaces)
                    mac = val == "-" ? "" : val
                } else if p.hasPrefix("Port:") {
                    let nums = p.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
                    if nums.count >= 1 { tcp = nums[0] }
                    if nums.count >= 2 { http = nums[1] }
                } else {
                    brandAndName = p
                }
            }

            if !ip.isEmpty {
                let brand = brandAndName.lowercased().contains("imou") ? "Imou" : (brandAndName.lowercased().contains("dahua") ? "Dahua" : "Thiết bị")
                result.append(
                    SavedIPScanDeviceItem(
                        ip: ip,
                        serialNo: sn,
                        mac: mac,
                        tcpPort: tcp,
                        httpPort: http,
                        brand: brand,
                        deviceName: brandAndName
                    )
                )
            }
        }
        return result
    }

    private func renderIPListSnapshotBase64(record: SavedIPScanRecord) -> String? {
        let width: CGFloat = 1000
        let headerHeight: CGFloat = 175
        let rowHeight: CGFloat = 46
        let rowsCount = max(1, record.devices.count)
        let height = headerHeight + CGFloat(rowsCount) * rowHeight + 60

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        let image = renderer.image { ctx in
            let bgRect = CGRect(x: 0, y: 0, width: width, height: height)
            UIColor.white.setFill()
            ctx.fill(bgRect)

            // Header bar
            UIColor(red: 0.96, green: 0.49, blue: 0.12, alpha: 1.0).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: 64))

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 24),
                .foregroundColor: UIColor.white
            ]
            NSString(string: "DANH SÁCH QUÉT IP - \(record.customerName.uppercased())")
                .draw(at: CGPoint(x: 24, y: 18), withAttributes: titleAttrs)

            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16),
                .foregroundColor: UIColor.darkGray
            ]
            let coordText = (record.lat != nil && record.lng != nil)
                ? String(format: "%.6f, %.6f", record.lat!, record.lng!)
                : "Chưa định vị"
            NSString(string: "Ngày lưu: \(record.formattedDate)   |   Dải mạng: \(record.subnetPrefix).X   |   GPS: \(coordText)")
                .draw(at: CGPoint(x: 24, y: 78), withAttributes: subAttrs)

            if !record.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                NSString(string: "Ghi chú: \(record.note)")
                    .draw(at: CGPoint(x: 24, y: 104), withAttributes: subAttrs)
            }

            // Table header
            let tableTop: CGFloat = 136
            UIColor(red: 0.93, green: 0.95, blue: 0.97, alpha: 1.0).setFill()
            ctx.fill(CGRect(x: 20, y: tableTop, width: width - 40, height: 34))

            let colAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 15),
                .foregroundColor: UIColor.black
            ]
            NSString(string: "STT").draw(at: CGPoint(x: 28, y: tableTop + 8), withAttributes: colAttrs)
            NSString(string: "IP").draw(at: CGPoint(x: 80, y: tableTop + 8), withAttributes: colAttrs)
            NSString(string: "Mã SN").draw(at: CGPoint(x: 255, y: tableTop + 8), withAttributes: colAttrs)
            NSString(string: "MAC").draw(at: CGPoint(x: 500, y: tableTop + 8), withAttributes: colAttrs)
            NSString(string: "Port (TCP/HTTP)").draw(at: CGPoint(x: 720, y: tableTop + 8), withAttributes: colAttrs)

            let cellAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14),
                .foregroundColor: UIColor.black
            ]
            for (idx, item) in record.devices.enumerated() {
                let y = headerHeight + CGFloat(idx) * rowHeight
                if idx % 2 == 1 {
                    UIColor(white: 0.98, alpha: 1).setFill()
                    ctx.fill(CGRect(x: 20, y: y, width: width - 40, height: rowHeight))
                }
                NSString(string: "\(idx + 1)").draw(at: CGPoint(x: 28, y: y + 12), withAttributes: cellAttrs)
                NSString(string: item.ip).draw(at: CGPoint(x: 80, y: y + 12), withAttributes: cellAttrs)
                NSString(string: item.serialNo.isEmpty ? "-" : item.serialNo).draw(at: CGPoint(x: 255, y: y + 12), withAttributes: cellAttrs)
                NSString(string: item.mac.isEmpty ? "-" : item.mac).draw(at: CGPoint(x: 500, y: y + 12), withAttributes: cellAttrs)
                NSString(string: "\(item.tcpPort) / \(item.httpPort)").draw(at: CGPoint(x: 720, y: y + 12), withAttributes: cellAttrs)
            }
        }
        return image.jpegData(compressionQuality: 0.85)?.base64EncodedString()
    }
}

// MARK: - Sheet Lưu Danh Sách Quét IP

struct SaveIPScanSheet: View {
    let prefix: String
    let items: [SavedIPScanDeviceItem]
    var onSaved: ((SavedIPScanRecord) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @StateObject private var locationHelper = IPScanLocationHelper()
    @ObservedObject private var archiveStore = IPScanArchiveStore.shared

    @State private var customerName: String = ""
    @State private var phone: String = ""
    @State private var address: String = ""
    @State private var note: String = ""
    @State private var selectedIds: Set<String> = []
    @State private var syncToGoogle: Bool = true
    @State private var isSaving: Bool = false
    @State private var errorMessage: String?
    @State private var successMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin khách hàng") {
                    TextField("Tên khách hàng (bắt buộc)", text: $customerName)
                    TextField("Số điện thoại (tuỳ chọn)", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("Địa chỉ (tuỳ chọn)", text: $address)
                    TextField("Ghi chú (tuỳ chọn)", text: $note)
                }

                Section("Tự động định vị vị trí (GPS)") {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            if let coords = locationHelper.coordinates {
                                Text(String(format: "%.6f, %.6f", coords.lat, coords.lng))
                                    .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                            } else {
                                Text("Đang chờ tọa độ...")
                                    .font(.system(size: 13))
                                    .foregroundColor(ImouTheme.c41TextSecondary)
                            }
                            Text(locationHelper.statusMessage)
                                .font(.system(size: 11.5))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                        Spacer()
                        Button {
                            locationHelper.requestLocation()
                        } label: {
                            if locationHelper.isLocating {
                                ProgressView()
                            } else {
                                Label("Lấy lại", systemImage: "location.fill")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Section("Lưu trữ đám mây") {
                    Toggle(isOn: $syncToGoogle) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lưu lên Google Sheet")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Lưu danh sách camera có SN (Imou/Dahua) & tọa độ GPS (không lưu ảnh để tiết kiệm Google)")
                                .font(.system(size: 11.5))
                                .foregroundColor(ImouTheme.c41TextSecondary)
                        }
                    }
                    .tint(ImouTheme.imouOrange)
                }

                Section("Camera có số SN (\(selectedIds.count)/\(items.count))") {
                    if items.isEmpty {
                        Text("Không có IP nào có số SN (Imou / Dahua) trong lần quét này.")
                            .foregroundColor(ImouTheme.c41TextSecondary)
                    } else {
                        ForEach(items) { item in
                            let isSelected = selectedIds.contains(item.id)
                            Button {
                                if isSelected {
                                    selectedIds.remove(item.id)
                                } else {
                                    selectedIds.insert(item.id)
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(isSelected ? ImouTheme.imouOrange : .gray)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(item.ip)
                                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                                .foregroundColor(ImouTheme.c40TextPrimary)
                                            Spacer()
                                            Text(item.brand)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(ImouTheme.imouOrange)
                                        }
                                        Text("SN: \(item.serialNo.isEmpty ? "Chưa có" : item.serialNo) • MAC: \(item.mac.isEmpty ? "Chưa có" : item.mac)")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(ImouTheme.c41TextSecondary)
                                        Text("Port: \(item.portSummary)")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(ImouTheme.primaryBlue)
                                    }
                                }
                            }
                        }
                    }
                }

                if let err = errorMessage {
                    Section {
                        Text(err)
                            .font(.system(size: 13))
                            .foregroundColor(.red)
                    }
                }
                if let ok = successMessage {
                    Section {
                        Text(ok)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.green)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Lưu danh sách IP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        saveNow()
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Lưu")
                                .fontWeight(.bold)
                        }
                    }
                    .disabled(isSaving || customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedIds.isEmpty)
                }
            }
            .onAppear {
                selectedIds = Set(items.map(\.id))
                locationHelper.requestLocation()
            }
        }
    }

    private func saveNow() {
        let trimmedName = customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            errorMessage = "Vui lòng nhập tên khách hàng."
            return
        }
        let chosen = items.filter { selectedIds.contains($0.id) }
        guard !chosen.isEmpty else {
            errorMessage = "Vui lòng chọn ít nhất 1 thiết bị."
            return
        }

        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        errorMessage = nil
        successMessage = nil
        isSaving = true

        let coords = locationHelper.coordinates
        let mapLink = coords.map { String(format: "https://www.google.com/maps?q=%.6f,%.6f", $0.lat, $0.lng) } ?? ""
        var record = SavedIPScanRecord(
            id: UUID().uuidString,
            customerName: trimmedName,
            phone: phone.trimmingCharacters(in: .whitespacesAndNewlines),
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            subnetPrefix: prefix,
            createdAt: Date().timeIntervalSince1970,
            lat: coords?.lat,
            lng: coords?.lng,
            googleMapLink: mapLink,
            devices: chosen,
            cloudSnKey: nil,
            cloudImageUrl: nil,
            isSyncedToGoogle: false
        )

        archiveStore.saveLocal(record)

        if syncToGoogle {
            Task {
                do {
                    record = try await archiveStore.saveRecordToGoogle(record)
                    isSaving = false
                    successMessage = "Đã lưu Local và đồng bộ lên Google thành công!"
                    onSaved?(record)
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    dismiss()
                } catch {
                    isSaving = false
                    errorMessage = "Đã lưu ở máy nhưng lỗi đồng bộ Google: \(error.localizedDescription)"
                }
            }
        } else {
            isSaving = false
            successMessage = "Đã lưu vào danh sách trên máy!"
            onSaved?(record)
            dismiss()
        }
    }
}

// MARK: - Sheet Tìm Kiếm Danh Sách Đã Lưu (Theo Tên & Vị Trí GPS)

enum IPScanGeoFilterMode: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case nearest = "Gần nhất"
    case within200m = "< 200m"
    case within1km = "< 1km"
    case within5km = "< 5km"

    var id: String { rawValue }
}

struct SearchIPScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var archiveStore = IPScanArchiveStore.shared
    @StateObject private var locationHelper = IPScanLocationHelper()

    @State private var searchText: String = ""
    @State private var geoFilter: IPScanGeoFilterMode = .all
    @State private var isLoadingCloud: Bool = false
    @State private var cloudError: String?
    @State private var selectedRecord: SavedIPScanRecord?

    private var combinedRecords: [SavedIPScanRecord] {
        var map: [String: SavedIPScanRecord] = [:]
        for item in archiveStore.cloudRecords {
            let key = item.cloudSnKey ?? item.id
            map[key] = item
        }
        for item in archiveStore.localRecords {
            let key = item.cloudSnKey ?? item.id
            if let existing = map[key] {
                var merged = item
                if merged.cloudImageUrl == nil { merged.cloudImageUrl = existing.cloudImageUrl }
                if merged.devices.isEmpty { merged.devices = existing.devices }
                map[key] = merged
            } else {
                map[key] = item
            }
        }
        return Array(map.values)
    }

    private func distanceTo(_ record: SavedIPScanRecord) -> Double? {
        guard let my = locationHelper.coordinates,
              let rLat = record.lat,
              let rLng = record.lng else {
            return nil
        }
        return IPScanGeoHelper.distanceMeters(lat1: my.lat, lng1: my.lng, lat2: rLat, lng2: rLng)
    }

    private var filteredRecords: [SavedIPScanRecord] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var list = combinedRecords.filter { rec in
            if !q.isEmpty {
                let matchName = rec.customerName.lowercased().contains(q)
                let matchPhone = rec.phone.lowercased().contains(q)
                let matchNote = rec.note.lowercased().contains(q)
                let matchDev = rec.devices.contains {
                    $0.ip.lowercased().contains(q)
                    || $0.serialNo.lowercased().contains(q)
                    || $0.mac.lowercased().contains(q)
                }
                if !(matchName || matchPhone || matchNote || matchDev) {
                    return false
                }
            }

            switch geoFilter {
            case .all, .nearest:
                return true
            case .within200m:
                guard let d = distanceTo(rec) else { return false }
                return d <= 200
            case .within1km:
                guard let d = distanceTo(rec) else { return false }
                return d <= 1000
            case .within5km:
                guard let d = distanceTo(rec) else { return false }
                return d <= 5000
            }
        }

        if geoFilter != .all && locationHelper.coordinates != nil {
            list.sort {
                let d1 = distanceTo($0) ?? Double.greatestFiniteMagnitude
                let d2 = distanceTo($1) ?? Double.greatestFiniteMagnitude
                return d1 < d2
            }
        } else {
            list.sort { $0.createdAt > $1.createdAt }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                // Thanh tìm kiếm + nút tải Google
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(ImouTheme.c41TextSecondary)
                        TextField("Tìm tên khách, SN, IP, MAC...", text: $searchText)
                            .textInputAutocapitalization(.never)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))

                    Button {
                        loadFromGoogle()
                    } label: {
                        if isLoadingCloud {
                            ProgressView()
                                .frame(width: 36, height: 36)
                        } else {
                            Image(systemName: "icloud.and.arrow.down.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.white)
                                .frame(width: 38, height: 38)
                                .background(RoundedRectangle(cornerRadius: 10).fill(ImouTheme.primaryBlue))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)

                // Thanh trạng thái GPS + Bộ lọc vị trí gần đúng
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "location.circle.fill")
                            .foregroundColor(locationHelper.coordinates != nil ? .green : ImouTheme.imouOrange)
                        Text(locationHelper.coordinates != nil
                             ? "Vị trí của bạn: \(locationHelper.latText), \(locationHelper.lngText)"
                             : locationHelper.statusMessage)
                            .font(.system(size: 11.5))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                        Spacer()
                        Button("Cập nhật GPS") {
                            locationHelper.requestLocation()
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(IPScanGeoFilterMode.allCases) { mode in
                                Button {
                                    geoFilter = mode
                                    if mode != .all && locationHelper.coordinates == nil {
                                        locationHelper.requestLocation()
                                    }
                                } label: {
                                    Text(mode.rawValue)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(geoFilter == mode ? .white : ImouTheme.c40TextPrimary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(geoFilter == mode ? ImouTheme.imouOrange : Color.white))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)

                if let err = cloudError {
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                        .padding(.horizontal, 14)
                }

                List {
                    if filteredRecords.isEmpty {
                        Text("Không tìm thấy danh sách nào phù hợp.")
                            .font(.system(size: 13.5))
                            .foregroundColor(ImouTheme.c41TextSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 24)
                    } else {
                        ForEach(filteredRecords) { record in
                            Button {
                                selectedRecord = record
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(record.customerName)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(ImouTheme.c40TextPrimary)
                                        Spacer()
                                        if let dist = distanceTo(record) {
                                            Text("~\(IPScanGeoHelper.formatDistance(dist))")
                                                .font(.system(size: 11.5, weight: .bold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(dist <= 300 ? Color.green : ImouTheme.primaryBlue))
                                        }
                                    }

                                    HStack(spacing: 8) {
                                        Text("\(record.devices.count) thiết bị")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(ImouTheme.imouOrange)
                                        Text("•")
                                        Text(record.formattedDate)
                                            .font(.system(size: 12))
                                            .foregroundColor(ImouTheme.c41TextSecondary)
                                        Spacer()
                                        Text(record.isSyncedToGoogle ? "Google" : "Local")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundColor(record.isSyncedToGoogle ? ImouTheme.primaryBlue : .gray)
                                    }

                                    if let first = record.devices.first {
                                        Text("IP: \(first.ip) • SN: \(first.serialNo.isEmpty ? "-" : first.serialNo)")
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundColor(ImouTheme.c41TextSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .background(ImouTheme.c54Background.ignoresSafeArea())
            .navigationTitle("Tìm kiếm danh sách IP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                locationHelper.requestLocation()
                loadFromGoogle()
            }
            .sheet(item: $selectedRecord) { record in
                SavedIPScanDetailSheet(record: record, currentDistance: distanceTo(record))
            }
        }
    }

    private func loadFromGoogle() {
        isLoadingCloud = true
        cloudError = nil
        Task {
            do {
                _ = try await archiveStore.fetchFromGoogle(query: searchText)
                isLoadingCloud = false
            } catch {
                isLoadingCloud = false
                cloudError = "Không tải được từ Google: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Chi tiết 1 danh sách IP đã lưu

struct SavedIPScanDetailSheet: View {
    let record: SavedIPScanRecord
    let currentDistance: Double?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject private var archiveStore = IPScanArchiveStore.shared
    @State private var toastMsg: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Khách hàng & Vị trí") {
                    LabeledContent("Khách hàng", value: record.customerName)
                    if !record.phone.isEmpty {
                        LabeledContent("Số điện thoại", value: record.phone)
                    }
                    if !record.note.isEmpty {
                        LabeledContent("Ghi chú", value: record.note)
                    }
                    LabeledContent("Thời gian lưu", value: record.formattedDate)
                    if let lat = record.lat, let lng = record.lng {
                        LabeledContent("Tọa độ GPS", value: String(format: "%.6f, %.6f", lat, lng))
                    }
                    if let dist = currentDistance {
                        LabeledContent("Khoảng cách hiện tại", value: "~\(IPScanGeoHelper.formatDistance(dist))")
                    }
                    if !record.googleMapLink.isEmpty, let mapUrl = URL(string: record.googleMapLink) {
                        Button {
                            openURL(mapUrl)
                        } label: {
                            Label("Mở vị trí trên Google Maps", systemImage: "map.fill")
                                .foregroundColor(ImouTheme.primaryBlue)
                        }
                    }
                    if let imgUrl = record.cloudImageUrl, let url = URL(string: imgUrl) {
                        Button {
                            openURL(url)
                        } label: {
                            Label("Xem ảnh bảng IP trên Google Drive", systemImage: "photo.fill")
                                .foregroundColor(ImouTheme.imouOrange)
                        }
                    }
                }

                Section("Danh sách IP (\(record.devices.count) thiết bị)") {
                    ForEach(record.devices) { dev in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(dev.ip)
                                    .font(.system(size: 14.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(ImouTheme.c40TextPrimary)
                                Spacer()
                                Text(dev.brand)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(ImouTheme.imouOrange)
                            }
                            Text("SN: \(dev.serialNo.isEmpty ? "Chưa có" : dev.serialNo)")
                                .font(.system(size: 12.5))
                                .textSelection(.enabled)
                            Text("MAC: \(dev.mac.isEmpty ? "Chưa có" : dev.mac)")
                                .font(.system(size: 12.5))
                                .textSelection(.enabled)
                            Text("Port: TCP \(dev.tcpPort) • HTTP \(dev.httpPort)")
                                .font(.system(size: 12))
                                .foregroundColor(ImouTheme.primaryBlue)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    Button {
                        let text = record.devices.map {
                            "\($0.ip) | SN: \($0.serialNo) | MAC: \($0.mac) | TCP:\($0.tcpPort)/HTTP:\($0.httpPort)"
                        }.joined(separator: "\n")
                        UIPasteboard.general.string = "\(record.customerName)\n\(text)"
                        toastMsg = "Đã copy toàn bộ danh sách IP!"
                    } label: {
                        Label("Copy toàn bộ danh sách", systemImage: "doc.on.doc")
                    }

                    if !record.isSyncedToGoogle {
                        Button {
                            Task {
                                if let updated = try? await archiveStore.saveRecordToGoogle(record) {
                                    toastMsg = updated.isSyncedToGoogle ? "Đã đồng bộ lên Google!" : nil
                                }
                            }
                        } label: {
                            Label("Đồng bộ lên Google ngay", systemImage: "icloud.and.arrow.up.fill")
                                .foregroundColor(ImouTheme.primaryBlue)
                        }
                    }
                }

                if let msg = toastMsg {
                    Section {
                        Text(msg)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.green)
                    }
                }
            }
            .navigationTitle("Chi tiết danh sách IP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
