import Foundation
import CryptoKit
import Darwin

// MARK: - Models cho CloudSN

struct CloudSNDDNSConfig {
    var enabled: Bool = false
    var serverType: String = "DHDDNS"
    var serverIP: String = "www.dahuaddns.com"
    var domainName: String = ""
    var username: String = ""
    var password: String = ""
    var timeAlive: Int = 10
    var rawItem: [String: Any] = [:]
}

struct CloudSNAutoMaintain {
    var enabled: Bool = false
    var day: Int = 0
    var hour: Int = 3
    var minute: Int = 0
}

struct CloudSNPortConfig {
    var tcpPort: Int = 37777
    var httpPort: Int = 80
    var rtspPort: Int = 554
}

struct CloudSNOverlayConfig {
    var channelName: String = "Camera 1"
    var showChannelName: Bool = true
    var showTimeTitle: Bool = true
}

struct CloudSNSession {
    let serialNo: String
    let ip: String
    let port: Int
    let username: String
    let password: String
    let sessionId: String
    let machineName: String
    let mac: String
    let subnetMask: String
    let gateway: String
    let connectionMode: String
}

// MARK: - CloudSN Service

final class CloudSNService {
    static let shared = CloudSNService()

    private let session: URLSession
    private var reqId: Int = 1

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 6.0
        cfg.timeoutIntervalForResource = 10.0
        self.session = URLSession(configuration: cfg)
    }

    private func nextId() -> Int {
        reqId += 1
        return reqId
    }

    // MARK: - Đăng nhập bằng SN + Mật khẩu

    func loginBySN(
        serialNo: String,
        hostOverride: String = "",
        portOverride: Int = 80,
        username: String = "admin",
        password: String
    ) async throws -> CloudSNSession {
        let cleanSN = serialNo.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanHost = hostOverride.trimmingCharacters(in: .whitespacesAndNewlines)

        var targetIP = cleanHost
        var targetPort = portOverride > 0 ? portOverride : 80
        var mac = ""
        var subnetMask = "255.255.255.0"
        var gateway = "192.168.1.1"
        var resolvedSN = cleanSN
        var connectionMode = "Host/DDNS trực tiếp"

        // Nếu không nhập Host/DDNS -> tìm thiết bị theo SN trên mạng LAN (DHIP 37810 + Multicast 239.255.255.251)
        if targetIP.isEmpty {
            guard !cleanSN.isEmpty else {
                throw NSError(domain: "CloudSN", code: -1, userInfo: [NSLocalizedDescriptionKey: "Vui lòng nhập Số SN thiết bị (hoặc IP/DDNS)."])
            }
            if let found = await findDeviceBySNInLAN(sn: cleanSN) {
                targetIP = found.ip
                targetPort = found.httpPort > 0 ? found.httpPort : 80
                mac = found.mac
                subnetMask = found.subnetMask
                gateway = found.gateway
                resolvedSN = found.serialNo
                connectionMode = "LAN theo SN (\(targetIP):\(targetPort))"
            } else {
                throw NSError(
                    domain: "CloudSN",
                    code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "Không tìm thấy SN \(cleanSN) trong mạng LAN. Lưu ý: giao thức P2P Cloud độc quyền của SmartPSS (P2PDll.dll) cần SDK C++ trên thiết bị; nếu cấu hình từ xa hãy nhập thêm tên miền DDNS / IP của camera."]
                )
            }
        }

        // Đăng nhập RPC2 Challenge-Response
        let sid = try await rpc2Login(ip: targetIP, port: targetPort, username: username, password: password)

        // Lấy Tên thiết bị (MachineName) & SN thật từ thiết bị
        var machineName = resolvedSN
        if let genResp = try? await callRPC(ip: targetIP, port: targetPort, sessionId: sid, method: "configManager.getConfig", params: ["name": "General"]),
           let params = genResp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any],
           let name = table["MachineName"] as? String, !name.isEmpty {
            machineName = name
        }
        if let snResp = try? await callRPC(ip: targetIP, port: targetPort, sessionId: sid, method: "magicBox.getSerialNo"),
           let params = snResp["params"] as? [String: Any],
           let sn = params["sn"] as? String, !sn.isEmpty {
            resolvedSN = sn
        }

        return CloudSNSession(
            serialNo: resolvedSN,
            ip: targetIP,
            port: targetPort,
            username: username,
            password: password,
            sessionId: sid,
            machineName: machineName,
            mac: mac,
            subnetMask: subnetMask,
            gateway: gateway,
            connectionMode: connectionMode
        )
    }

    // MARK: - 1. Đồng bộ thời gian NTP & Mã vùng +7

    func fetchTimeAndNTP(s: CloudSNSession) async -> (time: String, ntpEnabled: Bool, server: String, port: Int, timeZone: Int) {
        var currentTime = "Không đọc được"
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "global.getCurrentTime") {
            if let params = resp["params"] as? [String: Any], let t = params["time"] as? String {
                currentTime = t
            } else if let t = resp["result"] as? String {
                currentTime = t
            }
        }
        var ntpEnabled = false
        var server = "pool.ntp.org"
        var port = 123
        var tz = 20
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "NTP"]),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            ntpEnabled = (table["Enable"] as? Bool) ?? false
            if let addr = table["Address"] as? String, !addr.isEmpty { server = addr }
            if let p = table["Port"] as? Int, p > 0 { port = p }
            if let z = table["TimeZone"] as? Int { tz = z }
        }
        return (currentTime, ntpEnabled, server, port, tz)
    }

    func syncTimeNTPPlus7(s: CloudSNSession, ntpServer: String = "pool.ntp.org") async throws {
        // Đặt mã vùng +7 (Locales TimeZone = 20 / NTP TimeZone = 12)
        _ = try? await callRPC(
            ip: s.ip, port: s.port, sessionId: s.sessionId,
            method: "configManager.setConfig",
            params: ["name": "Locales", "table": ["TimeZone": 20]]
        )
        try await setConfig(
            s: s,
            name: "NTP",
            table: [
                "Enable": true,
                "Address": ntpServer,
                "Port": 123,
                "UpdatePeriod": 60,
                "TimeZone": 20
            ]
        )
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = TimeZone(secondsFromGMT: 7 * 3600)
        _ = try await callRPC(
            ip: s.ip, port: s.port, sessionId: s.sessionId,
            method: "global.setCurrentTime",
            params: ["time": formatter.string(from: Date())]
        )
    }

    // MARK: - 2. Tự động bảo trì (AutoMaintain)

    func getAutoMaintain(s: CloudSNSession) async -> CloudSNAutoMaintain {
        var cfg = CloudSNAutoMaintain()
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "AutoMaintain"]),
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

    func setAutoMaintain(s: CloudSNSession, cfg: CloudSNAutoMaintain) async throws {
        var table: [String: Any] = [:]
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "AutoMaintain"]),
           let params = resp["params"] as? [String: Any],
           let existing = params["table"] as? [String: Any] {
            table = existing
        }
        table["AutoRebootEnable"] = cfg.enabled
        table["AutoRebootDay"] = cfg.enabled ? cfg.day : -1
        table["AutoRebootHour"] = cfg.hour
        table["AutoRebootMinute"] = cfg.minute
        try await setConfig(s: s, name: "AutoMaintain", table: table)
    }

    // MARK: - 3. Reboot

    func reboot(s: CloudSNSession) async throws {
        _ = try await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "magicBox.reboot")
    }

    // MARK: - 4. Change IP

    func changeIP(s: CloudSNSession, newIP: String, mask: String, gateway: String, dhcp: Bool) async throws {
        var table: [String: Any] = [:]
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "Network"]),
           let params = resp["params"] as? [String: Any],
           let existing = params["table"] as? [String: Any] {
            table = existing
        }
        var eth0 = (table["eth0"] as? [String: Any]) ?? [:]
        eth0["IPAddress"] = newIP
        eth0["SubnetMask"] = mask
        eth0["DefaultGateway"] = gateway
        eth0["DhcpEnable"] = dhcp
        table["eth0"] = eth0
        try await setConfig(s: s, name: "Network", table: table)
    }

    // MARK: - 5. Set DDNS (6 dòng + Enable)

    func getDDNSConfig(s: CloudSNSession) async throws -> CloudSNDDNSConfig {
        let resp = try await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "DDNS"])
        guard let params = resp["params"] as? [String: Any] else {
            return CloudSNDDNSConfig()
        }

        var item: [String: Any] = [:]
        if let list = params["table"] as? [[String: Any]], let first = list.first {
            item = first
        } else if let dict = params["table"] as? [String: Any] {
            item = dict
        }

        var cfg = CloudSNDDNSConfig()
        cfg.rawItem = item
        cfg.enabled = (item["Enable"] as? Bool) ?? false
        cfg.serverType = (item["Type"] as? String) ?? (item["Protocol"] as? String) ?? (item["ServerType"] as? String) ?? "DHDDNS"
        cfg.serverIP = (item["Address"] as? String) ?? (item["ServerIP"] as? String) ?? ""
        cfg.domainName = (item["HostName"] as? String) ?? (item["DomainName"] as? String) ?? ""
        cfg.username = (item["UserName"] as? String) ?? ""
        cfg.password = (item["Password"] as? String) ?? ""
        cfg.timeAlive = (item["AlivePeriod"] as? Int) ?? (item["KeepAlive"] as? Int) ?? 10
        return cfg
    }

    func saveDDNSConfig(s: CloudSNSession, cfg: CloudSNDDNSConfig) async throws {
        var item = cfg.rawItem
        item["Enable"] = cfg.enabled
        if item["Protocol"] != nil { item["Protocol"] = cfg.serverType }
        item["Type"] = cfg.serverType
        item["Address"] = cfg.serverIP
        item["HostName"] = cfg.domainName
        item["UserName"] = cfg.username
        item["Password"] = cfg.password
        item["AlivePeriod"] = cfg.timeAlive
        item["KeepAlive"] = cfg.timeAlive

        // Thử lưu dạng mảng [[String: Any]] chuẩn Dahua DDNS, nếu lỗi thử dạng object
        do {
            try await setConfig(s: s, name: "DDNS", table: [item])
        } catch {
            try await setConfig(s: s, name: "DDNS", table: item)
        }
    }

    // MARK: - 6. Connect (Đổi Port 37777 / HTTP / RTSP)

    func getPortConfig(s: CloudSNSession) async -> CloudSNPortConfig {
        var cfg = CloudSNPortConfig(tcpPort: 37777, httpPort: s.port, rtspPort: 554)
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "TServer"]),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any] {
            if let t = table["TCPPort"] as? Int, t > 0 { cfg.tcpPort = t }
            if let h = table["HttpPort"] as? Int, h > 0 { cfg.httpPort = h }
            if let r = table["RtspPort"] as? Int, r > 0 { cfg.rtspPort = r }
            return cfg
        }
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "Network"]),
           let params = resp["params"] as? [String: Any],
           let table = params["table"] as? [String: Any],
           let portTbl = table["Port"] as? [String: Any] {
            if let t = portTbl["TCPPort"] as? Int, t > 0 { cfg.tcpPort = t }
            if let h = portTbl["HttpPort"] as? Int, h > 0 { cfg.httpPort = h }
            if let r = portTbl["RtspPort"] as? Int, r > 0 { cfg.rtspPort = r }
        }
        return cfg
    }

    func savePortConfig(s: CloudSNSession, cfg: CloudSNPortConfig) async throws {
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "TServer"]),
           let params = resp["params"] as? [String: Any],
           var table = params["table"] as? [String: Any] {
            table["TCPPort"] = cfg.tcpPort
            table["HttpPort"] = cfg.httpPort
            table["RtspPort"] = cfg.rtspPort
            try await setConfig(s: s, name: "TServer", table: table)
            return
        }
        var table: [String: Any] = [:]
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "Network"]),
           let params = resp["params"] as? [String: Any],
           let existing = params["table"] as? [String: Any] {
            table = existing
        }
        var portTbl = (table["Port"] as? [String: Any]) ?? [:]
        portTbl["TCPPort"] = cfg.tcpPort
        portTbl["HttpPort"] = cfg.httpPort
        portTbl["RtspPort"] = cfg.rtspPort
        table["Port"] = portTbl
        try await setConfig(s: s, name: "Network", table: table)
    }

    // MARK: - 7. Overlay Channel Display

    func getOverlayConfig(s: CloudSNSession) async -> CloudSNOverlayConfig {
        var cfg = CloudSNOverlayConfig()
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "ChannelTitle", "options": ["channel": 0]]),
           let params = resp["params"] as? [String: Any],
           let list = params["table"] as? [[String: Any]],
           let first = list.first {
            cfg.channelName = (first["Name"] as? String) ?? "Camera 1"
            cfg.showChannelName = (first["EncodeBlend"] as? Bool) ?? true
        }
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "VideoWidget", "options": ["channel": 0]]),
           let params = resp["params"] as? [String: Any],
           let list = params["table"] as? [[String: Any]],
           let first = list.first,
           let timeTitle = first["TimeTitle"] as? [String: Any] {
            cfg.showTimeTitle = (timeTitle["EncodeBlend"] as? Bool) ?? true
        }
        return cfg
    }

    func saveOverlayConfig(s: CloudSNSession, cfg: CloudSNOverlayConfig) async throws {
        try await setConfig(
            s: s,
            name: "ChannelTitle",
            table: [["Name": cfg.channelName, "EncodeBlend": cfg.showChannelName]],
            options: ["channel": 0]
        )
        try await setConfig(
            s: s,
            name: "VideoWidget",
            table: [["TimeTitle": ["EncodeBlend": cfg.showTimeTitle]]],
            options: ["channel": 0]
        )
    }

    // MARK: - 8. WDR

    func getWDR(s: CloudSNSession) async -> Bool {
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "VideoInOptions", "options": ["channel": 0]]),
           let params = resp["params"] as? [String: Any],
           let list = params["table"] as? [[String: Any]],
           let first = list.first {
            if let wdr = first["WideDynamicRange"] as? [String: Any], let mode = wdr["Mode"] as? String {
                return mode.lowercased() == "open" || mode.lowercased() == "on"
            }
            if let bl = first["Backlight"] as? [String: Any], let mode = bl["Mode"] as? String {
                return mode.uppercased() == "WDR"
            }
        }
        return false
    }

    func setWDR(s: CloudSNSession, enabled: Bool) async throws {
        var row: [String: Any] = [:]
        if let resp = try? await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.getConfig", params: ["name": "VideoInOptions", "options": ["channel": 0]]),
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

        try await setConfig(s: s, name: "VideoInOptions", table: [row], options: ["channel": 0])
    }

    // MARK: - Helpers (RPC2 & DHIP LAN Lookup)

    private func rpc2Login(ip: String, port: Int, username: String, password: String) async throws -> String {
        guard let url = URL(string: "http://\(ip):\(port)/RPC2_Login") else {
            throw NSError(domain: "CloudSN", code: -1000, userInfo: [NSLocalizedDescriptionKey: "Địa chỉ hoặc cổng không hợp lệ."])
        }
        let step1: [String: Any] = [
            "method": "global.login",
            "params": ["userName": username, "password": "", "clientType": "Web3.0"],
            "id": nextId()
        ]
        let r1 = try await postJSON(url: url, body: step1)
        if let ok = r1["result"] as? Bool, ok, let sid = r1["session"] as? String {
            return sid
        }
        guard let params = r1["params"] as? [String: Any],
              let realm = params["realm"] as? String,
              let random = params["random"] as? String,
              let sid = r1["session"] as? String else {
            throw NSError(domain: "CloudSN", code: -3, userInfo: [NSLocalizedDescriptionKey: "Thiết bị không phản hồi RPC2."])
        }
        let enc = (params["encryption"] as? String) ?? "Default"
        let ha1 = md5Upper("\(username):\(realm):\(password)")
        let hashed = md5Upper("\(username):\(random):\(ha1)")
        let step2: [String: Any] = [
            "method": "global.login",
            "params": [
                "userName": username,
                "password": hashed,
                "clientType": "Web3.0",
                "authorityType": "Default",
                "passwordType": enc
            ],
            "id": nextId(),
            "session": sid
        ]
        let r2 = try await postJSON(url: url, body: step2)
        if let ok = r2["result"] as? Bool, ok {
            return (r2["session"] as? String) ?? sid
        }
        let err = r2["error"] as? [String: Any]
        throw NSError(domain: "CloudSN", code: -4, userInfo: [NSLocalizedDescriptionKey: (err?["message"] as? String) ?? "Sai tên đăng nhập hoặc mật khẩu."])
    }

    private func setConfig(s: CloudSNSession, name: String, table: Any, options: [String: Any]? = nil) async throws {
        var params: [String: Any] = ["name": name, "table": table]
        if let options { params["options"] = options }
        _ = try await callRPC(ip: s.ip, port: s.port, sessionId: s.sessionId, method: "configManager.setConfig", params: params)
    }

    private func callRPC(ip: String, port: Int, sessionId: String, method: String, params: [String: Any] = [:]) async throws -> [String: Any] {
        guard let url = URL(string: "http://\(ip):\(port)/RPC2") else {
            throw NSError(domain: "CloudSN", code: -1000, userInfo: [NSLocalizedDescriptionKey: "URL không hợp lệ."])
        }
        let body: [String: Any] = ["method": method, "params": params, "id": nextId(), "session": sessionId]
        let resp = try await postJSON(url: url, body: body)
        if let err = resp["error"] as? [String: Any] {
            let code = (err["code"] as? Int) ?? -1
            let msg = (err["message"] as? String) ?? "Lỗi thiết bị"
            throw NSError(domain: "CloudSN", code: code, userInfo: [NSLocalizedDescriptionKey: "\(msg) (\(code))"])
        }
        return resp
    }

    private func postJSON(url: URL, body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw NSError(domain: "CloudSN", code: -99, userInfo: [NSLocalizedDescriptionKey: "Phản hồi không hợp lệ."])
        }
        return json
    }

    private func md5Upper(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    private func findDeviceBySNInLAN(sn: String) async -> (ip: String, httpPort: Int, mac: String, subnetMask: String, gateway: String, serialNo: String)? {
        await Task.detached(priority: .userInitiated) {
            let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard sock >= 0 else { return nil }
            defer { close(sock) }

            var yes: Int32 = 1
            setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
            var tv = timeval(tv_sec: 0, tv_usec: 350_000)
            setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            let jsonDict: [String: Any] = ["method": "DHDiscover.search", "params": ["mac": "", "uni": 0]]
            guard let jsonData = try? JSONSerialization.data(withJSONObject: jsonDict, options: []) else { return nil }
            let jsonLen = UInt32(jsonData.count)
            var header = [UInt8](repeating: 0, count: 32)
            header[0] = 0x20
            header[4] = 0x44; header[5] = 0x48; header[6] = 0x49; header[7] = 0x50
            header[16] = UInt8(jsonLen & 0xFF); header[17] = UInt8((jsonLen >> 8) & 0xFF)
            header[18] = UInt8((jsonLen >> 16) & 0xFF); header[19] = UInt8((jsonLen >> 24) & 0xFF)
            header[24] = header[16]; header[25] = header[17]; header[26] = header[18]; header[27] = header[19]
            var packet = Data(header)
            packet.append(jsonData)

            for dest in ["239.255.255.251", "255.255.255.255"] {
                var addr = sockaddr_in()
                addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                addr.sin_family = sa_family_t(AF_INET)
                addr.sin_port = UInt16(37810).bigEndian
                if inet_pton(AF_INET, dest, &addr.sin_addr) == 1 {
                    _ = packet.withUnsafeBytes { raw in
                        withUnsafePointer(to: &addr) {
                            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                                sendto(sock, raw.baseAddress, packet.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                            }
                        }
                    }
                }
            }

            var buf = [UInt8](repeating: 0, count: 8192)
            let deadline = Date().addingTimeInterval(2.5)
            while Date() < deadline {
                var sAddr = sockaddr_in()
                var sLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let rec = withUnsafeMutablePointer(to: &sAddr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(sock, &buf, buf.count, 0, $0, &sLen)
                    }
                }
                if rec > 32 {
                    let data = Data(buf[0..<rec])
                    if let first = data.firstIndex(of: 0x7B), let last = data.lastIndex(of: 0x7D),
                       let obj = try? JSONSerialization.jsonObject(with: data.subdata(in: first..<(last + 1))) as? [String: Any],
                       let params = obj["params"] as? [String: Any],
                       let dev = params["deviceInfo"] as? [String: Any],
                       let devSN = dev["SerialNo"] as? String,
                       devSN.caseInsensitiveCompare(sn) == .orderedSame {
                        let senderIP = String(cString: inet_ntoa(sAddr.sin_addr))
                        let ipv4 = dev["IPv4Address"] as? [String: Any]
                        let ip = ((ipv4?["IPAddress"] as? String) ?? senderIP).trimmingCharacters(in: .whitespacesAndNewlines)
                        let rawPort = (dev["HttpPort"] as? Int) ?? 80
                        let httpPort = rawPort > 0 ? rawPort : 80
                        let mac = (dev["mac"] as? String) ?? ""
                        let mask = (ipv4?["SubnetMask"] as? String) ?? "255.255.255.0"
                        let gw = (ipv4?["DefaultGateway"] as? String) ?? "192.168.1.1"
                        return (ip, httpPort, mac, mask, gw, devSN)
                    }
                }
            }
            return nil
        }.value
    }
}
