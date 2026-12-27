import Foundation
import CryptoKit

struct DDNSFormConfig {
    var enabled: Bool = false
    var serverType: String = "DHDDNS"
    var serverIP: String = "www.dahuaddns.com"
    var domainName: String = ""
    var user: String = ""
    var password: String = ""
    var timeAlive: String = "10"

    // Lưu dấu vết key thực tế của thiết bị (từ DahuaCgiClient)
    var rawCgiText: String = ""
    var rawRpcItem: [String: Any] = [:]
}

final class DDNSConfigService {
    static let shared = DDNSConfigService()

    private var reqCounter: Int = 1

    private init() {}

    private func nextId() -> Int {
        reqCounter += 1
        return reqCounter
    }

    // MARK: - Đọc thông tin DDNS (CGI trước, fallback RPC2)

    func fetchDDNS(ip: String, port: Int, username: String, password: String) async throws -> (config: DDNSFormConfig, method: String) {
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        let safePort = port > 0 ? port : 80
        guard !cleanIP.isEmpty else {
            throw NSError(domain: "DDNS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Vui lòng nhập địa chỉ IP thiết bị."])
        }

        // PP1: HTTP CGI (/cgi-bin/configManager.cgi?action=getConfig&name=DDNS)
        if let cgiText = try? await executeCGI(
            urlString: "http://\(cleanIP):\(safePort)/cgi-bin/configManager.cgi?action=getConfig&name=DDNS",
            username: username,
            password: password
        ), cgiText.contains("table.DDNS") {
            let parsed = parseCGIDDNS(cgiText)
            return (parsed, "HTTP CGI")
        }

        // PP2: HTTP RPC2 (configManager.getConfig name=DDNS)
        let sid = try await rpc2Login(ip: cleanIP, port: safePort, username: username, password: password)
        do {
            let resp = try await callRPC(ip: cleanIP, port: safePort, sessionId: sid, method: "configManager.getConfig", params: ["name": "DDNS"])
            await rpc2Logout(ip: cleanIP, port: safePort, sessionId: sid)
            let parsed = parseRPCDDNS(resp)
            return (parsed, "HTTP RPC2")
        } catch {
            await rpc2Logout(ip: cleanIP, port: safePort, sessionId: sid)
            throw error
        }
    }

    // MARK: - Lưu thông tin DDNS (6 dòng + Check Enable)

    func saveDDNS(ip: String, port: Int, username: String, password: String, config: DDNSFormConfig) async throws -> String {
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        let safePort = port > 0 ? port : 80
        guard !cleanIP.isEmpty else {
            throw NSError(domain: "DDNS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Vui lòng nhập địa chỉ IP thiết bị."])
        }

        // PP1: HTTP CGI
        let enStr = config.enabled ? "true" : "false"
        let encType = urlEncode(config.serverType)
        let encServer = urlEncode(config.serverIP)
        let encDomain = urlEncode(config.domainName)
        let encUser = urlEncode(config.user)
        let encPass = urlEncode(config.password)
        let timeVal = Int(config.timeAlive.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 10

        let userKey = config.rawCgiText.contains("table.DDNS[0].UserName") ? "UserName" : "User"
        let passKey = config.rawCgiText.contains("table.DDNS[0].Password") ? "Password" : "Pass"
        let typeKey = config.rawCgiText.contains("table.DDNS[0].Protocol") ? "Protocol" : "Type"
        let timeKey = config.rawCgiText.contains("table.DDNS[0].AlivePeriod") ? "AlivePeriod" : "KeepAlive"

        let cgiURL = "http://\(cleanIP):\(safePort)/cgi-bin/configManager.cgi?action=setConfig"
            + "&DDNS[0].Enable=\(enStr)"
            + "&DDNS[0].\(typeKey)=\(encType)"
            + "&DDNS[0].Address=\(encServer)"
            + "&DDNS[0].HostName=\(encDomain)"
            + "&DDNS[0].\(userKey)=\(encUser)"
            + "&DDNS[0].\(passKey)=\(encPass)"
            + "&DDNS[0].\(timeKey)=\(timeVal)"

        if let resText = try? await executeCGI(urlString: cgiURL, username: username, password: password),
           resText.lowercased().contains("ok") {
            return "Đã lưu DDNS thành công (HTTP CGI)."
        }

        // PP2: HTTP RPC2
        let sid = try await rpc2Login(ip: cleanIP, port: safePort, username: username, password: password)
        do {
            var item = config.rawRpcItem
            item["Enable"] = config.enabled
            if item["Protocol"] != nil { item["Protocol"] = config.serverType }
            item["Type"] = config.serverType
            item["Address"] = config.serverIP
            item["HostName"] = config.domainName
            item["UserName"] = config.user
            item["Password"] = config.password
            item["KeepAlive"] = timeVal
            item["AlivePeriod"] = timeVal

            do {
                _ = try await callRPC(ip: cleanIP, port: safePort, sessionId: sid, method: "configManager.setConfig", params: ["name": "DDNS", "table": [item]])
            } catch {
                _ = try await callRPC(ip: cleanIP, port: safePort, sessionId: sid, method: "configManager.setConfig", params: ["name": "DDNS", "table": item])
            }
            await rpc2Logout(ip: cleanIP, port: safePort, sessionId: sid)
            return "Đã lưu DDNS thành công (HTTP RPC2)."
        } catch {
            await rpc2Logout(ip: cleanIP, port: safePort, sessionId: sid)
            throw error
        }
    }

    // MARK: - Parsers

    private func parseCGIDDNS(_ text: String) -> DDNSFormConfig {
        var map: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let k = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let v = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            map[k] = v
        }

        var cfg = DDNSFormConfig()
        cfg.rawCgiText = text
        cfg.enabled = (map["table.DDNS[0].Enable"]?.lowercased() == "true")
        cfg.serverType = map["table.DDNS[0].Type"] ?? map["table.DDNS[0].Protocol"] ?? map["table.DDNS[0].ServerType"] ?? "DHDDNS"
        cfg.serverIP = map["table.DDNS[0].Address"] ?? map["table.DDNS[0].ServerIP"] ?? ""
        cfg.domainName = map["table.DDNS[0].HostName"] ?? map["table.DDNS[0].DomainName"] ?? ""
        cfg.user = map["table.DDNS[0].UserName"] ?? map["table.DDNS[0].User"] ?? ""
        cfg.password = map["table.DDNS[0].Password"] ?? map["table.DDNS[0].Pass"] ?? ""
        cfg.timeAlive = map["table.DDNS[0].KeepAlive"] ?? map["table.DDNS[0].AlivePeriod"] ?? "10"
        return cfg
    }

    private func parseRPCDDNS(_ resp: [String: Any]) -> DDNSFormConfig {
        var cfg = DDNSFormConfig()
        guard let params = resp["params"] as? [String: Any] else { return cfg }
        var item: [String: Any] = [:]
        if let list = params["table"] as? [[String: Any]], let first = list.first {
            item = first
        } else if let dict = params["table"] as? [String: Any] {
            item = dict
        }
        cfg.rawRpcItem = item
        cfg.enabled = (item["Enable"] as? Bool) ?? false
        cfg.serverType = (item["Type"] as? String) ?? (item["Protocol"] as? String) ?? (item["ServerType"] as? String) ?? "DHDDNS"
        cfg.serverIP = (item["Address"] as? String) ?? (item["ServerIP"] as? String) ?? ""
        cfg.domainName = (item["HostName"] as? String) ?? (item["DomainName"] as? String) ?? ""
        cfg.user = (item["UserName"] as? String) ?? (item["User"] as? String) ?? ""
        cfg.password = (item["Password"] as? String) ?? (item["Pass"] as? String) ?? ""
        if let t = item["KeepAlive"] as? Int {
            cfg.timeAlive = "\(t)"
        } else if let t = item["AlivePeriod"] as? Int {
            cfg.timeAlive = "\(t)"
        }
        return cfg
    }

    // MARK: - HTTP CGI & RPC2 Helpers

    private func urlEncode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
    }

    private func executeCGI(urlString: String, username: String, password: String) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "DDNS", code: -1000, userInfo: [NSLocalizedDescriptionKey: "URL không hợp lệ."])
        }
        let delegate = DDNSDigestDelegate(username: username, password: password)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "DDNS", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Lỗi HTTP \(http.statusCode)"])
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func rpc2Login(ip: String, port: Int, username: String, password: String) async throws -> String {
        guard let url = URL(string: "http://\(ip):\(port)/RPC2_Login") else {
            throw NSError(domain: "DDNS", code: -1000, userInfo: [NSLocalizedDescriptionKey: "URL không hợp lệ."])
        }
        let step1: [String: Any] = ["method": "global.login", "params": ["userName": username, "password": "", "clientType": "Web3.0"], "id": nextId()]
        let r1 = try await postJSON(url: url, body: step1)
        if let ok = r1["result"] as? Bool, ok, let sid = r1["session"] as? String { return sid }
        guard let params = r1["params"] as? [String: Any],
              let realm = params["realm"] as? String,
              let random = params["random"] as? String,
              let sid = r1["session"] as? String else {
            throw NSError(domain: "DDNS", code: -3, userInfo: [NSLocalizedDescriptionKey: "Thiết bị không phản hồi RPC2."])
        }
        let enc = (params["encryption"] as? String) ?? "Default"
        let ha1 = md5Upper("\(username):\(realm):\(password)")
        let hashed = md5Upper("\(username):\(random):\(ha1)")
        let step2: [String: Any] = [
            "method": "global.login",
            "params": ["userName": username, "password": hashed, "clientType": "Web3.0", "authorityType": "Default", "passwordType": enc],
            "id": nextId(),
            "session": sid
        ]
        let r2 = try await postJSON(url: url, body: step2)
        if let ok = r2["result"] as? Bool, ok { return (r2["session"] as? String) ?? sid }
        let err = r2["error"] as? [String: Any]
        throw NSError(domain: "DDNS", code: -4, userInfo: [NSLocalizedDescriptionKey: (err?["message"] as? String) ?? "Sai tài khoản hoặc mật khẩu."])
    }

    private func rpc2Logout(ip: String, port: Int, sessionId: String) async {
        guard let url = URL(string: "http://\(ip):\(port)/RPC2") else { return }
        _ = try? await postJSON(url: url, body: ["method": "global.logout", "params": NSNull(), "id": nextId(), "session": sessionId])
    }

    private func callRPC(ip: String, port: Int, sessionId: String, method: String, params: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: "http://\(ip):\(port)/RPC2") else {
            throw NSError(domain: "DDNS", code: -1000, userInfo: [NSLocalizedDescriptionKey: "URL không hợp lệ."])
        }
        let resp = try await postJSON(url: url, body: ["method": method, "params": params, "id": nextId(), "session": sessionId])
        if let err = resp["error"] as? [String: Any] {
            let msg = (err["message"] as? String) ?? "Lỗi thiết bị"
            throw NSError(domain: "DDNS", code: (err["code"] as? Int) ?? -1, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        return resp
    }

    private func postJSON(url: URL, body: [String: Any]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        req.timeoutInterval = 6.0
        let (data, _) = try await sessionData(req: req)
        guard let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw NSError(domain: "DDNS", code: -99, userInfo: [NSLocalizedDescriptionKey: "Phản hồi không hợp lệ."])
        }
        return json
    }

    private func sessionData(req: URLRequest) async throws -> (Data, URLResponse) {
        try await URLSession.shared.data(for: req)
    }

    private func md5Upper(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }
}

private final class DDNSDigestDelegate: NSObject, URLSessionTaskDelegate {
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
        completionHandler(.useCredential, URLCredential(user: username, password: password, persistence: .forSession))
    }
}
