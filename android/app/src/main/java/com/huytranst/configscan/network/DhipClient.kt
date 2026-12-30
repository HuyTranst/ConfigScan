package com.huytranst.configscan.network

import com.huytranst.configscan.data.DeviceBrand
import com.huytranst.configscan.data.LANDevice
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest

data class LocalNetInfo(
    val ipAddress: String,
    val prefix: String,
    val broadcastAddress: String
)

object DhipClient {
    private const val DHIP_PORT = 37810

    fun currentLocalNetwork(): LocalNetInfo {
        try {
            val interfaces = NetworkInterface.getNetworkInterfaces()
            while (interfaces.hasMoreElements()) {
                val iface = interfaces.nextElement()
                if (!iface.isUp || iface.isLoopback) continue
                val addrs = iface.interfaceAddresses
                for (ia in addrs) {
                    val addr = ia.address
                    if (addr is Inet4Address && !addr.isLoopbackAddress) {
                        val ip = addr.hostAddress ?: continue
                        if (ip.startsWith("192.168.") || ip.startsWith("10.") || ip.startsWith("172.")) {
                            val parts = ip.split(".")
                            if (parts.size == 4) {
                                val prefix = "${parts[0]}.${parts[1]}.${parts[2]}"
                                val bc = ia.broadcast?.hostAddress ?: "$prefix.255"
                                return LocalNetInfo(ip, prefix, bc)
                            }
                        }
                    }
                }
            }
        } catch (_: Exception) {
        }
        return LocalNetInfo("192.168.1.10", "192.168.1", "192.168.1.255")
    }

    fun buildDhipPacket(json: JSONObject): ByteArray {
        val body = json.toString().toByteArray(Charsets.UTF_8)
        val header = ByteBuffer.allocate(32).order(ByteOrder.LITTLE_ENDIAN).apply {
            put(0x20.toByte())
            put(0x00.toByte())
            put(0x00.toByte())
            put(0x00.toByte())
            put("DHIP".toByteArray(Charsets.US_ASCII))
            putInt(0)
            putInt(0)
            putInt(body.size)
            putInt(0)
            putInt(body.size)
            putInt(0)
        }.array()
        return header + body
    }

    fun buildSearchPacket(): ByteArray {
        val json = JSONObject().apply {
            put("method", "DHDiscover.search")
            put("params", JSONObject().apply {
                put("mac", "")
                put("uni", 1)
            })
        }
        return buildDhipPacket(json)
    }

    fun parseDevice(data: ByteArray, senderIp: String, localSubnet: LocalNetInfo): LANDevice? {
        if (data.size <= 32) return null
        val text = String(data, Charsets.UTF_8)
        val first = text.indexOf('{')
        val last = text.lastIndexOf('}')
        if (first < 0 || last < first) return null
        return try {
            val obj = JSONObject(text.substring(first, last + 1))
            val params = obj.optJSONObject("params") ?: return null
            val dev = params.optJSONObject("deviceInfo") ?: return null

            val serialNo = dev.optString("SerialNo", "SN-$senderIp")
            val mac = dev.optString("mac", obj.optString("mac", ""))
            val machineName = dev.optString("MachineName", "")
            val deviceType = dev.optString("DeviceType", machineName)
            val deviceClass = dev.optString("DeviceClass", "IPC")
            val vendor = dev.optString("Vendor", "")
            val version = dev.optString("Version", "")
            val httpPort = dev.optInt("HttpPort", 80)
            val tcpPort = dev.optInt("Port", 37777)
            val initVal = dev.optInt("Init", 0)
            val isInit = (initVal > 1) || ((initVal and 2) != 0)

            val ipv4 = dev.optJSONObject("IPv4Address")
            val ip = ipv4?.optString("IPAddress", senderIp)?.ifBlank { senderIp } ?: senderIp
            val mask = ipv4?.optString("SubnetMask", "255.255.255.0") ?: "255.255.255.0"
            val gw = ipv4?.optString("DefaultGateway", "${localSubnet.prefix}.1") ?: "${localSubnet.prefix}.1"
            val dhcp = ipv4?.optBoolean("DhcpEnable", false) ?: false

            val lowerVendor = vendor.lowercase()
            val lowerModel = "$deviceType $machineName".lowercase()
            val isExplicitDahua = lowerModel.contains("dh-ipc-") ||
                lowerModel.contains("dh-hac-") ||
                lowerModel.contains("ipc-hfw") ||
                lowerModel.contains("ipc-hdw") ||
                lowerModel.contains("hac-") ||
                lowerModel.contains("xvr") ||
                lowerModel.contains("nvr") ||
                lowerModel.contains("dvr")
            val isImou = lowerVendor.contains("lechange") ||
                lowerVendor.contains("imou") ||
                lowerVendor == "lc" ||
                lowerModel.contains("imou") ||
                lowerModel.startsWith("ipc-a") ||
                lowerModel.startsWith("ipc-c") ||
                lowerModel.startsWith("ipc-f") ||
                lowerModel.startsWith("ipc-s") ||
                lowerModel.startsWith("ipc-k") ||
                lowerModel.startsWith("ipc-t") ||
                lowerModel.startsWith("ipc-d") ||
                lowerModel.startsWith("ipc-g") ||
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

            val ipPrefix = ip.split(".").take(3).joinToString(".")
            LANDevice(
                id = "${ip}_$serialNo",
                brand = if (isImou) DeviceBrand.IMOU else DeviceBrand.DAHUA,
                ip = ip,
                subnetMask = mask,
                gateway = gw,
                dhcpEnabled = dhcp,
                mac = mac,
                serialNo = serialNo,
                deviceType = deviceType,
                machineName = machineName,
                deviceClass = deviceClass,
                version = version,
                httpPort = httpPort,
                tcpPort = tcpPort,
                isInitialized = isInit,
                initVal = initVal,
                isSameSubnet = (ipPrefix == localSubnet.prefix)
            )
        } catch (_: Exception) {
            null
        }
    }

    suspend fun discoverDevices(onFound: (LANDevice) -> Unit) = withContext(Dispatchers.IO) {
        val local = currentLocalNetwork()
        val sock = try {
            DatagramSocket(null).apply {
                reuseAddress = true
                broadcast = true
                soTimeout = 350
                try {
                    bind(InetSocketAddress(DHIP_PORT))
                } catch (_: Exception) {
                    bind(InetSocketAddress(0))
                }
            }
        } catch (_: Exception) {
            return@withContext
        }

        try {
            val pkt = buildSearchPacket()
            val targets = listOf("255.255.255.255", local.broadcastAddress, "239.255.255.251")
            for (t in targets) {
                try {
                    sock.send(DatagramPacket(pkt, pkt.size, InetAddress.getByName(t), DHIP_PORT))
                } catch (_: Exception) {
                }
            }
            for (h in 1..254) {
                try {
                    sock.send(DatagramPacket(pkt, pkt.size, InetAddress.getByName("${local.prefix}.$h"), DHIP_PORT))
                } catch (_: Exception) {
                }
            }

            val buf = ByteArray(8192)
            val deadline = System.currentTimeMillis() + 3200
            while (System.currentTimeMillis() < deadline) {
                try {
                    val dp = DatagramPacket(buf, buf.size)
                    sock.receive(dp)
                    val data = buf.copyOf(dp.length)
                    val senderIp = dp.address?.hostAddress ?: ""
                    val dev = parseDevice(data, senderIp, local)
                    if (dev != null) onFound(dev)
                } catch (_: Exception) {
                }
            }
        } finally {
            sock.close()
        }
    }

    fun probeSingleDevice(ip: String, timeoutMs: Int = 900): LANDevice? {
        val local = currentLocalNetwork()
        val sock = try {
            DatagramSocket(null).apply {
                reuseAddress = true
                broadcast = true
                soTimeout = 300
                try {
                    bind(InetSocketAddress(DHIP_PORT))
                } catch (_: Exception) {
                    bind(InetSocketAddress(0))
                }
            }
        } catch (_: Exception) {
            return null
        }

        return try {
            val pkt = buildSearchPacket()
            listOf(ip, "255.255.255.255", "239.255.255.251").forEach { target ->
                try {
                    sock.send(DatagramPacket(pkt, pkt.size, InetAddress.getByName(target), DHIP_PORT))
                } catch (_: Exception) {
                }
            }
            Thread.sleep(80)
            try {
                sock.send(DatagramPacket(pkt, pkt.size, InetAddress.getByName(ip), DHIP_PORT))
            } catch (_: Exception) {
            }
            val buf = ByteArray(8192)
            val deadline = System.currentTimeMillis() + timeoutMs
            while (System.currentTimeMillis() < deadline) {
                try {
                    val dp = DatagramPacket(buf, buf.size)
                    sock.receive(dp)
                    val data = buf.copyOf(dp.length)
                    val senderIp = dp.address?.hostAddress ?: ""
                    val dev = parseDevice(data, senderIp, local)
                    if (dev != null && (dev.ip == ip || senderIp == ip)) return dev
                } catch (_: Exception) {
                }
            }
            null
        } finally {
            sock.close()
        }
    }

    fun isPortOpen(ip: String, port: Int, timeoutMs: Int = 220): Boolean {
        return try {
            Socket().use { s ->
                s.connect(InetSocketAddress(ip, port), timeoutMs)
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    fun isHostAliveFast(ip: String): Boolean {
        val ports = intArrayOf(80, 37777, 443, 554)
        for (p in ports) {
            if (isPortOpen(ip, p, 180)) return true
        }
        return false
    }

    suspend fun initDeviceAccount(device: LANDevice, password: String): Pair<Boolean, String?> =
        withContext(Dispatchers.IO) {
            val payload = JSONObject().apply {
                put("method", "DHDiscover.initDevAccount")
                put("params", JSONObject().apply {
                    put("mac", device.mac)
                    put("userName", "admin")
                    put("pwd", password)
                    put("pwdResetWay", 0)
                })
            }
            sendDhipCommand(payload, device.ip, 3500)
        }

    suspend fun modifyIpViaDhip(
        device: LANDevice,
        password: String,
        newIp: String,
        mask: String,
        gateway: String,
        dhcp: Boolean
    ): Pair<Boolean, String?> = withContext(Dispatchers.IO) {
        val devCfg = JSONObject().apply {
            put("IPv4Address", JSONObject().apply {
                put("IPAddress", newIp)
                put("SubnetMask", mask)
                put("DefaultGateway", gateway)
                put("DhcpEnable", dhcp)
            })
        }
        val step1 = JSONObject().apply {
            put("method", "DHDiscover.setConfig")
            put("params", JSONObject().apply {
                put("mac", device.mac)
                put("userName", "admin")
                put("password", "")
                put("deviceConfig", devCfg)
            })
        }
        val res1 = sendDhipJson(step1, device.ip, 1800) ?: return@withContext (false to "Hết thời gian chờ thiết bị.")
        if (res1.optBoolean("result", false)) return@withContext (true to null)
        val err = res1.optJSONObject("error")
        val params = err?.optJSONObject("params")
        val realm = params?.optString("realm", "") ?: ""
        val random = params?.optString("random", "") ?: ""
        val authType = params?.optString("authorityType", "Default") ?: "Default"
        if (realm.isEmpty()) return@withContext (false to (err?.optString("message") ?: "Thiết bị từ chối."))

        val hashed = when (authType.lowercase()) {
            "basic" -> password
            "olddigest" -> md5Upper("admin:$realm:$password")
            else -> {
                val ha1 = md5Upper("admin:$realm:$password")
                md5Upper("admin:$random:$ha1")
            }
        }
        val step2 = JSONObject().apply {
            put("method", "DHDiscover.setConfig")
            put("params", JSONObject().apply {
                put("mac", device.mac)
                put("userName", "admin")
                put("password", hashed)
                put("authorityType", authType)
                put("deviceConfig", devCfg)
            })
        }
        sendDhipCommand(step2, device.ip, 2500)
    }

    private fun md5Upper(input: String): String {
        val md = MessageDigest.getInstance("MD5")
        return md.digest(input.toByteArray()).joinToString("") { "%02X".format(it) }
    }

    private fun sendDhipCommand(payload: JSONObject, targetIp: String, timeoutMs: Int): Pair<Boolean, String?> {
        val res = sendDhipJson(payload, targetIp, timeoutMs) ?: return (false to "Hết thời gian chờ phản hồi.")
        if (res.optBoolean("result", false)) return (true to null)
        val msg = res.optJSONObject("error")?.optString("message") ?: "Thiết bị từ chối yêu cầu."
        return (false to msg)
    }

    private fun sendDhipJson(payload: JSONObject, targetIp: String, timeoutMs: Int): JSONObject? {
        val sock = try {
            DatagramSocket(null).apply {
                reuseAddress = true
                broadcast = true
                soTimeout = 350
                try { bind(InetSocketAddress(DHIP_PORT)) } catch (_: Exception) { bind(InetSocketAddress(0)) }
            }
        } catch (_: Exception) {
            return null
        }
        return try {
            val pkt = buildDhipPacket(payload)
            val local = currentLocalNetwork()
            listOf(targetIp, "255.255.255.255", local.broadcastAddress, "239.255.255.251").distinct().forEach { t ->
                try { sock.send(DatagramPacket(pkt, pkt.size, InetAddress.getByName(t), DHIP_PORT)) } catch (_: Exception) {}
            }
            val buf = ByteArray(8192)
            val deadline = System.currentTimeMillis() + timeoutMs
            while (System.currentTimeMillis() < deadline) {
                try {
                    val dp = DatagramPacket(buf, buf.size)
                    sock.receive(dp)
                    val text = String(buf, 0, dp.length, Charsets.UTF_8)
                    val f = text.indexOf('{')
                    val l = text.lastIndexOf('}')
                    if (f >= 0 && l >= f) {
                        val obj = JSONObject(text.substring(f, l + 1))
                        if (obj.has("result") || obj.has("error")) return obj
                    }
                } catch (_: Exception) {}
            }
            null
        } finally {
            sock.close()
        }
    }
}
