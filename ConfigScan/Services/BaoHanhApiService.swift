import Foundation
import SwiftUI

struct BaoHanhUser: Codable, Equatable {
    var username: String
    var tenNhanVien: String
    var role: String
    var loginTimestamp: TimeInterval

    var isAdmin: Bool {
        role.lowercased() == "admin" || username.lowercased() == "admin"
    }

    var expiresAt: Date {
        Date(timeIntervalSince1970: loginTimestamp + 30.0 * 86400.0)
    }

    var isExpired: Bool {
        Date().timeIntervalSince1970 >= loginTimestamp + 30.0 * 86400.0
    }
}

struct InstallationRecord: Identifiable, Equatable {
    var id: String
    var soSN: String
    var tenKhachHang: String
    var diaChi: String
    var soDienThoai: String
    var congViec: String
    var passwordCam: String
    var ngayLapDat: String
    var lat: String
    var lng: String
    var googleMapLink: String
    var anh1: String
    var anh2: String
    var anh3: String
    var anh4: String
    var thoiHanBaoHanh: Int
    var nguoiNhap: String
    var thoiGianTao: String

    var imageLinks: [String] {
        [anh1, anh2, anh3, anh4].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var warrantyExpiryInfo: (isValid: Bool, label: String) {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let f2 = DateFormatter()
        f2.dateFormat = "dd/MM/yyyy"
        let parsed = f.date(from: ngayLapDat) ?? f2.date(from: ngayLapDat)
        guard let start = parsed else {
            return (true, "BH \(thoiHanBaoHanh) tháng")
        }
        guard let exp = Calendar.current.date(byAdding: .month, value: thoiHanBaoHanh, to: start) else {
            return (true, "BH \(thoiHanBaoHanh) tháng")
        }
        let expStr = f2.string(from: exp)
        if Date() <= exp {
            return (true, "Còn BH đến \(expStr) (\(thoiHanBaoHanh)T)")
        } else {
            return (false, "Hết BH từ \(expStr) (\(thoiHanBaoHanh)T)")
        }
    }
}

final class BaoHanhAuthStore: ObservableObject {
    static let shared = BaoHanhAuthStore()
    private let storageKey = "ConfigScan.BaoHanhUserSession.v1"

    @Published var currentUser: BaoHanhUser?

    private init() {
        loadSession()
    }

    var isAuthenticatedValid: Bool {
        guard let user = currentUser else { return false }
        if user.isExpired {
            DispatchQueue.main.async {
                self.logout()
            }
            return false
        }
        return true
    }

    func loadSession() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(BaoHanhUser.self, from: data) else {
            currentUser = nil
            return
        }
        if decoded.isExpired {
            UserDefaults.standard.removeObject(forKey: storageKey)
            currentUser = nil
        } else {
            currentUser = decoded
        }
    }

    func saveLogin(username: String, tenNhanVien: String, role: String) {
        let user = BaoHanhUser(
            username: username,
            tenNhanVien: tenNhanVien,
            role: role,
            loginTimestamp: Date().timeIntervalSince1970
        )
        currentUser = user
        if let data = try? JSONEncoder().encode(user) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    func logout() {
        currentUser = nil
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}

final class BaoHanhApiService {
    static let shared = BaoHanhApiService()
    static let defaultApiUrl = "https://script.google.com/macros/s/AKfycby5NW2LmAup0J0aP8-_wRiwxuaYuirhrXS2LkR9maiJM7TObvTH_-Xot-QOBsmgwO4l/exec"
    private let apiUrlKey = "ConfigScan.BaoHanhApiUrl.v1"

    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: cfg)
    }

    var apiUrl: String {
        get {
            let saved = UserDefaults.standard.string(forKey: apiUrlKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (saved?.isEmpty == false) ? saved! : Self.defaultApiUrl
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty {
                UserDefaults.standard.removeObject(forKey: apiUrlKey)
            } else {
                UserDefaults.standard.set(clean, forKey: apiUrlKey)
            }
        }
    }

    func login(username: String, password: String) async throws -> BaoHanhUser {
        guard var comps = URLComponents(string: apiUrl) else {
            throw NSError(domain: "BaoHanh", code: -1, userInfo: [NSLocalizedDescriptionKey: "Link Google Script không hợp lệ."])
        }
        comps.queryItems = [
            URLQueryItem(name: "action", value: "login"),
            URLQueryItem(name: "username", value: username.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "password", value: password.trimmingCharacters(in: .whitespacesAndNewlines))
        ]
        guard let url = comps.url else {
            throw NSError(domain: "BaoHanh", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL đăng nhập không hợp lệ."])
        }
        let (data, resp) = try await session.data(from: url)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw NSError(domain: "BaoHanh", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Lỗi máy chủ HTTP \(http.statusCode)"])
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "BaoHanh", code: -2, userInfo: [NSLocalizedDescriptionKey: "Phản hồi từ Google Script không hợp lệ."])
        }
        let ok = (json["ok"] as? Bool) ?? false
        if !ok {
            let msg = (json["message"] as? String) ?? "Sai tài khoản hoặc mật khẩu."
            throw NSError(domain: "BaoHanh", code: -3, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        let userObj = json["user"] as? [String: Any]
        let uName = (userObj?["username"] as? String) ?? username
        let fullName = (userObj?["ten_nhan_vien"] as? String) ?? uName
        let role = (userObj?["role"] as? String) ?? "user"
        return BaoHanhUser(
            username: uName,
            tenNhanVien: fullName,
            role: role,
            loginTimestamp: Date().timeIntervalSince1970
        )
    }

    func getLatestInstallations(limit: Int = 20) async throws -> [InstallationRecord] {
        guard var comps = URLComponents(string: apiUrl) else { return [] }
        comps.queryItems = [
            URLQueryItem(name: "action", value: "getLatestInstallations"),
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        guard let url = comps.url else { return [] }
        let (data, _) = try await session.data(from: url)
        return parseInstallations(data: data)
    }

    func searchInstallations(query: String) async throws -> [InstallationRecord] {
        guard var comps = URLComponents(string: apiUrl) else { return [] }
        comps.queryItems = [
            URLQueryItem(name: "action", value: "searchInstallations"),
            URLQueryItem(name: "query", value: query.trimmingCharacters(in: .whitespacesAndNewlines))
        ]
        guard let url = comps.url else { return [] }
        let (data, _) = try await session.data(from: url)
        return parseInstallations(data: data)
    }

    func saveOrUpdateInstallation(
        isUpdate: Bool,
        id: String = "",
        userRole: String,
        soSN: String,
        tenKhachHang: String,
        diaChi: String,
        soDienThoai: String,
        congViec: String,
        ngayLapDat: String,
        passwordCam: String,
        thoiHanBaoHanh: Int,
        lat: String,
        lng: String,
        googleMapLink: String,
        nguoiNhap: String,
        imagesPayload: [[String: Any]] = [],
        imageSlotsChanged: Bool = false
    ) async throws -> String {
        guard let url = URL(string: apiUrl) else {
            throw NSError(domain: "BaoHanh", code: -1, userInfo: [NSLocalizedDescriptionKey: "Link Google Script không hợp lệ."])
        }
        var payload: [String: Any] = [
            "so_sn": soSN.trimmingCharacters(in: .whitespacesAndNewlines),
            "ten_khach_hang": tenKhachHang.trimmingCharacters(in: .whitespacesAndNewlines),
            "dia_chi": diaChi.trimmingCharacters(in: .whitespacesAndNewlines),
            "so_dien_thoai": soDienThoai.trimmingCharacters(in: .whitespacesAndNewlines),
            "cong_viec": congViec.trimmingCharacters(in: .whitespacesAndNewlines),
            "ngay_lap_dat": ngayLapDat.trimmingCharacters(in: .whitespacesAndNewlines),
            "password_cam": passwordCam.trimmingCharacters(in: .whitespacesAndNewlines),
            "thoi_han_bao_hanh": thoiHanBaoHanh,
            "lat": lat.trimmingCharacters(in: .whitespacesAndNewlines),
            "lng": lng.trimmingCharacters(in: .whitespacesAndNewlines),
            "google_map_link": googleMapLink.trimmingCharacters(in: .whitespacesAndNewlines),
            "nguoi_nhap": nguoiNhap,
            "images": imagesPayload
        ]
        if isUpdate {
            payload["id"] = id
            payload["user_role"] = userRole
            if imageSlotsChanged {
                payload["imageSlotsChanged"] = true
            }
        }

        let bodyDict: [String: Any] = [
            "action": isUpdate ? "updateInstallation" : "saveInstallation",
            "payload": payload
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyDict)

        let (data, _) = try await session.data(for: req)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "BaoHanh", code: -2, userInfo: [NSLocalizedDescriptionKey: "Phản hồi lưu dữ liệu không hợp lệ."])
        }
        let ok = (json["ok"] as? Bool) ?? false
        if !ok {
            let msg = (json["message"] as? String) ?? "Không thể lưu dữ liệu lắp đặt."
            throw NSError(domain: "BaoHanh", code: -3, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return (json["message"] as? String) ?? "Đã lưu thông tin lắp đặt thành công!"
    }

    func deleteInstallation(id: String, userRole: String) async throws -> String {
        guard let url = URL(string: apiUrl) else {
            throw NSError(domain: "BaoHanh", code: -1, userInfo: [NSLocalizedDescriptionKey: "Link Google Script không hợp lệ."])
        }
        let bodyDict: [String: Any] = [
            "action": "deleteInstallation",
            "payload": [
                "id": id,
                "user_role": userRole
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyDict)

        let (data, _) = try await session.data(for: req)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "BaoHanh", code: -2, userInfo: [NSLocalizedDescriptionKey: "Phản hồi xóa dữ liệu không hợp lệ."])
        }
        let ok = (json["ok"] as? Bool) ?? false
        if !ok {
            let msg = (json["message"] as? String) ?? "Không thể xóa dữ liệu."
            throw NSError(domain: "BaoHanh", code: -3, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return (json["message"] as? String) ?? "Đã xóa danh sách Quét IP!"
    }

    private func parseInstallations(data: Data) -> [InstallationRecord] {
        let rawObj = try? JSONSerialization.jsonObject(with: data)
        let rows: [[String: Any]]
        if let arr = rawObj as? [[String: Any]] {
            rows = arr
        } else if let dict = rawObj as? [String: Any], let arr = dict["rows"] as? [[String: Any]] {
            rows = arr
        } else {
            return []
        }

        return rows.map { item in
            let idVal = (item["id"] as? String) ?? UUID().uuidString
            let bh: Int
            if let i = item["thoi_han_bao_hanh"] as? Int { bh = i }
            else if let s = item["thoi_han_bao_hanh"] as? String, let i = Int(s) { bh = i }
            else { bh = 24 }

            return InstallationRecord(
                id: idVal,
                soSN: stringVal(item["so_sn"]),
                tenKhachHang: stringVal(item["ten_khach_hang"]),
                diaChi: stringVal(item["dia_chi"]),
                soDienThoai: stringVal(item["so_dien_thoai"]),
                congViec: stringVal(item["cong_viec"]),
                passwordCam: stringVal(item["password_cam"]),
                ngayLapDat: stringVal(item["ngay_lap_dat"]),
                lat: stringVal(item["lat"]),
                lng: stringVal(item["lng"]),
                googleMapLink: stringVal(item["google_map_link"]),
                anh1: stringVal(item["anh_1"]),
                anh2: stringVal(item["anh_2"]),
                anh3: stringVal(item["anh_3"]),
                anh4: stringVal(item["anh_4"]),
                thoiHanBaoHanh: bh,
                nguoiNhap: stringVal(item["nguoi_nhap"]),
                thoiGianTao: stringVal(item["thoi_gian_tao"])
            )
        }
    }

    private func stringVal(_ any: Any?) -> String {
        if let s = any as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    static func extractGoogleDriveFileId(from rawUrl: String) -> String? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let patterns = [
            "/d/([a-zA-Z0-9_-]{10,})",
            "[?&]id=([a-zA-Z0-9_-]{10,})"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: (trimmed as NSString).length)),
               match.numberOfRanges > 1 {
                return (trimmed as NSString).substring(with: match.range(at: 1))
            }
        }
        return nil
    }

    func fetchDriveImage(from rawUrl: String, fullResolution: Bool = false) async -> UIImage? {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        var candidateUrls: [String] = []
        if let fileId = Self.extractGoogleDriveFileId(from: trimmed) {
            if fullResolution {
                // Ưu tiên ảnh gốc kích thước thật (=s0 và uc?export=view/download)
                candidateUrls.append("https://lh3.googleusercontent.com/d/\(fileId)=s0")
                candidateUrls.append("https://drive.google.com/uc?export=view&id=\(fileId)")
                candidateUrls.append("https://drive.google.com/uc?export=download&id=\(fileId)")
                candidateUrls.append("https://drive.google.com/thumbnail?id=\(fileId)&sz=w2400")
            } else {
                candidateUrls.append("https://drive.google.com/thumbnail?id=\(fileId)&sz=w600")
                candidateUrls.append("https://lh3.googleusercontent.com/d/\(fileId)=w600")
            }
        }
        candidateUrls.append(trimmed)

        for urlStr in candidateUrls {
            guard let url = URL(string: urlStr) else { continue }
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse,
               http.statusCode == 200,
               let img = UIImage(data: data) {
                return img
            }
        }
        return nil
    }
}
