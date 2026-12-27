import Foundation
import CryptoKit

enum RPC2Error: LocalizedError {
    case invalidURL
    case networkError(String)
    case authFailed(String)
    case rpcError(Int, String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Địa chỉ IP hoặc cổng không hợp lệ"
        case .networkError(let msg): return "Lỗi kết nối: \(msg)"
        case .authFailed(let msg): return "Xác thực thất bại: \(msg)"
        case .rpcError(let code, let msg): return "Lỗi thiết bị (\(code)): \(msg)"
        case .invalidResponse: return "Phản hồi từ thiết bị không hợp lệ"
        }
    }
}

/// Client giao thức Dahua RPC2 JSON-RPC qua HTTP (Cổng 80 / custom HttpPort).
final class DahuaRPC2Service {
    static let shared = DahuaRPC2Service()

    private let session: URLSession
    private var requestId: Int = 1

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 10.0
        self.session = URLSession(configuration: config)
    }

    private func nextId() -> Int {
        requestId += 1
        return requestId
    }

    private func makeRPCURL(ip: String, port: Int, path: String) throws -> URL {
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\0", with: "")
        let safePort = port > 0 ? port : 80
        guard !cleanIP.isEmpty,
              let url = URL(string: "http://\(cleanIP):\(safePort)\(path)") else {
            throw RPC2Error.invalidURL
        }
        return url
    }

    // MARK: - Đăng nhập RPC2 Challenge-Response

    func login(ip: String, port: Int = 80, username: String, password: String) async throws -> String {
        let url = try makeRPCURL(ip: ip, port: port, path: "/RPC2_Login")

        // Bước 1: Lấy random & realm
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

        // Nếu đăng nhập không cần challenge
        if let result = step1Resp["result"] as? Bool, result == true,
           let sessionId = step1Resp["session"] as? String {
            return sessionId
        }

        guard let params = step1Resp["params"] as? [String: Any],
              let random = params["random"] as? String,
              let realm = params["realm"] as? String,
              let sessionId = step1Resp["session"] as? String else {
            throw RPC2Error.authFailed("Không nhận được challenge từ thiết bị")
        }

        let encryption = (params["encryption"] as? String) ?? "Default"
        let encryptedPassword: String
        if encryption.uppercased() == "MD5" {
            let inner = md5Hex("\(username):\(realm):\(password)").uppercased()
            encryptedPassword = md5Hex("\(username):\(random):\(inner)").uppercased()
        } else {
            // Default / Basic
            let inner = md5Hex("\(username):\(realm):\(password)").uppercased()
            encryptedPassword = md5Hex("\(username):\(random):\(inner)").uppercased()
        }

        // Bước 2: Gửi mật khẩu đã băm
        let step2Body: [String: Any] = [
            "method": "global.login",
            "params": [
                "userName": username,
                "password": encryptedPassword,
                "clientType": "Web3.0",
                "authorityType": "Default",
                "passwordType": encryption
            ],
            "id": nextId(),
            "session": sessionId
        ]
        let step2Resp = try await postJSON(url: url, body: step2Body)
        if let result = step2Resp["result"] as? Bool, result == true {
            return (step2Resp["session"] as? String) ?? sessionId
        }

        let errDict = step2Resp["error"] as? [String: Any]
        let errMsg = (errDict?["message"] as? String) ?? "Sai tên đăng nhập hoặc mật khẩu"
        throw RPC2Error.authFailed(errMsg)
    }

    func callRPC(ip: String, port: Int = 80, sessionId: String, method: String, params: [String: Any] = [:]) async throws -> [String: Any] {
        let url = try makeRPCURL(ip: ip, port: port, path: "/RPC2")
        let body: [String: Any] = [
            "method": method,
            "params": params,
            "id": nextId(),
            "session": sessionId
        ]
        let resp = try await postJSON(url: url, body: body)
        if let err = resp["error"] as? [String: Any] {
            let code = (err["code"] as? Int) ?? -1
            let msg = (err["message"] as? String) ?? "Lỗi RPC"
            throw RPC2Error.rpcError(code, msg)
        }
        return resp
    }

    // MARK: - Các API cấu hình chuyên sâu

    func setNetworkConfig(
        ip: String,
        port: Int = 80,
        sessionId: String,
        newIP: String,
        subnetMask: String,
        gateway: String,
        dhcp: Bool
    ) async throws {
        // Tham khảo DoLynk-Care: đọc cấu hình Network hiện tại trước để giữ nguyên các trường như PhysicalAddress/DnsServers
        var table: [String: Any] = [:]
        if let getResp = try? await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.getConfig",
            params: ["name": "Network"]
        ),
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

        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.setConfig",
            params: ["name": "Network", "table": table]
        )
    }

    func fetchPortConfig(ip: String, port: Int = 80, sessionId: String) async -> (tcpPort: Int, httpPort: Int, rtspPort: Int) {
        var tcpPort = 37777
        var httpPort = port > 0 ? port : 80
        var rtspPort = 554

        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.getConfig", params: ["name": "TServer"]),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            if let t = table["TCPPort"] as? Int, t > 0 { tcpPort = t }
            if let h = table["HttpPort"] as? Int, h > 0 { httpPort = h }
            if let r = table["RtspPort"] as? Int, r > 0 { rtspPort = r }
            return (tcpPort, httpPort, rtspPort)
        }

        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.getConfig", params: ["name": "Network"]),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any],
           let portTbl = table["Port"] as? [String: Any] {
            if let t = portTbl["TCPPort"] as? Int, t > 0 { tcpPort = t }
            if let h = portTbl["HttpPort"] as? Int, h > 0 { httpPort = h }
            if let r = portTbl["RtspPort"] as? Int, r > 0 { rtspPort = r }
        }
        return (tcpPort, httpPort, rtspPort)
    }

    func setPortConfig(
        ip: String,
        port: Int = 80,
        sessionId: String,
        username: String,
        password: String,
        tcpPort: Int,
        httpPort: Int,
        rtspPort: Int
    ) async throws -> String {
        // PP1: RPC2 (TServer hoặc Network.Port)
        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.getConfig", params: ["name": "TServer"]),
           let params = resp["params"] as? [String: Any],
           var table = params["table"] as? [String: Any] {
            table["TCPPort"] = tcpPort
            table["HttpPort"] = httpPort
            table["RtspPort"] = rtspPort
            if (try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.setConfig", params: ["name": "TServer", "table": table])) != nil {
                return "PP1: HTTP RPC2 (TServer)"
            }
        }

        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.getConfig", params: ["name": "Network"]),
           let params = resp["params"] as? [String: Any],
           var table = params["table"] as? [String: Any] {
            var portTbl = (table["Port"] as? [String: Any]) ?? [:]
            portTbl["TCPPort"] = tcpPort
            portTbl["HttpPort"] = httpPort
            portTbl["RtspPort"] = rtspPort
            table["Port"] = portTbl
            if (try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.setConfig", params: ["name": "Network", "table": table])) != nil {
                return "PP1: HTTP RPC2 (Network)"
            }
        }

        // PP2: HTTP CGI (/cgi-bin/configManager.cgi?action=setConfig&Network.Port.TCPPort=...)
        let cgiPath = "/cgi-bin/configManager.cgi?action=setConfig&Network.Port.TCPPort=\(tcpPort)&Network.Port.HttpPort=\(httpPort)&Network.Port.RtspPort=\(rtspPort)"
        let url = try makeRPCURL(ip: ip, port: port, path: cgiPath)
        let delegate = DigestAuthDelegate(username: username, password: password)
        let tempSession = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { tempSession.invalidateAndCancel() }
        let (data, response) = try await tempSession.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode == 200,
           let txt = String(data: data, encoding: .utf8), txt.lowercased().contains("ok") {
            return "PP2: HTTP CGI"
        }

        throw RPC2Error.rpcError(-30, "Thiết bị từ chối đổi Port qua RPC2 & CGI")
    }

    func fetchTimeAndNTPConfig(ip: String, port: Int = 80, sessionId: String) async throws -> (currentTime: String, ntpEnabled: Bool, ntpServer: String, ntpPort: Int, timeZoneIndex: Int) {
        var currentTime = "Không đọc được"
        if let timeResp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "global.getCurrentTime"),
           let params = timeResp["params"] as? [String: Any],
           let t = params["time"] as? String {
            currentTime = t
        } else if let timeResp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "global.getCurrentTime"),
                  let t = timeResp["result"] as? String {
            currentTime = t
        }

        var ntpEnabled = false
        var ntpServer = "time.windows.com"
        var ntpPort = 123
        var timeZoneIndex = 12

        if let ntpResp = try? await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.getConfig",
            params: ["name": "NTP"]
        ),
           let params = ntpResp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            ntpEnabled = (table["Enable"] as? Bool) ?? false
            if let addr = table["Address"] as? String, !addr.isEmpty {
                ntpServer = addr
            }
            if let p = table["Port"] as? Int, p > 0 {
                ntpPort = p
            }
            if let tz = table["TimeZone"] as? Int {
                timeZoneIndex = tz
            }
        }

        return (currentTime, ntpEnabled, ntpServer, ntpPort, timeZoneIndex)
    }

    func syncTime(ip: String, port: Int = 80, sessionId: String, date: Date = Date()) async throws {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let timeStr = formatter.string(from: date)
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "global.setCurrentTime",
            params: ["time": timeStr]
        )
    }

    func setNTPConfig(ip: String, port: Int = 80, sessionId: String, enabled: Bool, server: String, ntpPort: Int = 123, timeZoneIndex: Int = 12) async throws {
        let table: [String: Any] = [
            "Enable": enabled,
            "Address": server,
            "Port": ntpPort,
            "TimeZone": timeZoneIndex
        ]
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.setConfig",
            params: ["name": "NTP", "table": table]
        )
    }

    func modifyPassword(ip: String, port: Int = 80, sessionId: String, username: String, oldPass: String, newPass: String) async throws {
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "userManager.modifyPassword",
            params: [
                "name": username,
                "password": newPass,
                "passwordOld": oldPass
            ]
        )
    }

    func setOSDConfig(ip: String, port: Int = 80, sessionId: String, channel: Int = 0, settings: OSDSettings) async throws {
        let channelTitleTable: [String: Any] = [
            "Name": settings.channelTitle,
            "EncodeBlend": settings.showChannelTitle
        ]
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.setConfig",
            params: ["name": "ChannelTitle", "table": [channelTitleTable], "options": ["channel": channel]]
        )

        let timeTitleTable: [String: Any] = [
            "EncodeBlend": settings.showTimeTitle
        ]
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.setConfig",
            params: ["name": "VideoWidget", "table": [["TimeTitle": timeTitleTable]], "options": ["channel": channel]]
        )
    }

    func setEncodeConfig(ip: String, port: Int = 80, sessionId: String, channel: Int = 0, settings: VideoEncodeSettings) async throws {
        let mainVideo: [String: Any] = [
            "Compression": settings.mainCodec,
            "FPS": settings.mainFPS,
            "BitRate": settings.mainBitrate
        ]
        let extraVideo: [String: Any] = [
            "Compression": settings.subCodec,
            "FPS": settings.subFPS,
            "BitRate": settings.subBitrate
        ]
        let table: [[String: Any]] = [[
            "MainFormat": [["Video": mainVideo]],
            "ExtraFormat": [["Video": extraVideo]]
        ]]
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.setConfig",
            params: ["name": "Encode", "table": table, "options": ["channel": channel]]
        )
    }

    func setNightVisionConfig(ip: String, port: Int = 80, sessionId: String, channel: Int = 0, mode: NightVisionMode) async throws {
        let dayNightMode: String
        switch mode {
        case .auto: dayNightMode = "Auto"
        case .fullColor: dayNightMode = "Color"
        case .smartDualLight: dayNightMode = "SmartDualLight"
        case .dayOnly: dayNightMode = "Day"
        case .nightOnly: dayNightMode = "BlackWhite"
        }
        let table: [[String: Any]] = [[
            "DayNightColor": dayNightMode
        ]]
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "configManager.setConfig",
            params: ["name": "VideoInOptions", "table": table, "options": ["channel": channel]]
        )
    }

    func rebootDevice(ip: String, port: Int = 80, sessionId: String) async throws {
        _ = try await callRPC(ip: ip, port: port, sessionId: sessionId, method: "magicBox.reboot")
    }

    func factoryReset(ip: String, port: Int = 80, sessionId: String, keepNetwork: Bool = true) async throws {
        _ = try await callRPC(
            ip: ip,
            port: port,
            sessionId: sessionId,
            method: "magicBox.restoreDefault",
            params: ["type": keepNetwork ? 1 : 0]
        )
    }

    func fetchStorageInfo(ip: String, port: Int = 80, sessionId: String) async throws -> [StorageDiskInfo] {
        let resp = try await callRPC(ip: ip, port: port, sessionId: sessionId, method: "storage.getDeviceAllInfo")
        guard let params = resp["params"] as? [String: Any],
              let list = params["info"] as? [[String: Any]] else {
            return []
        }
        return list.enumerated().map { idx, item in
            let name = (item["Name"] as? String) ?? "Ổ đĩa \(idx + 1)"
            let state = (item["State"] as? String) ?? "Normal"
            let details = (item["Detail"] as? [[String: Any]])?.first
            let totalBytes = (details?["TotalBytes"] as? Double) ?? 0
            let usedBytes = (details?["UsedBytes"] as? Double) ?? 0
            return StorageDiskInfo(
                id: "\(idx)_\(name)",
                name: name,
                totalGB: totalBytes / 1_073_741_824.0,
                usedGB: usedBytes / 1_073_741_824.0,
                status: state,
                type: (item["Type"] as? String) ?? "HDD/SD"
            )
        }
    }

    /// Lấy ảnh snapshot trực tiếp để xem trước (Live Preview) qua HTTP Digest / Basic
    func fetchSnapshot(ip: String, port: Int = 80, username: String, password: String, channel: Int = 1) async -> Data? {
        guard let url = try? makeRPCURL(ip: ip, port: port, path: "/cgi-bin/snapshot.cgi?channel=\(channel)") else {
            return nil
        }
        let delegate = DigestAuthDelegate(username: username, password: password)
        let tempSession = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { tempSession.invalidateAndCancel() }
        do {
            let (data, response) = try await tempSession.data(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode == 200, data.count > 100 {
                return data
            }
        } catch {
            return nil
        }
        return nil
    }

    /// Lấy thông tin tên, model, serial, firmware qua RPC2 (bổ sung khi cần)
    func fetchBasicDeviceDetails(ip: String, port: Int = 80, sessionId: String) async -> (deviceType: String?, serialNo: String?, version: String?, machineName: String?) {
        var deviceType: String?
        var serialNo: String?
        var version: String?
        var machineName: String?

        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "magicBox.getDeviceType"),
           let params = resp["params"] as? [String: Any] {
            deviceType = params["type"] as? String
        }
        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "magicBox.getSerialNo"),
           let params = resp["params"] as? [String: Any] {
            serialNo = params["sn"] as? String
        }
        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "magicBox.getSoftwareVersion"),
           let params = resp["params"] as? [String: Any],
           let ver = params["version"] as? [String: Any] {
            version = ver["Version"] as? String
        }
        if let resp = try? await callRPC(ip: ip, port: port, sessionId: sessionId, method: "configManager.getConfig", params: ["name": "General"]),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            machineName = table["MachineName"] as? String
        }
        return (deviceType, serialNo, version, machineName)
    }

    // MARK: - Helpers

    private func postJSON(url: URL, body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, _) = try await session.data(for: request)
        guard let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw RPC2Error.invalidResponse
        }
        return json
    }

    private func md5Hex(_ string: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(string.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

private final class DigestAuthDelegate: NSObject, URLSessionTaskDelegate {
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
