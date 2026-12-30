import Foundation
import Darwin
import CryptoKit

@MainActor
final class DHDiscoverService: ObservableObject {
    @Published var devices: [LANDevice] = []
    @Published var isScanning: Bool = false
    @Published var hasFinishedInitialScan: Bool = false
    @Published var currentSubnetInfo: LocalNetworkInfo = NetworkInterfaceHelper.currentWiFiInfo()

    private var scanTask: Task<Void, Never>?
    private let dhipPort: UInt16 = 37810

    func startScan() {
        stopScan()
        currentSubnetInfo = NetworkInterfaceHelper.currentWiFiInfo()
        isScanning = true
        devices = []

        let subnet = currentSubnetInfo
        scanTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            await self.performTwoRoundSweep(subnet: subnet)
            await MainActor.run {
                self.isScanning = false
                self.hasFinishedInitialScan = true
                self.recomputeConflicts()
            }
        }
    }

    func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    nonisolated private func performTwoRoundSweep(subnet: LocalNetworkInfo) async {
        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return }
        defer { close(sock) }

        var yes: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEPORT, &yes, socklen_t(MemoryLayout<Int32>.size))

        var timeout = timeval(tv_sec: 0, tv_usec: 150_000)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = dhipPort.bigEndian
        bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian

        let bindResult = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindResult != 0 {
            // Fallback ephemeral port nếu port 37810 đang bị chiếm
            bindAddr.sin_port = 0
            _ = withUnsafePointer(to: &bindAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let searchPacket = Self.buildDhipSearchPacket()

        // Receiver loop song song trong lúc gửi 2 đợt
        let receiveTask = Task.detached(priority: .userInitiated) { [weak self] in
            var buffer = [UInt8](repeating: 0, count: 8192)
            let deadline = Date().addingTimeInterval(6.0)
            while Date() < deadline && !Task.isCancelled {
                var senderAddr = sockaddr_in()
                var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let received = withUnsafeMutablePointer(to: &senderAddr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { addrPtr in
                        recvfrom(sock, &buffer, buffer.count, 0, addrPtr, &addrLen)
                    }
                }
                if received > 32 {
                    let data = Data(buffer[0..<received])
                    let senderIp = String(cString: inet_ntoa(senderAddr.sin_addr))
                    if let parsed = Self.parseDevice(data: data, senderIp: senderIp, localSubnet: subnet) {
                        await MainActor.run {
                            self?.upsertDevice(parsed)
                        }
                    }
                }
            }
        }

        // Đợt 1: Broadcast + Unicast 2.5ms giãn cách
        Self.sendUDP(packet: searchPacket, to: "255.255.255.255", port: dhipPort, sock: sock)
        Self.sendUDP(packet: searchPacket, to: subnet.broadcastAddress, port: dhipPort, sock: sock)

        for host in 1...254 {
            if Task.isCancelled { break }
            Self.sendUDP(packet: searchPacket, to: "\(subnet.prefix).\(host)", port: dhipPort, sock: sock)
            usleep(2500)
        }

        // Nghỉ 1.8s giữa 2 đợt để router/Wi-Fi xả hàng đợi
        try? await Task.sleep(nanoseconds: 1_800_000_000)

        // Đợt 2: Quét lại để bắt trọn các camera phản hồi chậm
        if !Task.isCancelled {
            Self.sendUDP(packet: searchPacket, to: "255.255.255.255", port: dhipPort, sock: sock)
            for host in 1...254 {
                if Task.isCancelled { break }
                Self.sendUDP(packet: searchPacket, to: "\(subnet.prefix).\(host)", port: dhipPort, sock: sock)
                usleep(2500)
            }
        }

        try? await Task.sleep(nanoseconds: 900_000_000)
        receiveTask.cancel()
    }

    @MainActor
    private func upsertDevice(_ device: LANDevice) {
        if let idx = devices.firstIndex(where: { $0.ip == device.ip && $0.serialNo == device.serialNo }) {
            devices[idx] = device
        } else if let idxByIp = devices.firstIndex(where: { $0.ip == device.ip }) {
            // Trùng IP nhưng khác SerialNo -> giữ cả 2 hoặc đánh dấu xung đột IP
            devices.append(device)
            devices[idxByIp].ipConflict = true
        } else {
            devices.append(device)
        }
        recomputeConflicts()
    }

    @MainActor
    private func recomputeConflicts() {
        var ipCounts: [String: Int] = [:]
        for dev in devices {
            ipCounts[dev.ip, default: 0] += 1
        }
        for i in devices.indices {
            devices[i].ipConflict = (ipCounts[devices[i].ip] ?? 0) > 1
        }
    }

    // MARK: - UDP DHDiscover Commands (Init & Modify IP không cần cùng subnet)

    static func initDeviceAccount(device: LANDevice, password: String) async -> (Bool, String?) {
        await Task.detached(priority: .userInitiated) {
            let payload: [String: Any] = [
                "method": "DHDiscover.initDevAccount",
                "params": [
                    "mac": device.mac,
                    "userName": "admin",
                    "pwd": password,
                    "pwdResetWay": 0
                ]
            ]
            return sendDhipCommandAndWaitReply(payload: payload, targetIP: device.ip, timeoutSec: 4.0)
        }.value
    }

    static func modifyDeviceIP(
        device: LANDevice,
        password: String,
        newIP: String,
        subnetMask: String,
        gateway: String,
        dhcp: Bool
    ) async -> (Bool, String?) {
        await Task.detached(priority: .userInitiated) {
            let ipv4: [String: Any] = [
                "IPAddress": newIP,
                "SubnetMask": subnetMask,
                "DefaultGateway": gateway,
                "DhcpEnable": dhcp
            ]

            // PP1: DHDiscover.setConfig (2 bước challenge-response + Multicast 239.255.255.251)
            let setCfgRes = sendSetConfigTwoStep(
                mac: device.mac,
                targetIP: device.ip,
                username: "admin",
                password: password,
                deviceConfig: ["IPv4Address": ipv4]
            )
            if setCfgRes.0 { return (true, "PP1: DHDiscover.setConfig") }

            // PP2: DHDiscover.ipModify
            let payload1: [String: Any] = [
                "method": "DHDiscover.ipModify",
                "params": [
                    "mac": device.mac,
                    "userName": "admin",
                    "password": password,
                    "IPv4Address": ipv4
                ]
            ]
            let res1 = sendDhipCommandAndWaitReply(payload: payload1, targetIP: device.ip, timeoutSec: 1.8)
            if res1.0 { return (true, "PP2: DHDiscover.ipModify") }

            // PP3: DHDiscover.modifyIP với key "pwd"
            let payload2: [String: Any] = [
                "method": "DHDiscover.modifyIP",
                "params": [
                    "mac": device.mac,
                    "userName": "admin",
                    "pwd": password,
                    "IPv4Address": ipv4
                ]
            ]
            let res2 = sendDhipCommandAndWaitReply(payload: payload2, targetIP: device.ip, timeoutSec: 1.8)
            if res2.0 { return (true, "PP3: DHDiscover.modifyIP") }

            if let m0 = setCfgRes.1, !m0.contains("Hết thời gian") { return setCfgRes }
            if let m1 = res1.1, !m1.contains("Hết thời gian") { return res1 }
            return res2
        }.value
    }

    static func modifyDevicePortViaDHIP(
        device: LANDevice,
        password: String,
        tcpPort: Int,
        httpPort: Int,
        rtspPort: Int
    ) async -> (Bool, String?) {
        await Task.detached(priority: .userInitiated) {
            let cfg: [String: Any] = [
                "Port": tcpPort,
                "HttpPort": httpPort,
                "RtspPort": rtspPort
            ]
            return sendSetConfigTwoStep(
                mac: device.mac,
                targetIP: device.ip,
                username: "admin",
                password: password,
                deviceConfig: cfg
            )
        }.value
    }

    nonisolated private static func sendSetConfigTwoStep(
        mac: String,
        targetIP: String,
        username: String,
        password: String,
        deviceConfig: [String: Any]
    ) -> (Bool, String?) {
        let step1Payload: [String: Any] = [
            "method": "DHDiscover.setConfig",
            "params": [
                "mac": mac,
                "userName": username,
                "password": "",
                "deviceConfig": deviceConfig
            ]
        ]
        guard let step1Json = sendDhipRawAndWaitJson(payload: step1Payload, targetIP: targetIP, timeoutSec: 2.0) else {
            return (false, "Hết thời gian chờ phản hồi từ thiết bị.")
        }
        if let result = step1Json["result"] as? Bool, result {
            return (true, nil)
        }
        guard let params = step1Json["params"] as? [String: Any],
              let realm = params["realm"] as? String,
              let random = params["random"] as? String else {
            let errObj = step1Json["error"] as? [String: Any]
            let msg = (errObj?["message"] as? String) ?? "Thiết bị từ chối DHDiscover.setConfig."
            return (false, msg)
        }
        let authorityType = (params["encryption"] as? String) ?? (params["authorityType"] as? String) ?? "Default"
        let hashedPassword: String
        switch authorityType.lowercased() {
        case "basic":
            hashedPassword = password
        case "olddigest":
            hashedPassword = md5Upper("\(username):\(realm):\(password)")
        default:
            let ha1 = md5Upper("\(username):\(realm):\(password)")
            hashedPassword = md5Upper("\(username):\(random):\(ha1)")
        }

        let step2Payload: [String: Any] = [
            "method": "DHDiscover.setConfig",
            "params": [
                "mac": mac,
                "userName": username,
                "password": hashedPassword,
                "authorityType": authorityType,
                "deviceConfig": deviceConfig
            ]
        ]
        return sendDhipCommandAndWaitReply(payload: step2Payload, targetIP: targetIP, timeoutSec: 2.2)
    }

    nonisolated private static func md5Upper(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    /// Gửi DHIP search tới 1 IP cụ thể để lấy thông số Tên, SN, MAC, Hãng
    nonisolated static func probeSingleDevice(ip: String, timeoutSec: Double = 1.6) -> LANDevice? {
        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return nil }
        defer { close(sock) }

        var yes: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEPORT, &yes, socklen_t(MemoryLayout<Int32>.size))
        var tv = timeval(tv_sec: 0, tv_usec: 350_000)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = UInt16(37810).bigEndian
        bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian
        let bindRes = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                bind(sock, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindRes != 0 {
            bindAddr.sin_port = 0
            _ = withUnsafePointer(to: &bindAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                    bind(sock, ptr, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let packet = buildDhipSearchPacket()
        sendUDP(packet: packet, to: ip, port: 37810, sock: sock)
        sendUDP(packet: packet, to: "255.255.255.255", port: 37810, sock: sock)
        sendUDP(packet: packet, to: "239.255.255.251", port: 37810, sock: sock)
        usleep(90_000)
        sendUDP(packet: packet, to: ip, port: 37810, sock: sock)

        let localInfo = NetworkInterfaceHelper.currentWiFiInfo()
        var buffer = [UInt8](repeating: 0, count: 8192)
        let deadline = Date().addingTimeInterval(timeoutSec)
        while Date() < deadline {
            var senderAddr = sockaddr_in()
            var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let received = withUnsafeMutablePointer(to: &senderAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { addrPtr in
                    recvfrom(sock, &buffer, buffer.count, 0, addrPtr, &addrLen)
                }
            }
            if received > 32 {
                let data = Data(buffer[0..<received])
                let senderIp = String(cString: inet_ntoa(senderAddr.sin_addr))
                if let dev = parseDevice(data: data, senderIp: senderIp, localSubnet: localInfo),
                   dev.ip == ip || senderIp == ip {
                    return dev
                }
            }
        }
        return nil
    }

    /// Kiểm tra xác nhận thiết bị đã chuyển sang expectedIP chưa
    nonisolated static func verifyDeviceIP(mac: String, expectedIP: String) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            if let dev = probeSingleDevice(ip: expectedIP, timeoutSec: 1.8) {
                if mac.isEmpty || dev.mac.isEmpty {
                    return dev.ip == expectedIP
                }
                return dev.ip == expectedIP && dev.mac.caseInsensitiveCompare(mac) == .orderedSame
            }
            return false
        }.value
    }

    nonisolated private static func sendDhipCommandAndWaitReply(
        payload: [String: Any],
        targetIP: String,
        timeoutSec: Double
    ) -> (Bool, String?) {
        guard let json = sendDhipRawAndWaitJson(payload: payload, targetIP: targetIP, timeoutSec: timeoutSec) else {
            return (false, "Hết thời gian chờ phản hồi từ thiết bị.")
        }
        if let result = json["result"] as? Bool {
            if result {
                return (true, nil)
            }
            let errObj = json["error"] as? [String: Any]
            let msg = (errObj?["message"] as? String) ?? "Thiết bị từ chối yêu cầu."
            return (false, msg)
        }
        return (false, "Phản hồi DHIP không hợp lệ.")
    }

    nonisolated private static func sendDhipRawAndWaitJson(
        payload: [String: Any],
        targetIP: String,
        timeoutSec: Double
    ) -> [String: Any]? {
        let packet = buildDhipPacket(jsonDict: payload)
        guard !packet.isEmpty else { return nil }

        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else { return nil }
        defer { close(sock) }

        var yes: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(sock, SOL_SOCKET, SO_REUSEPORT, &yes, socklen_t(MemoryLayout<Int32>.size))
        var timeout = timeval(tv_sec: 0, tv_usec: 350_000)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = UInt16(37810).bigEndian
        bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian
        let bindRes = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindRes != 0 {
            bindAddr.sin_port = 0
            _ = withUnsafePointer(to: &bindAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let localSubnet = NetworkInterfaceHelper.currentWiFiInfo()
        sendUDP(packet: packet, to: targetIP, port: 37810, sock: sock)
        sendUDP(packet: packet, to: "239.255.255.251", port: 37810, sock: sock)
        sendUDP(packet: packet, to: "255.255.255.255", port: 37810, sock: sock)
        if localSubnet.broadcastAddress != "255.255.255.255" {
            sendUDP(packet: packet, to: localSubnet.broadcastAddress, port: 37810, sock: sock)
        }

        var buffer = [UInt8](repeating: 0, count: 4096)
        let deadline = Date().addingTimeInterval(timeoutSec)
        while Date() < deadline {
            var senderAddr = sockaddr_in()
            var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let received = withUnsafeMutablePointer(to: &senderAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { addrPtr in
                    recvfrom(sock, &buffer, buffer.count, 0, addrPtr, &addrLen)
                }
            }
            if received > 32 {
                let data = Data(buffer[0..<received])
                if let json = parseJsonFromDhip(data: data),
                   json["result"] != nil || json["params"] != nil {
                    return json
                }
            }
        }
        return nil
    }

    // MARK: - Packet Builders & Parsers

    nonisolated static func buildDhipSearchPacket() -> Data {
        let jsonDict: [String: Any] = [
            "method": "DHDiscover.search",
            "params": ["mac": "", "uni": 0]
        ]
        return buildDhipPacket(jsonDict: jsonDict)
    }

    nonisolated static func buildDhipPacket(jsonDict: [String: Any]) -> Data {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: jsonDict, options: []) else {
            return Data()
        }
        let jsonLen = UInt32(jsonData.count)
        var header = [UInt8](repeating: 0, count: 32)
        header[0] = 0x20
        header[4] = 0x44; header[5] = 0x48; header[6] = 0x49; header[7] = 0x50 // DHIP
        header[16] = UInt8(jsonLen & 0xFF)
        header[17] = UInt8((jsonLen >> 8) & 0xFF)
        header[18] = UInt8((jsonLen >> 16) & 0xFF)
        header[19] = UInt8((jsonLen >> 24) & 0xFF)
        header[24] = header[16]
        header[25] = header[17]
        header[26] = header[18]
        header[27] = header[19]

        var data = Data(header)
        data.append(jsonData)
        return data
    }

    nonisolated static func parseJsonFromDhip(data: Data) -> [String: Any]? {
        guard data.count > 32,
              data.subdata(in: 4..<8) == Data([0x44, 0x48, 0x49, 0x50]) else {
            return nil
        }
        guard let firstBrace = data.firstIndex(of: 0x7B),
              let lastBrace = data.lastIndex(of: 0x7D),
              lastBrace >= firstBrace else {
            return nil
        }
        let slice = data.subdata(in: firstBrace..<(lastBrace + 1))
        return (try? JSONSerialization.jsonObject(with: slice, options: [])) as? [String: Any]
    }

    nonisolated static func parseDevice(data: Data, senderIp: String, localSubnet: LocalNetworkInfo) -> LANDevice? {
        guard let obj = parseJsonFromDhip(data: data),
              let params = obj["params"] as? [String: Any],
              let dev = params["deviceInfo"] as? [String: Any] else {
            return nil
        }

        let serialNo = (dev["SerialNo"] as? String) ?? "SN-\(senderIp)"
        let mac = (dev["mac"] as? String) ?? (obj["mac"] as? String) ?? ""
        let machineName = (dev["MachineName"] as? String) ?? ""
        let deviceType = (dev["DeviceType"] as? String) ?? machineName
        let deviceClass = (dev["DeviceClass"] as? String) ?? "IPC"
        let vendor = (dev["Vendor"] as? String) ?? ""
        let version = (dev["Version"] as? String) ?? ""
        let httpPort = (dev["HttpPort"] as? Int) ?? 80
        let tcpPort = (dev["Port"] as? Int) ?? 37777

        let initVal = (dev["Init"] as? Int) ?? 0
        // Fix bitmask Init chuẩn Dahua/Imou: > 1 hoặc bit 1 set (initVal & 2 != 0) là ĐÃ KÍCH HOẠT
        let isInit = (initVal > 1) || (initVal & 2 != 0)

        let ipv4Obj = dev["IPv4Address"] as? [String: Any]
        let ip = (ipv4Obj?["IPAddress"] as? String) ?? senderIp
        let subnetMask = (ipv4Obj?["SubnetMask"] as? String) ?? "255.255.255.0"
        let gateway = (ipv4Obj?["DefaultGateway"] as? String) ?? "\(localSubnet.prefix).1"
        let dhcp = (ipv4Obj?["DhcpEnable"] as? Bool) ?? false

        let lowerVendor = vendor.lowercased()
        let lowerModel = (deviceType + " " + machineName).lowercased()
        // Kiểm tra Imou trước để tránh nhận nhầm camera Imou sang Dahua
        let isExplicitDahua = lowerModel.contains("dh-ipc-") ||
                              lowerModel.contains("dh-hac-") ||
                              lowerModel.contains("ipc-hfw") ||
                              lowerModel.contains("ipc-hdw") ||
                              lowerModel.contains("hac-") ||
                              lowerModel.contains("xvr") ||
                              lowerModel.contains("nvr") ||
                              lowerModel.contains("dvr")
        let isImou = lowerVendor.contains("lechange") ||
                     lowerVendor.contains("imou") ||
                     lowerVendor == "lc" ||
                     lowerModel.contains("imou") ||
                     lowerModel.hasPrefix("ipc-a") ||
                     lowerModel.hasPrefix("ipc-c") ||
                     lowerModel.hasPrefix("ipc-f") ||
                     lowerModel.hasPrefix("ipc-s") ||
                     lowerModel.hasPrefix("ipc-k") ||
                     lowerModel.hasPrefix("ipc-t") ||
                     lowerModel.hasPrefix("ipc-d") ||
                     lowerModel.hasPrefix("ipc-g") ||
                     lowerModel.contains("ranger") ||
                     lowerModel.contains("cruiser") ||
                     lowerModel.contains("cue") ||
                     lowerModel.contains("bullet") ||
                     lowerModel.contains("turret") ||
                     lowerModel.contains("rex") ||
                     lowerModel.contains("cell") ||
                     lowerModel.contains("versa") ||
                     lowerModel.contains("knight") ||
                     lowerModel.contains("looc") ||
                     (!isExplicitDahua && (
                         lowerModel.contains("a22") || lowerModel.contains("a32") ||
                         lowerModel.contains("a42") || lowerModel.contains("a52") ||
                         lowerModel.contains("c22") || lowerModel.contains("c32") ||
                         lowerModel.contains("f22") || lowerModel.contains("f32") ||
                         lowerModel.contains("f42") || lowerModel.contains("f52") ||
                         lowerModel.contains("s21") || lowerModel.contains("s22") ||
                         lowerModel.contains("s31") || lowerModel.contains("s41") ||
                         lowerModel.contains("s51") || lowerModel.contains("s7") ||
                         lowerModel.contains("k7") || lowerModel.contains("gk2")
                     ))

        let sameSubnet = NetworkInterfaceHelper.isSameSubnet(
            ip1: ip,
            ip2: localSubnet.ipAddress,
            mask: localSubnet.subnetMask
        )

        return LANDevice(
            id: "\(ip)_\(serialNo)",
            brand: isImou ? .imou : .dahua,
            ip: ip,
            subnetMask: subnetMask,
            gateway: gateway,
            dhcpEnabled: dhcp,
            mac: mac,
            serialNo: serialNo,
            deviceType: deviceType,
            machineName: machineName,
            deviceClass: deviceClass,
            version: version,
            httpPort: httpPort,
            tcpPort: tcpPort,
            isInitialized: isInit,
            initVal: initVal,
            channelCount: 1,
            isSameSubnet: sameSubnet
        )
    }

    nonisolated private static func sendUDP(packet: Data, to ip: String, port: UInt16, sock: Int32) {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, ip, &addr.sin_addr)

        packet.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            _ = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { addrPtr in
                    sendto(sock, baseAddress, packet.count, 0, addrPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }
}
