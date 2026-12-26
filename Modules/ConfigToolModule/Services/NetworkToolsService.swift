import Foundation
import Darwin

final class NetworkToolsService {
    static let shared = NetworkToolsService()
    private init() {}

    /// Lấy thông tin card mạng Wi-Fi (ưu tiên tuyệt đối en0 / en*, tránh pdp_ip0 4G/5G).
    func getWiFiInterfaceInfo() -> NetworkInterfaceInfo {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return NetworkInterfaceInfo(
                interfaceName: "en0",
                ipAddress: "192.168.1.100",
                subnetMask: "255.255.255.0",
                subnetPrefix: "192.168.1",
                isWiFi: false
            )
        }
        defer { freeifaddrs(ifaddr) }

        var fallbackEn: NetworkInterfaceInfo?
        var ptr = firstAddr
        while true {
            let flags = Int32(ptr.pointee.ifa_flags)
            let isUp = (flags & (IFF_UP | IFF_RUNNING)) == (IFF_UP | IFF_RUNNING)
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && !isLoopback, let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: ptr.pointee.ifa_name)
                if name.hasPrefix("en") {
                    var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST)
                    let ip = String(cString: hostBuf)

                    var mask = "255.255.255.0"
                    if let netmask = ptr.pointee.ifa_netmask {
                        var maskBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        getnameinfo(netmask, socklen_t(netmask.pointee.sa_len), &maskBuf, socklen_t(maskBuf.count), nil, 0, NI_NUMERICHOST)
                        mask = String(cString: maskBuf)
                    }

                    let parts = ip.split(separator: ".")
                    var prefix = "192.168.1"
                    if parts.count == 4 {
                        if parts[0] == "10" {
                            // Tránh nhầm dải 10.x.x.x của mạng di động
                            prefix = "192.168.1"
                        } else {
                            prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
                        }
                    }

                    let info = NetworkInterfaceInfo(
                        interfaceName: name,
                        ipAddress: ip,
                        subnetMask: mask,
                        subnetPrefix: prefix,
                        isWiFi: true
                    )
                    if name == "en0" {
                        return info
                    }
                    fallbackEn = info
                }
            }

            if let next = ptr.pointee.ifa_next {
                ptr = next
            } else {
                break
            }
        }

        return fallbackEn ?? NetworkInterfaceInfo(
            interfaceName: "en0",
            ipAddress: "192.168.1.100",
            subnetMask: "255.255.255.0",
            subnetPrefix: "192.168.1",
            isWiFi: false
        )
    }

    /// Đo độ trễ TCP Connect tới host:port (dùng cho công cụ Ping trong LAN)
    func tcpPing(host: String, port: UInt16 = 80, timeoutSec: Double = 2.0) async -> Double? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let start = CFAbsoluteTimeGetCurrent()
                let fd = socket(AF_INET, SOCK_STREAM, 0)
                if fd < 0 {
                    continuation.resume(returning: nil)
                    return
                }
                defer { close(fd) }

                // Set non-blocking
                let flags = fcntl(fd, F_GETFL, 0)
                _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

                var addr = sockaddr_in()
                addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                addr.sin_family = sa_family_t(AF_INET)
                addr.sin_port = port.bigEndian
                guard inet_pton(AF_INET, host, &addr.sin_addr) == 1 else {
                    continuation.resume(returning: nil)
                    return
                }

                let res = withUnsafePointer(to: &addr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }

                if res == 0 {
                    let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
                    continuation.resume(returning: elapsed)
                    return
                }

                if errno != EINPROGRESS {
                    continuation.resume(returning: nil)
                    return
                }

                var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                let pollRes = poll(&pfd, 1, Int32(timeoutSec * 1000))
                if pollRes > 0 && (pfd.revents & Int16(POLLOUT)) != 0 {
                    var sockErr: Int32 = 0
                    var len = socklen_t(MemoryLayout<Int32>.size)
                    getsockopt(fd, SOL_SOCKET, SO_ERROR, &sockErr, &len)
                    if sockErr == 0 {
                        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
                        continuation.resume(returning: elapsed)
                        return
                    }
                }
                continuation.resume(returning: nil)
            }
        }
    }

    /// Chuyển đổi địa chỉ IPv4 sang UInt32 để sắp xếp hoặc quét dải IP
    static func ipToUInt32(_ ip: String) -> UInt32 {
        let parts = ip.split(separator: ".").compactMap { UInt32($0) }
        guard parts.count == 4 else { return 0 }
        return (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3]
    }

    static func uint32ToIP(_ val: UInt32) -> String {
        "\((val >> 24) & 0xFF).\((val >> 16) & 0xFF).\((val >> 8) & 0xFF).\(val & 0xFF)"
    }
}
