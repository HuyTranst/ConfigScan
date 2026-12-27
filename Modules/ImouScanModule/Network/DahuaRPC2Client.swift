import Foundation
import CryptoKit

struct RPC2Session {
    let ip: String
    let port: Int
    let sessionId: String
    let username: String
}

struct ImouTimeNTPInfo {
    var currentTime: String
    var ntpEnabled: Bool
    var ntpServer: String
    var ntpPort: Int
    var timeZone: Int
}

struct ImouStorageItem: Identifiable {
    let id: String
    var name: String
    var totalGB: Double
    var usedGB: Double
    var status: String
    var type: String
}

struct ImouAutoMaintainConfig {
    var enabled: Bool = false
    var day: Int = 0 // 0: Hàng ngày, 1..7: Thứ 2..Chủ nhật
    var hour: Int = 3
    var minute: Int = 0
}

enum ImouRecordRuleMode: String, CaseIterable, Identifiable {
    case schedule = "Schedule"
    case continuous = "Continuous"
    case ecoAOR = "AOR"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .schedule: return "Lưu theo lịch trình (Chuyển động)"
        case .continuous: return "Lưu liên tục 24/7"
        case .ecoAOR: return "Lưu tiết kiệm (Chế độ AOR)"
        }
    }

    var subtitle: String {
        switch self {
        case .schedule: return "Chỉ ghi hình khi phát hiện chuyển động hoặc theo khung giờ đã đặt."
        case .continuous: return "Ghi hình liên tục cả ngày không ngắt quãng."
        case .ecoAOR: return "Ghi hình tiết kiệm / Always-On Recording (nếu camera hỗ trợ AOR)."
        }
    }
}

enum SavedPasswordStore {
    private static let key = "ImouConfig_LastPassword"

    static var lastPassword: String {
        get { UserDefaults.standard.string(forKey: key) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

final class DahuaRPC2Client {
    static let shared = DahuaRPC2Client()

    private let session: URLSession
    private var requestCounter: Int = 1

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 12.0
        self.session = URLSession(configuration: config)
    }

    private func nextId() -> Int {
        requestCounter += 1
        return requestCounter
    }

    private func md5Hex(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    private func safeURL(ip: String, port: Int, path: String) throws -> URL {
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\0", with: "")
        let safePort = port > 0 ? port : 80
        guard !cleanIP.isEmpty,
              let url = URL(string: "http://\(cleanIP):\(safePort)\(path)") else {
            throw NSError(domain: "RPC2", code: -1000, userInfo: [NSLocalizedDescriptionKey: "Địa chỉ IP hoặc cổng không hợp lệ."])
        }
        return url
    }

    func login(ip: String, port: Int = 80, username: String = "admin", password: String) async throws -> RPC2Session {
        let safePort = port > 0 ? port : 80
        let url = try safeURL(ip: ip, port: safePort, path: "/RPC2_Login")

        // Bước 1: Yêu cầu challenge (realm + random)
        let step1Body: [String: Any] = [
            "method": "global.login",
            "params": [
                "userName": username,
                "password": "",
                "clientType": "Web3.0"
            ],
            "id": nextId()
        ]

        let step1Resp = try await postJSON(url: url, body: step1Body)
        if let result = step1Resp["result"] as? Bool, result == true,
           let activeSession = step1Resp["session"] as? String {
            SavedPasswordStore.lastPassword = password
            return RPC2Session(ip: ip, port: safePort, sessionId: activeSession, username: username)
        }

        guard let params = step1Resp["params"] as? [String: Any],
              let realm = params["realm"] as? String,
              let random = params["random"] as? String,
              let sessionStr = step1Resp["session"] as? String else {
            throw NSError(domain: "RPC2", code: -1, userInfo: [NSLocalizedDescriptionKey: "Thiết bị không phản hồi giao thức RPC2."])
        }

        let encryption = (params["encryption"] as? String) ?? "Default"
        // Bước 2: Mã hóa challenge Dahua: MD5(userName:random:MD5(userName:realm:password))
        let ha1 = md5Hex("\(username):\(realm):\(password)")
        let responseHash = md5Hex("\(username):\(random):\(ha1)")

        let step2Body: [String: Any] = [
            "method": "global.login",
            "params": [
                "userName": username,
                "password": responseHash,
                "clientType": "Web3.0",
                "authorityType": "Default",
                "passwordType": encryption
            ],
            "id": nextId(),
            "session": sessionStr
        ]

        let step2Resp = try await postJSON(url: url, body: step2Body)
        if let result = step2Resp["result"] as? Bool, result {
            let activeSession = (step2Resp["session"] as? String) ?? sessionStr
            SavedPasswordStore.lastPassword = password
            return RPC2Session(ip: ip, port: safePort, sessionId: activeSession, username: username)
        }

        let errorInfo = step2Resp["error"] as? [String: Any]
        let code = (errorInfo?["code"] as? Int) ?? -1
        if code == 268632069 || code == 268632068 {
            throw NSError(domain: "RPC2", code: code, userInfo: [NSLocalizedDescriptionKey: "Lỗi tài khoản hoặc mật khẩu. Vui lòng kiểm tra trạng thái thiết bị của bạn và thử lại."])
        }
        if code == 268632085 {
            throw NSError(domain: "RPC2", code: code, userInfo: [NSLocalizedDescriptionKey: "Tài khoản đang bị khóa tạm thời do sai mật khẩu nhiều lần (Mã 268632085). Hãy đợi 5–30 phút hoặc khởi động lại camera."])
        }
        throw NSError(domain: "RPC2", code: code, userInfo: [NSLocalizedDescriptionKey: "Đăng nhập thiết bị thất bại (Mã \(code))."])
    }

    func logout(rpc: RPC2Session) async {
        guard let url = try? safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2") else { return }
        let body: [String: Any] = [
            "method": "global.logout",
            "params": NSNull(),
            "id": nextId(),
            "session": rpc.sessionId
        ]
        _ = try? await postJSON(url: url, body: body)
    }

    func modifyPassword(rpc: RPC2Session, oldPassword: String, newPassword: String) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "userManager.modifyPassword",
            "params": [
                "name": rpc.username,
                "password": newPassword,
                "passwordOld": oldPassword
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -2, userInfo: [NSLocalizedDescriptionKey: "Thay đổi mật khẩu thất bại."])
        }
        SavedPasswordStore.lastPassword = newPassword
    }

    func syncTime(rpc: RPC2Session, date: Date, enableNTPPlus7: Bool = true) async throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if enableNTPPlus7 {
            formatter.timeZone = TimeZone(secondsFromGMT: 7 * 3600)
        }
        let timeStr = formatter.string(from: date)

        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")

        if enableNTPPlus7 {
            // 1. Đọc & cập nhật múi giờ UTC+07:00 (giữ nguyên các trường sẵn có trong Locales)
            if let locResp = try? await callConfigGet(rpc: rpc, name: "Locales"),
               let params = locResp["params"] as? [String: Any],
               var locTable = params["table"] as? [String: Any] {
                locTable["TimeZone"] = 20
                try? await callConfigSet(rpc: rpc, name: "Locales", table: locTable)
            }

            // 2. Đọc & bật đồng bộ NTP tự động (giữ nguyên các trường sẵn có trong NTP)
            var ntpTable: [String: Any] = [:]
            if let ntpResp = try? await callConfigGet(rpc: rpc, name: "NTP"),
               let params = ntpResp["params"] as? [String: Any],
               let existing = params["table"] as? [String: Any] {
                ntpTable = existing
            }
            ntpTable["Enable"] = true
            ntpTable["Address"] = "pool.ntp.org"
            ntpTable["Port"] = 123
            ntpTable["UpdatePeriod"] = 60
            ntpTable["TimeZone"] = 20
            try? await callConfigSet(rpc: rpc, name: "NTP", table: ntpTable)
        }

        // 3. Đồng bộ thời gian ngay lập tức
        let body: [String: Any] = [
            "method": "global.setCurrentTime",
            "params": ["time": timeStr],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -3, userInfo: [NSLocalizedDescriptionKey: "Đồng bộ thời gian thất bại."])
        }
    }

    func reboot(rpc: RPC2Session) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "magicBox.reboot",
            "params": NSNull(),
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -4, userInfo: [NSLocalizedDescriptionKey: "Khởi động lại thiết bị thất bại."])
        }
    }

    func resetSystem(rpc: RPC2Session) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "magicBox.resetSystem",
            "params": ["type": "All"],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        if (resp["result"] as? Bool) == true { return }

        // Fallback configManager.restore
        let fallbackBody: [String: Any] = [
            "method": "configManager.restore",
            "params": ["name": "All"],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let fallbackResp = try await postJSON(url: url, body: fallbackBody)
        guard (fallbackResp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -5, userInfo: [NSLocalizedDescriptionKey: "Đặt lại thiết bị thất bại."])
        }
    }

    func getChannelTitles(rpc: RPC2Session) async -> [ChannelInfo] {
        guard let url = try? safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2") else {
            return [ChannelInfo(id: 0, name: "Camera 1", showName: true, resolution: "1920x1080", fps: 25, bitrate: 2048)]
        }
        let body: [String: Any] = [
            "method": "configManager.getConfig",
            "params": ["name": "ChannelTitle"],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        guard let resp = try? await postJSON(url: url, body: body),
              let params = resp["params"] as? [String: Any],
              let table = params["table"] as? [[String: Any]] else {
            return [ChannelInfo(id: 0, name: "Camera 1", showName: true, resolution: "1920x1080", fps: 25, bitrate: 2048)]
        }

        return table.enumerated().map { idx, item in
            let name = (item["Name"] as? String) ?? "Kênh \(idx + 1)"
            return ChannelInfo(id: idx, name: name, showName: true, resolution: "1920x1080", fps: 25, bitrate: 2048)
        }
    }

    func setChannelTitle(rpc: RPC2Session, channelIndex: Int, name: String) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": [
                "name": "ChannelTitle",
                "table": [
                    ["Name": name]
                ],
                "options": ["channel": channelIndex]
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -6, userInfo: [NSLocalizedDescriptionKey: "Lưu tên kênh thất bại."])
        }
    }

    func setNightVision(rpc: RPC2Session, mode: NightVisionMode) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": [
                "name": "Lighting",
                "table": [
                    ["Mode": mode.rawValue]
                ]
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -7, userInfo: [NSLocalizedDescriptionKey: "Cấu hình tầm nhìn ban đêm thất bại."])
        }
    }

    func setPrivateTCP(rpc: RPC2Session, enabled: Bool) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": [
                "name": "PrivateProtocol",
                "table": ["Enable": enabled]
            ],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -8, userInfo: [NSLocalizedDescriptionKey: "Thao tác không hợp lệ hoặc thiết bị không hỗ trợ."])
        }
    }

    func uploadFirmware(rpc: RPC2Session, fileData: Data) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2_Upload?session=\(rpc.sessionId)")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.httpBody = fileData
        req.timeoutInterval = 60

        let (_, response) = try await session.data(for: req)
        if let httpResp = response as? HTTPURLResponse, !(200...299).contains(httpResp.statusCode) {
            throw NSError(domain: "RPC2", code: httpResp.statusCode, userInfo: [NSLocalizedDescriptionKey: "Nâng cấp thiết bị thất bại (HTTP \(httpResp.statusCode))."])
        }
    }

    private func postJSON(url: URL, body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, _) = try await session.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw NSError(domain: "RPC2", code: -99, userInfo: [NSLocalizedDescriptionKey: "Dữ liệu phản hồi không hợp lệ."])
        }
        return obj
    }

    // MARK: - Tính năng mở rộng cho Imou Scan

    private func callConfigGet(rpc: RPC2Session, name: String, options: [String: Any]? = nil) async throws -> [String: Any] {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        var params: [String: Any] = ["name": name]
        if let options { params["options"] = options }
        let body: [String: Any] = [
            "method": "configManager.getConfig",
            "params": params,
            "id": nextId(),
            "session": rpc.sessionId
        ]
        return try await postJSON(url: url, body: body)
    }

    private func callConfigSet(rpc: RPC2Session, name: String, table: Any, options: [String: Any]? = nil) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        var params: [String: Any] = ["name": name, "table": table]
        if let options { params["options"] = options }
        let body: [String: Any] = [
            "method": "configManager.setConfig",
            "params": params,
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard (resp["result"] as? Bool) == true else {
            let err = resp["error"] as? [String: Any]
            let msg = (err?["message"] as? String) ?? "Thiết bị từ chối cập nhật cấu hình \(name)."
            throw NSError(domain: "RPC2", code: -20, userInfo: [NSLocalizedDescriptionKey: msg])
        }
    }

    /// Đọc giờ hiện tại & cấu hình NTP trên thiết bị
    func fetchTimeAndNTPInfo(rpc: RPC2Session) async throws -> ImouTimeNTPInfo {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        var currentTime = "Không đọc được"
        let timeBody: [String: Any] = [
            "method": "global.getCurrentTime",
            "params": NSNull(),
            "id": nextId(),
            "session": rpc.sessionId
        ]
        if let timeResp = try? await postJSON(url: url, body: timeBody) {
            if let params = timeResp["params"] as? [String: Any], let t = params["time"] as? String {
                currentTime = t
            } else if let t = timeResp["result"] as? String {
                currentTime = t
            }
        }

        var ntpEnabled = false
        var ntpServer = "pool.ntp.org"
        var ntpPort = 123
        var timeZone = 20

        if let ntpResp = try? await callConfigGet(rpc: rpc, name: "NTP"),
           let params = ntpResp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            ntpEnabled = (table["Enable"] as? Bool) ?? false
            if let addr = table["Address"] as? String, !addr.isEmpty { ntpServer = addr }
            if let p = table["Port"] as? Int, p > 0 { ntpPort = p }
            if let tz = table["TimeZone"] as? Int { timeZone = tz }
        }

        if let locResp = try? await callConfigGet(rpc: rpc, name: "Locales"),
           let params = locResp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any],
           let tz = table["TimeZone"] as? Int {
            timeZone = tz
        }

        return ImouTimeNTPInfo(
            currentTime: currentTime,
            ntpEnabled: ntpEnabled,
            ntpServer: ntpServer,
            ntpPort: ntpPort,
            timeZone: timeZone
        )
    }

    /// Lấy danh sách thẻ nhớ / ổ lưu trữ
    func fetchStorageList(rpc: RPC2Session) async throws -> [ImouStorageItem] {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body: [String: Any] = [
            "method": "storage.getDeviceAllInfo",
            "params": NSNull(),
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        guard let params = resp["params"] as? [String: Any],
              let list = params["info"] as? [[String: Any]] else {
            return []
        }
        return list.enumerated().map { idx, item in
            let name = (item["Name"] as? String) ?? "/dev/mmc0"
            let state = (item["State"] as? String) ?? "Normal"
            let details = (item["Detail"] as? [[String: Any]])?.first
            let totalBytes = (details?["TotalBytes"] as? Double) ?? 0
            let usedBytes = (details?["UsedBytes"] as? Double) ?? 0
            return ImouStorageItem(
                id: "\(idx)_\(name)",
                name: name,
                totalGB: totalBytes / 1_073_741_824.0,
                usedGB: usedBytes / 1_073_741_824.0,
                status: state,
                type: (item["Type"] as? String) ?? "SDCard"
            )
        }
    }

    /// Format thẻ nhớ / ổ đĩa
    func formatStorage(rpc: RPC2Session, storageName: String) async throws {
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: "/RPC2")
        let body1: [String: Any] = [
            "method": "storage.formatStorageDevice",
            "params": ["name": storageName],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp1 = try await postJSON(url: url, body: body1)
        if (resp1["result"] as? Bool) == true { return }

        let body2: [String: Any] = [
            "method": "storage.format",
            "params": ["name": storageName, "type": 0],
            "id": nextId(),
            "session": rpc.sessionId
        ]
        let resp2 = try await postJSON(url: url, body: body2)
        guard (resp2["result"] as? Bool) == true else {
            throw NSError(domain: "RPC2", code: -21, userInfo: [NSLocalizedDescriptionKey: "Format thẻ nhớ thất bại hoặc thiết bị không hỗ trợ."])
        }
    }

    /// Đọc & Bật/Tắt Tin nhắn thông báo (Push Notification)
    func getPushNotification(rpc: RPC2Session) async -> Bool {
        for cfgName in ["MobilePushNotification", "Push"] {
            if let resp = try? await callConfigGet(rpc: rpc, name: cfgName),
               let params = resp["params"] as? [String: Any] {
                if let table = params["table"] as? [String: Any], let en = table["Enable"] as? Bool {
                    return en
                }
                if let list = params["table"] as? [[String: Any]], let en = list.first?["Enable"] as? Bool {
                    return en
                }
            }
        }
        return false
    }

    func setPushNotification(rpc: RPC2Session, enabled: Bool) async throws {
        for cfgName in ["MobilePushNotification", "Push"] {
            if let resp = try? await callConfigGet(rpc: rpc, name: cfgName),
               let params = resp["params"] as? [String: Any] {
                if var table = params["table"] as? [String: Any] {
                    table["Enable"] = enabled
                    try await callConfigSet(rpc: rpc, name: cfgName, table: table)
                    return
                }
                if var list = params["table"] as? [[String: Any]], !list.isEmpty {
                    list[0]["Enable"] = enabled
                    try await callConfigSet(rpc: rpc, name: cfgName, table: list)
                    return
                }
            }
        }
        try await callConfigSet(rpc: rpc, name: "MobilePushNotification", table: ["Enable": enabled])
    }

    /// Đọc & Bật/Tắt Phát hiện chuyển động (MotionDetect)
    func getMotionDetect(rpc: RPC2Session) async -> Bool {
        if let resp = try? await callConfigGet(rpc: rpc, name: "MotionDetect", options: ["channel": 0]),
           let params = resp["params"] as? [String: Any] {
            if let list = params["table"] as? [[String: Any]], let en = list.first?["Enable"] as? Bool {
                return en
            }
            if let table = params["table"] as? [String: Any], let en = table["Enable"] as? Bool {
                return en
            }
        }
        return false
    }

    func setMotionDetect(rpc: RPC2Session, enabled: Bool) async throws {
        if let resp = try? await callConfigGet(rpc: rpc, name: "MotionDetect", options: ["channel": 0]),
           let params = resp["params"] as? [String: Any] {
            if var list = params["table"] as? [[String: Any]], !list.isEmpty {
                list[0]["Enable"] = enabled
                try await callConfigSet(rpc: rpc, name: "MotionDetect", table: list, options: ["channel": 0])
                return
            }
            if var table = params["table"] as? [String: Any] {
                table["Enable"] = enabled
                try await callConfigSet(rpc: rpc, name: "MotionDetect", table: table, options: ["channel": 0])
                return
            }
        }
        try await callConfigSet(rpc: rpc, name: "MotionDetect", table: [["Enable": enabled]], options: ["channel": 0])
    }

    /// Đọc & Bật/Tắt WDR (Wide Dynamic Range)
    func getWDR(rpc: RPC2Session) async -> Bool {
        if let resp = try? await callConfigGet(rpc: rpc, name: "VideoInOptions", options: ["channel": 0]),
           let params = resp["params"] as? [String: Any],
           let list = params["table"] as? [[String: Any]],
           let first = list.first {
            if let wdr = first["WideDynamicRange"] as? [String: Any],
               let mode = wdr["Mode"] as? String {
                return mode.lowercased() == "open" || mode.lowercased() == "on"
            }
            if let bl = first["Backlight"] as? [String: Any],
               let mode = bl["Mode"] as? String {
                return mode.uppercased() == "WDR"
            }
        }
        return false
    }

    func setWDR(rpc: RPC2Session, enabled: Bool) async throws {
        var row: [String: Any] = [:]
        if let resp = try? await callConfigGet(rpc: rpc, name: "VideoInOptions", options: ["channel": 0]),
           let params = resp["params"] as? [String: Any],
           let list = params["table"] as? [[String: Any]],
           let first = list.first {
            row = first
        }
        var wdr = (row["WideDynamicRange"] as? [String: Any]) ?? [:]
        wdr["Mode"] = enabled ? "Open" : "Close"
        row["WideDynamicRange"] = wdr

        var bl = (row["Backlight"] as? [String: Any]) ?? [:]
        bl["Mode"] = enabled ? "WDR" : "Off"
        row["Backlight"] = bl

        try await callConfigSet(rpc: rpc, name: "VideoInOptions", table: [row], options: ["channel": 0])
    }

    /// Đọc & Cấu hình Tự bảo trì theo thời gian (AutoMaintain)
    func getAutoMaintain(rpc: RPC2Session) async -> ImouAutoMaintainConfig {
        var cfg = ImouAutoMaintainConfig()
        if let resp = try? await callConfigGet(rpc: rpc, name: "AutoMaintain"),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            let day = (table["AutoRebootDay"] as? Int) ?? -1
            cfg.enabled = (table["AutoRebootEnable"] as? Bool) ?? (day >= 0)
            cfg.day = day >= 0 ? day : 0
            cfg.hour = (table["AutoRebootHour"] as? Int) ?? 3
            cfg.minute = (table["AutoRebootMinute"] as? Int) ?? 0
        }
        return cfg
    }

    func setAutoMaintain(rpc: RPC2Session, config: ImouAutoMaintainConfig) async throws {
        var table: [String: Any] = [:]
        if let resp = try? await callConfigGet(rpc: rpc, name: "AutoMaintain"),
           let params = resp["params"] as? [String: Any],
           let existing = params["table"] as? [String: Any] {
            table = existing
        }
        table["AutoRebootEnable"] = config.enabled
        table["AutoRebootDay"] = config.enabled ? config.day : -1
        table["AutoRebootHour"] = config.hour
        table["AutoRebootMinute"] = config.minute
        try await callConfigSet(rpc: rpc, name: "AutoMaintain", table: table)
    }

    /// Đọc & Cấu hình Quy tắc lưu trữ ghi hình (Lịch trình / Liên tục / AOR tiết kiệm)
    func getRecordRule(rpc: RPC2Session) async -> ImouRecordRuleMode {
        if let aorResp = try? await callConfigGet(rpc: rpc, name: "AOR", options: ["channel": 0]),
           let params = aorResp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any],
           (table["Enable"] as? Bool) == true {
            return .ecoAOR
        }
        if let resp = try? await callConfigGet(rpc: rpc, name: "RecordMode", options: ["channel": 0]),
           let params = resp["params"] as? [String: Any],
           let list = params["table"] as? [[String: Any]],
           let modeStr = list.first?["Mode"] as? String {
            if modeStr.lowercased() == "manual" || modeStr.lowercased() == "allday" {
                return .continuous
            }
        }
        return .schedule
    }

    func setRecordRule(rpc: RPC2Session, mode: ImouRecordRuleMode) async throws {
        switch mode {
        case .schedule:
            try? await callConfigSet(rpc: rpc, name: "AOR", table: ["Enable": false], options: ["channel": 0])
            try await callConfigSet(rpc: rpc, name: "RecordMode", table: [["Mode": "Auto"]], options: ["channel": 0])
        case .continuous:
            try? await callConfigSet(rpc: rpc, name: "AOR", table: ["Enable": false], options: ["channel": 0])
            try await callConfigSet(rpc: rpc, name: "RecordMode", table: [["Mode": "Manual"]], options: ["channel": 0])
        case .ecoAOR:
            // Thử bật AOR (Always-On Recording), fallback sang RecordMode Auto + Smart/Eco nếu không có bảng AOR
            do {
                try await callConfigSet(rpc: rpc, name: "AOR", table: ["Enable": true], options: ["channel": 0])
            } catch {
                try await callConfigSet(rpc: rpc, name: "RecordMode", table: [["Mode": "Auto", "PreRecord": 0]], options: ["channel": 0])
            }
        }
    }

    /// Đổi IP qua HTTP RPC2 (fallback khi thiết bị chặn/không phản hồi DHIP 37810)
    func setNetworkConfig(
        rpc: RPC2Session,
        newIP: String,
        subnetMask: String,
        gateway: String,
        dhcp: Bool
    ) async throws {
        var table: [String: Any] = [:]
        if let getResp = try? await callConfigGet(rpc: rpc, name: "Network"),
           let params = getResp["params"] as? [String: Any],
           let existingTable = params["table"] as? [String: Any] {
            table = existingTable
        }
        var eth0 = (table["eth0"] as? [String: Any]) ?? [:]
        eth0["IPAddress"] = newIP
        eth0["SubnetMask"] = subnetMask
        eth0["DefaultGateway"] = gateway
        eth0["DhcpEnable"] = dhcp
        table["eth0"] = eth0
        try await callConfigSet(rpc: rpc, name: "Network", table: table)
    }

    /// Đọc cấu hình Port (TCP 37777 / HTTP 80 / RTSP 554)
    func getPortConfig(rpc: RPC2Session) async -> (tcpPort: Int, httpPort: Int, rtspPort: Int) {
        var tcpPort = 37777
        var httpPort = rpc.port > 0 ? rpc.port : 80
        var rtspPort = 554

        if let resp = try? await callConfigGet(rpc: rpc, name: "TServer"),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            if let t = table["TCPPort"] as? Int, t > 0 { tcpPort = t }
            if let h = table["HttpPort"] as? Int, h > 0 { httpPort = h }
            if let r = table["RtspPort"] as? Int, r > 0 { rtspPort = r }
            return (tcpPort, httpPort, rtspPort)
        }

        if let resp = try? await callConfigGet(rpc: rpc, name: "Network"),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any],
           let portTbl = table["Port"] as? [String: Any] {
            if let t = portTbl["TCPPort"] as? Int, t > 0 { tcpPort = t }
            if let h = portTbl["HttpPort"] as? Int, h > 0 { httpPort = h }
            if let r = portTbl["RtspPort"] as? Int, r > 0 { rtspPort = r }
        }
        return (tcpPort, httpPort, rtspPort)
    }

    /// Đổi Port qua RPC2 hoặc CGI (trả về tên phương pháp thành công)
    func setPortConfig(rpc: RPC2Session, password: String, tcpPort: Int, httpPort: Int, rtspPort: Int) async throws -> String {
        // PP1: HTTP RPC2 (TServer hoặc Network.Port)
        if let resp = try? await callConfigGet(rpc: rpc, name: "TServer"),
           let params = resp["params"] as? [String: Any],
           var table = params["table"] as? [String: Any] {
            table["TCPPort"] = tcpPort
            table["HttpPort"] = httpPort
            table["RtspPort"] = rtspPort
            if (try? await callConfigSet(rpc: rpc, name: "TServer", table: table)) != nil {
                return "PP1: HTTP RPC2 (TServer)"
            }
        }

        if let resp = try? await callConfigGet(rpc: rpc, name: "Network"),
           let params = resp["params"] as? [String: Any],
           var table = params["table"] as? [String: Any] {
            var portTbl = (table["Port"] as? [String: Any]) ?? [:]
            portTbl["TCPPort"] = tcpPort
            portTbl["HttpPort"] = httpPort
            portTbl["RtspPort"] = rtspPort
            table["Port"] = portTbl
            if (try? await callConfigSet(rpc: rpc, name: "Network", table: table)) != nil {
                return "PP1: HTTP RPC2 (Network)"
            }
        }

        // PP2: HTTP CGI chuẩn (tham khảo DahuaQuickConfig: /cgi-bin/configManager.cgi?action=setConfig&Network.Port.TCPPort=...)
        let cgiPath = "/cgi-bin/configManager.cgi?action=setConfig&Network.Port.TCPPort=\(tcpPort)&Network.Port.HttpPort=\(httpPort)&Network.Port.RtspPort=\(rtspPort)"
        let url = try safeURL(ip: rpc.ip, port: rpc.port, path: cgiPath)
        let delegate = ImouDigestAuthDelegate(username: rpc.username, password: password)
        let tempSession = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { tempSession.invalidateAndCancel() }
        let (data, response) = try await tempSession.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode == 200,
           let txt = String(data: data, encoding: .utf8), txt.lowercased().contains("ok") {
            return "PP2: HTTP CGI"
        }

        throw NSError(domain: "RPC2", code: -30, userInfo: [NSLocalizedDescriptionKey: "Thiết bị từ chối đổi Port qua RPC2 & CGI."])
    }
}

private final class ImouDigestAuthDelegate: NSObject, URLSessionTaskDelegate {
    let username: String
    let password: String

    init(username: String, password: String) {
        self.username = username
        self.password = password
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.previousFailureCount > 1 {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        let credential = URLCredential(user: username, password: password, persistence: .forSession)
        completionHandler(.useCredential, credential)
    }
}
