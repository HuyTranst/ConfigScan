import Foundation
import Darwin
import Combine
import CryptoKit

/// Bộ quét & cấu hình LAN chuẩn giao thức DHIP (UDP 37810) cho Dahua & Imou.
final class DHIPScannerService: ObservableObject {
    static let shared = DHIPScannerService()

    @Published var discoveredDevices: [DiscoveredDevice] = []
    @Published var isScanning: Bool = false
    @Published var scanProgress: Double = 0.0
    @Published var scanStatusText: String = ""
    @Published var networkInfo: NetworkInterfaceInfo = NetworkToolsService.shared.getWiFiInterfaceInfo()

    private let dhipPort: UInt16 = 37810
    private var scanWorkItem: DispatchWorkItem?
    private var activeSocket: Int32 = -1
    private let devicesLock = NSLock()

    private init() {}

    // MARK: - Tạo gói tin DHIP

    func buildDhipSearchPacket(mac: String = "") -> Data {
        let jsonDict: [String: Any] = [
            "method": "DHDiscover.search",
            "params": ["mac": mac, "uni": 0]
        ]
        return wrapDhipPacket(jsonDict: jsonDict)
    }

    private func wrapDhipPacket(jsonDict: [String: Any]) -> Data {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: jsonDict, options: []) else {
            return Data()
        }
        let jsonLen = UInt32(jsonData.count)
        var header = [UInt8](repeating: 0, count: 32)
        header[0] = 0x20 // Header length = 32
        header[4] = 0x44; header[5] = 0x48; header[6] = 0x49; header[7] = 0x50 // "DHIP"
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

    // MARK: - Giải mã phản hồi client.notifyDevInfo

    func parseDevice(data: Data, senderIp: String) -> DiscoveredDevice? {
        guard data.count > 32, data.subdata(in: 4..<8) == Data([0x44, 0x48, 0x49, 0x50]) else {
            return nil
        }
        guard let firstBrace = data.firstIndex(of: 0x7B),
              let lastBrace = data.lastIndex(of: 0x7D),
              lastBrace >= firstBrace else {
            return nil
        }
        let slice = data.subdata(in: firstBrace..<(lastBrace + 1))
        guard let obj = try? JSONSerialization.jsonObject(with: slice, options: []) as? [String: Any],
              let params = obj["params"] as? [String: Any],
              let dev = params["deviceInfo"] as? [String: Any] else {
            return nil
        }

        let serialNo = (dev["SerialNo"] as? String) ?? "SN-\(senderIp)"
        let mac = (dev["mac"] as? String) ?? (obj["mac"] as? String) ?? ""
        let deviceClass = (dev["DeviceClass"] as? String) ?? "IPC"
        let deviceType = (dev["DeviceType"] as? String) ?? ""
        let machineName = (dev["MachineName"] as? String) ?? (deviceType.isEmpty ? "Camera" : deviceType)
        let vendor = (dev["Vendor"] as? String) ?? ""
        let version = (dev["Version"] as? String) ?? ""
        let rawTcpPort = (dev["Port"] as? Int) ?? Int((dev["Port"] as? String) ?? "") ?? 37777
        let tcpPort = rawTcpPort > 0 ? rawTcpPort : 37777
        let rawHttpPort = (dev["HttpPort"] as? Int) ?? Int((dev["HttpPort"] as? String) ?? "") ?? 80
        let httpPort = rawHttpPort > 0 ? rawHttpPort : 80

        // Bitmask Init: 0 hoặc 1 là chưa kích hoạt; > 1 hoặc bit 1 (initVal & 2 != 0) là ĐÃ KÍCH HOẠT
        let initVal = (dev["Init"] as? Int) ?? 0
        let isInit = (initVal > 1) || ((initVal & 2) != 0)

        let ipv4Obj = dev["IPv4Address"] as? [String: Any]
        let rawIp = ((ipv4Obj?["IPAddress"] as? String) ?? senderIp)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\0", with: "")
        let ip = rawIp.isEmpty ? senderIp.trimmingCharacters(in: .whitespacesAndNewlines) : rawIp
        let subnetMask = (ipv4Obj?["SubnetMask"] as? String) ?? "255.255.255.0"
        let gateway = (ipv4Obj?["DefaultGateway"] as? String) ?? ""
        let dhcpEnabled = (ipv4Obj?["DhcpEnable"] as? Bool) ?? false

        let lowerVendor = vendor.lowercased()
        let lowerMachine = machineName.lowercased()
        let lowerType = deviceType.lowercased()

        let isImou = lowerVendor.contains("lechange") ||
                     lowerVendor.contains("imou") ||
                     lowerVendor == "lc" ||
                     lowerMachine.hasPrefix("ipc-a") ||
                     lowerMachine.hasPrefix("ipc-c") ||
                     lowerMachine.hasPrefix("ipc-f") ||
                     lowerMachine.hasPrefix("ipc-s") ||
                     lowerType.hasPrefix("ipc-a") ||
                     lowerType.hasPrefix("ipc-c") ||
                     lowerMachine.contains("ranger") ||
                     lowerMachine.contains("cruiser") ||
                     lowerMachine.contains("cue") ||
                     lowerMachine.contains("bullet")

        let category = classifyCategory(deviceClass: deviceClass, deviceType: deviceType, machineName: machineName)

        return DiscoveredDevice(
            id: "\(ip)_\(serialNo)",
            brand: isImou ? .imou : .dahua,
            category: category,
            ip: ip,
            subnetMask: subnetMask,
            gateway: gateway,
            dhcpEnabled: dhcpEnabled,
            mac: mac,
            serialNo: serialNo,
            deviceType: deviceType,
            deviceClass: deviceClass,
            machineName: machineName,
            firmwareVersion: version,
            tcpPort: tcpPort,
            httpPort: httpPort,
            rtspPort: 554,
            initVal: initVal,
            isInitialized: isInit
        )
    }

    private func classifyCategory(deviceClass: String, deviceType: String, machineName: String) -> DeviceCategory {
        let cls = deviceClass.uppercased()
        let typ = deviceType.uppercased()
        if cls.contains("NVR") || typ.contains("NVR") { return .nvr }
        if cls.contains("XVR") || typ.contains("XVR") { return .xvr }
        if cls.contains("DVR") || typ.contains("DVR") { return .dvr }
        if cls.contains("PTZ") || cls.contains("SD") || typ.contains("-SD") { return .ptz }
        if cls.contains("VTO") || typ.contains("VTO") { return .vto }
        if cls.contains("VTH") || typ.contains("VTH") { return .vth }
        if cls.contains("ASI") || cls.contains("ASC") || cls.contains("ACCESS") { return .accessControl }
        if cls.contains("ARC") || cls.contains("ALARM") { return .alarmHub }
        if cls.contains("SWITCH") || typ.contains("PFS") { return .switchDevice }
        if cls.contains("IPC") || typ.contains("IPC") { return .ipc }
        return .ipc
    }

    // MARK: - Quét LAN (2-Round Sweep + Broadcast)

    func startScan(customStartIP: String? = nil, customEndIP: String? = nil) {
        stopScan()

        networkInfo = NetworkToolsService.shared.getWiFiInterfaceInfo()
        let prefix = networkInfo.subnetPrefix

        DispatchQueue.main.async {
            self.isScanning = true
            self.scanProgress = 0.05
            self.scanStatusText = "Đang quét mạng \(prefix).0/24..."
        }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.performTwoRoundScan(prefix: prefix, customStartIP: customStartIP, customEndIP: customEndIP)
        }
        scanWorkItem = workItem
        DispatchQueue.global(qos: .userInitiated).async(execute: workItem)
    }

    func stopScan() {
        scanWorkItem?.cancel()
        scanWorkItem = nil
        if activeSocket >= 0 {
            close(activeSocket)
            activeSocket = -1
        }
        DispatchQueue.main.async {
            self.isScanning = false
            self.scanProgress = 1.0
        }
    }

    private func performTwoRoundScan(prefix: String, customStartIP: String?, customEndIP: String?) {
        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else {
            DispatchQueue.main.async {
                self.isScanning = false
                self.scanStatusText = "Không thể mở socket UDP"
            }
            return
        }
        activeSocket = sock
        defer {
            close(sock)
            if activeSocket == sock { activeSocket = -1 }
            DispatchQueue.main.async {
                self.isScanning = false
                self.scanProgress = 1.0
                self.scanStatusText = "Tìm thấy \(self.discoveredDevices.count) thiết bị"
            }
        }

        var broadcastEnable: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &broadcastEnable, socklen_t(MemoryLayout<Int32>.size))
        var reuseAddr: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &reuseAddr, socklen_t(MemoryLayout<Int32>.size))

        var bindAddr = sockaddr_in()
        bindAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddr.sin_family = sa_family_t(AF_INET)
        bindAddr.sin_port = 0
        bindAddr.sin_addr.s_addr = INADDR_ANY.bigEndian

        let bindRes = withUnsafePointer(to: &bindAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(sock, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindRes == 0 else { return }

        // Non-blocking socket để đọc liên tục trong vòng lặp 6.0 giây
        let flags = fcntl(sock, F_GETFL, 0)
        _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

        let searchPacket = buildDhipSearchPacket()

        // Tạo danh sách IP cần quét
        var targetIPs: [String] = []
        if let startStr = customStartIP, let endStr = customEndIP {
            let startVal = NetworkToolsService.ipToUInt32(startStr)
            let endVal = NetworkToolsService.ipToUInt32(endStr)
            if startVal > 0 && endVal >= startVal && (endVal - startVal) <= 1024 {
                for val in startVal...endVal {
                    targetIPs.append(NetworkToolsService.uint32ToIP(val))
                }
            }
        }
        if targetIPs.isEmpty {
            for host in 1...254 {
                targetIPs.append("\(prefix).\(host)")
            }
        }

        // Luồng nhận phản hồi
        let stopFlag = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
        stopFlag.initialize(to: false)
        defer {
            stopFlag.pointee = true
            stopFlag.deallocate()
        }

        let recvQueue = DispatchQueue(label: "com.huytranst.dhip.recv", qos: .userInitiated)
        recvQueue.async { [weak self] in
            var buffer = [UInt8](repeating: 0, count: 8192)
            while !stopFlag.pointee {
                var senderAddr = sockaddr_in()
                var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let received = withUnsafeMutablePointer(to: &senderAddr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(sock, &buffer, buffer.count, 0, $0, &addrLen)
                    }
                }
                if received > 0 {
                    var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    withUnsafePointer(to: &senderAddr) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            _ = getnameinfo($0, addrLen, &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST)
                        }
                    }
                    let senderIp = String(cString: hostBuf)
                    let data = Data(bytes: buffer, count: received)
                    if let device = self?.parseDevice(data: data, senderIp: senderIp) {
                        self?.upsertDevice(device)
                    }
                } else {
                    usleep(10_000) // 10ms
                }
            }
        }

        // Đợt 1: Broadcast + Unicast giãn cách 2.5ms
        sendUDP(sock: sock, packet: searchPacket, ip: "255.255.255.255", port: dhipPort)
        for (idx, ip) in targetIPs.enumerated() {
            if scanWorkItem?.isCancelled == true { return }
            sendUDP(sock: sock, packet: searchPacket, ip: ip, port: dhipPort)
            usleep(2500) // 2.5ms tránh rớt gói Wi-Fi
            if idx % 25 == 0 {
                let p = 0.05 + 0.40 * (Double(idx) / Double(max(targetIPs.count, 1)))
                DispatchQueue.main.async { self.scanProgress = p }
            }
        }

        // Chờ 1.8 giây cho phản hồi đợt 1
        DispatchQueue.main.async {
            self.scanProgress = 0.50
            self.scanStatusText = "Đang thu thập phản hồi đợt 1..."
        }
        usleep(1_800_000)
        if scanWorkItem?.isCancelled == true { return }

        // Đợt 2: Quét lại để bắt trọn các camera phản hồi chậm
        DispatchQueue.main.async {
            self.scanProgress = 0.55
            self.scanStatusText = "Đang quét đợt 2..."
        }
        sendUDP(sock: sock, packet: searchPacket, ip: "255.255.255.255", port: dhipPort)
        for (idx, ip) in targetIPs.enumerated() {
            if scanWorkItem?.isCancelled == true { return }
            sendUDP(sock: sock, packet: searchPacket, ip: ip, port: dhipPort)
            usleep(2500)
            if idx % 25 == 0 {
                let p = 0.55 + 0.35 * (Double(idx) / Double(max(targetIPs.count, 1)))
                DispatchQueue.main.async { self.scanProgress = p }
            }
        }

        // Đợi thêm 1.5s cuối
        usleep(1_500_000)
    }

    private func sendUDP(sock: Int32, packet: Data, ip: String, port: UInt16) {
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return }

        _ = packet.withUnsafeBytes { rawBuf in
            withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(sock, rawBuf.baseAddress, packet.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }

    private func upsertDevice(_ device: DiscoveredDevice) {
        devicesLock.lock()
        defer { devicesLock.unlock() }

        DispatchQueue.main.async {
            if let idx = self.discoveredDevices.firstIndex(where: { $0.id == device.id }) {
                var updated = device
                updated.password = self.discoveredDevices[idx].password
                updated.username = self.discoveredDevices[idx].username
                updated.isAuthenticated = self.discoveredDevices[idx].isAuthenticated
                self.discoveredDevices[idx] = updated
            } else {
                self.discoveredDevices.append(device)
            }
            self.recomputeIpConflicts()
        }
    }

    private func recomputeIpConflicts() {
        var ipCounts: [String: Set<String>] = [:]
        for dev in discoveredDevices {
            ipCounts[dev.ip, default: []].insert(dev.mac.isEmpty ? dev.serialNo : dev.mac)
        }
        for i in discoveredDevices.indices {
            let uniqueDevicesOnIp = ipCounts[discoveredDevices[i].ip]?.count ?? 1
            discoveredDevices[i].isIpConflict = uniqueDevicesOnIp > 1
        }
    }

    // MARK: - DHIP Sửa IP & Kích hoạt qua UDP 37810

    /// Gửi lệnh sửa IP qua DHIP (hoạt động cả khi khác lớp mạng)
    func modifyIPViaDHIP(
        device: DiscoveredDevice,
        newIP: String,
        subnetMask: String,
        gateway: String,
        dhcp: Bool,
        username: String,
        password: String
    ) async -> Bool {
        let ipv4: [String: Any] = [
            "IPAddress": newIP,
            "SubnetMask": subnetMask,
            "DefaultGateway": gateway,
            "DhcpEnable": dhcp
        ]

        // Ưu tiên 1: DHDiscover.setConfig (giao thức 2 bước challenge-response chuẩn ConfigTool hãng)
        if await sendSetConfigTwoStep(
            mac: device.mac,
            targetIp: device.ip,
            username: username,
            password: password,
            ipv4: ipv4
        ) {
            return true
        }

        // Biến thể 2: DHDiscover.ipModify (chuẩn Dahua ConfigTool)
        let dict1: [String: Any] = [
            "method": "DHDiscover.ipModify",
            "params": [
                "mac": device.mac,
                "userName": username,
                "password": password,
                "IPv4Address": ipv4
            ]
        ]
        if await sendDhipCommandAndWaitAck(packet: wrapDhipPacket(jsonDict: dict1), targetIp: device.ip) {
            return true
        }

        // Biến thể 3: DHDiscover.modifyIP với key "pwd" (chuẩn firmware mới / Imou)
        let dict2: [String: Any] = [
            "method": "DHDiscover.modifyIP",
            "params": [
                "mac": device.mac,
                "userName": username,
                "pwd": password,
                "IPv4Address": ipv4
            ]
        ]
        return await sendDhipCommandAndWaitAck(packet: wrapDhipPacket(jsonDict: dict2), targetIp: device.ip)
    }

    /// Đổi Port thiết bị qua DHIP UDP 37810 (`DHDiscover.setConfig`)
    func modifyPortViaDHIP(
        device: DiscoveredDevice,
        tcpPort: Int,
        httpPort: Int,
        rtspPort: Int,
        username: String,
        password: String
    ) async -> Bool {
        await sendSetConfigTwoStep(
            mac: device.mac,
            targetIp: device.ip,
            username: username,
            password: password,
            deviceConfig: [
                "Port": tcpPort,
                "HttpPort": httpPort,
                "RtspPort": rtspPort
            ]
        )
    }

    private func sendSetConfigTwoStep(
        mac: String,
        targetIp: String,
        username: String,
        password: String,
        ipv4: [String: Any]
    ) async -> Bool {
        await sendSetConfigTwoStep(
            mac: mac,
            targetIp: targetIp,
            username: username,
            password: password,
            deviceConfig: ["IPv4Address": ipv4]
        )
    }

    private func sendSetConfigTwoStep(
        mac: String,
        targetIp: String,
        username: String,
        password: String,
        deviceConfig: [String: Any]
    ) async -> Bool {
        let step1: [String: Any] = [
            "method": "DHDiscover.setConfig",
            "params": [
                "mac": mac,
                "userName": username,
                "password": "",
                "deviceConfig": deviceConfig
            ]
        ]
        guard let step1Json = await sendDhipPacketAndWaitJson(packet: wrapDhipPacket(jsonDict: step1), targetIp: targetIp) else {
            return false
        }
        if let result = step1Json["result"] as? Bool, result {
            return true
        }
        guard let params = step1Json["params"] as? [String: Any],
              let realm = params["realm"] as? String,
              let random = params["random"] as? String else {
            return false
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

        let step2: [String: Any] = [
            "method": "DHDiscover.setConfig",
            "params": [
                "mac": mac,
                "userName": username,
                "password": hashedPassword,
                "authorityType": authorityType,
                "deviceConfig": deviceConfig
            ]
        ]
        return await sendDhipCommandAndWaitAck(packet: wrapDhipPacket(jsonDict: step2), targetIp: targetIp)
    }

    private func md5Upper(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    /// Kích hoạt thiết bị chưa khởi tạo qua DHIP
    func activateDeviceViaDHIP(
        device: DiscoveredDevice,
        newPassword: String,
        reservedEmail: String = "",
        reservedPhone: String = ""
    ) async -> Bool {
        var params: [String: Any] = [
            "mac": device.mac,
            "userName": "admin",
            "password": newPassword,
            "pwdResetWay": reservedEmail.isEmpty ? 0 : 1
        ]
        if !reservedEmail.isEmpty {
            params["email"] = reservedEmail
        }
        if !reservedPhone.isEmpty {
            params["phone"] = reservedPhone
        }
        let jsonDict: [String: Any] = [
            "method": "DHDiscover.initDevAccount",
            "params": params
        ]
        let packet = wrapDhipPacket(jsonDict: jsonDict)
        return await sendDhipCommandAndWaitAck(packet: packet, targetIp: device.ip)
    }

    private func sendDhipCommandAndWaitAck(packet: Data, targetIp: String) async -> Bool {
        guard let obj = await sendDhipPacketAndWaitJson(packet: packet, targetIp: targetIp),
              let result = obj["result"] as? Bool else {
            return false
        }
        return result
    }

    private func sendDhipPacketAndWaitJson(packet: Data, targetIp: String) async -> [String: Any]? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
                guard sock >= 0 else {
                    continuation.resume(returning: nil)
                    return
                }
                defer { close(sock) }

                var broadcast: Int32 = 1
                setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &broadcast, socklen_t(MemoryLayout<Int32>.size))
                var reuse: Int32 = 1
                setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
                setsockopt(sock, SOL_SOCKET, SO_REUSEPORT, &reuse, socklen_t(MemoryLayout<Int32>.size))

                var timeout = timeval(tv_sec: 0, tv_usec: 400_000)
                setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

                // Gửi cả unicast, multicast 239.255.255.251 và broadcast để hỗ trợ mọi firmware & khác subnet
                self.sendUDP(sock: sock, packet: packet, ip: targetIp, port: self.dhipPort)
                self.sendUDP(sock: sock, packet: packet, ip: "239.255.255.251", port: self.dhipPort)
                self.sendUDP(sock: sock, packet: packet, ip: "255.255.255.255", port: self.dhipPort)

                var buffer = [UInt8](repeating: 0, count: 4096)
                let deadline = CFAbsoluteTimeGetCurrent() + 2.2
                while CFAbsoluteTimeGetCurrent() < deadline {
                    var senderAddr = sockaddr_in()
                    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                    let received = withUnsafeMutablePointer(to: &senderAddr) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            recvfrom(sock, &buffer, buffer.count, 0, $0, &addrLen)
                        }
                    }
                    if received > 32 {
                        let data = Data(bytes: buffer, count: received)
                        if let firstBrace = data.firstIndex(of: 0x7B),
                           let lastBrace = data.lastIndex(of: 0x7D),
                           let obj = try? JSONSerialization.jsonObject(with: data.subdata(in: firstBrace..<(lastBrace + 1))) as? [String: Any],
                           obj["result"] != nil || obj["params"] != nil {
                            continuation.resume(returning: obj)
                            return
                        }
                    }
                }
                continuation.resume(returning: nil)
            }
        }
    }

    // MARK: - Probe 1 IP cụ thể & Xác minh đổi IP

    func upsertDiscoveredDevice(_ device: DiscoveredDevice) {
        upsertDevice(device)
    }

    /// Gửi DHDiscover.search trực tiếp tới 1 IP và chờ phản hồi client.notifyDevInfo
    func probeSingleIP(ip: String, timeoutMs: Int32 = 1200) async -> DiscoveredDevice? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
                guard sock >= 0 else {
                    continuation.resume(returning: nil)
                    return
                }
                defer { close(sock) }

                var broadcast: Int32 = 1
                setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &broadcast, socklen_t(MemoryLayout<Int32>.size))

                let flags = fcntl(sock, F_GETFL, 0)
                _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)

                let packet = self.buildDhipSearchPacket()
                self.sendUDP(sock: sock, packet: packet, ip: ip, port: self.dhipPort)

                let deadline = CFAbsoluteTimeGetCurrent() + Double(timeoutMs) / 1000.0
                var buffer = [UInt8](repeating: 0, count: 8192)

                while CFAbsoluteTimeGetCurrent() < deadline {
                    var senderAddr = sockaddr_in()
                    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                    let received = withUnsafeMutablePointer(to: &senderAddr) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            recvfrom(sock, &buffer, buffer.count, 0, $0, &addrLen)
                        }
                    }
                    if received > 32 {
                        var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        withUnsafePointer(to: &senderAddr) {
                            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                                _ = getnameinfo($0, addrLen, &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST)
                            }
                        }
                        let senderIp = String(cString: hostBuf)
                        let data = Data(bytes: buffer, count: received)
                        if let dev = self.parseDevice(data: data, senderIp: senderIp) {
                            if dev.ip == ip || senderIp == ip {
                                continuation.resume(returning: dev)
                                return
                            }
                        }
                    } else {
                        usleep(20_000)
                    }
                }
                continuation.resume(returning: nil)
            }
        }
    }

    /// Kiểm tra thiết bị đã thực sự đổi sang IP mới chưa
    func verifyDeviceIPChange(device: DiscoveredDevice, expectedIP: String, dhcp: Bool) async -> Bool {
        if !dhcp {
            if let probed = await probeSingleIP(ip: expectedIP, timeoutMs: 1500) {
                if device.mac.isEmpty || probed.mac.caseInsensitiveCompare(device.mac) == .orderedSame || probed.serialNo == device.serialNo {
                    upsertDevice(probed)
                    return true
                }
            }
            // Fallback kiểm tra cổng HTTP hoặc TCP NetSDK trên IP mới
            let httpReachable = await NetworkToolsService.shared.tcpPing(host: expectedIP, port: UInt16(device.httpPort), timeoutSec: 1.5) != nil
            if httpReachable { return true }
            let tcpReachable = await NetworkToolsService.shared.tcpPing(host: expectedIP, port: UInt16(device.tcpPort), timeoutSec: 1.5) != nil
            return tcpReachable
        } else {
            // Với DHCP: broadcast search và kiểm tra theo MAC/SN xem DhcpEnable đã bật chưa
            let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard sock >= 0 else { return false }
            defer { close(sock) }
            var broadcast: Int32 = 1
            setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &broadcast, socklen_t(MemoryLayout<Int32>.size))
            let flags = fcntl(sock, F_GETFL, 0)
            _ = fcntl(sock, F_SETFL, flags | O_NONBLOCK)
            let packet = buildDhipSearchPacket(mac: device.mac)
            sendUDP(sock: sock, packet: packet, ip: "255.255.255.255", port: dhipPort)

            let deadline = CFAbsoluteTimeGetCurrent() + 1.8
            var buffer = [UInt8](repeating: 0, count: 8192)
            while CFAbsoluteTimeGetCurrent() < deadline {
                var senderAddr = sockaddr_in()
                var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                let received = withUnsafeMutablePointer(to: &senderAddr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(sock, &buffer, buffer.count, 0, $0, &addrLen)
                    }
                }
                if received > 32 {
                    let data = Data(bytes: buffer, count: received)
                    if let dev = parseDevice(data: data, senderIp: expectedIP),
                       (dev.mac.caseInsensitiveCompare(device.mac) == .orderedSame || dev.serialNo == device.serialNo),
                       dev.dhcpEnabled {
                        upsertDevice(dev)
                        return true
                    }
                } else {
                    usleep(20_000)
                }
            }
            return false
        }
    }
}
