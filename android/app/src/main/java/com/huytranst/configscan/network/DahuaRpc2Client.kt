package com.huytranst.configscan.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

data class Rpc2TimeNtpInfo(
    val currentTime: String,
    val ntpEnabled: Boolean,
    val server: String,
    val ntpPort: Int,
    val timeZone: Int
)

data class Rpc2PortInfo(
    val tcpPort: Int,
    val httpPort: Int,
    val rtspPort: Int
)

object DahuaRpc2Client {
    private var reqId = 1

    private fun md5Upper(s: String): String =
        MessageDigest.getInstance("MD5").digest(s.toByteArray()).joinToString("") { "%02X".format(it) }

    suspend fun login(ip: String, port: Int = 80, username: String = "admin", password: String): String =
        withContext(Dispatchers.IO) {
            val url = "http://$ip:$port/RPC2_Login"
            val req1 = JSONObject().apply {
                put("id", reqId++)
                put("method", "global.login")
                put("params", JSONObject().apply {
                    put("userName", username)
                    put("password", "")
                    put("clientType", "Web3.0")
                    put("loginType", "Direct")
                })
                put("session", 0)
            }
            val resp1 = postJson(url, req1)
            val session = resp1.optString("session", "")
            val params = resp1.optJSONObject("params")
                ?: throw IllegalStateException("Thiết bị không phản hồi challenge RPC2.")
            val random = params.optString("random", "")
            val realm = params.optString("realm", "")
            val encType = params.optString("encryption", "Default")

            val finalPwd = if (encType.equals("Basic", ignoreCase = true)) {
                password
            } else {
                val ha1 = md5Upper("$username:$realm:$password")
                md5Upper("$username:$random:$ha1")
            }

            val req2 = JSONObject().apply {
                put("id", reqId++)
                put("method", "global.login")
                put("params", JSONObject().apply {
                    put("userName", username)
                    put("password", finalPwd)
                    put("clientType", "Web3.0")
                    put("loginType", "Direct")
                    put("authorityType", encType)
                })
                put("session", session)
            }
            val resp2 = postJson(url, req2)
            if (!resp2.optBoolean("result", false)) {
                val msg = resp2.optJSONObject("error")?.optString("message") ?: "Sai tài khoản hoặc mật khẩu."
                throw IllegalStateException(msg)
            }
            resp2.optString("session", session)
        }

    suspend fun logout(ip: String, port: Int = 80, session: String) = withContext(Dispatchers.IO) {
        try {
            postJson("http://$ip:$port/RPC2", JSONObject().apply {
                put("id", reqId++)
                put("method", "global.logout")
                put("session", session)
            })
        } catch (_: Exception) {
        }
    }

    suspend fun callRpc(ip: String, port: Int = 80, session: String, method: String, params: JSONObject? = null): JSONObject =
        withContext(Dispatchers.IO) {
            val req = JSONObject().apply {
                put("id", reqId++)
                put("method", method)
                put("session", session)
                if (params != null) put("params", params)
            }
            val resp = postJson("http://$ip:$port/RPC2", req)
            if (resp.has("result") && resp.opt("result") == false) {
                val msg = resp.optJSONObject("error")?.optString("message") ?: "Lỗi thực thi $method"
                throw IllegalStateException(msg)
            }
            resp
        }

    suspend fun getNtpAndTime(ip: String, port: Int, session: String): Rpc2TimeNtpInfo {
        var currentTime = "Không rõ"
        try {
            val tResp = callRpc(ip, port, session, "global.getCurrentTime")
            currentTime = tResp.optJSONObject("params")?.optString("time", currentTime) ?: currentTime
        } catch (_: Exception) {
        }
        val nResp = callRpc(ip, port, session, "configManager.getConfig", JSONObject().put("name", "NTP"))
        val table = nResp.optJSONObject("params")?.optJSONObject("table") ?: JSONObject()
        return Rpc2TimeNtpInfo(
            currentTime = currentTime,
            ntpEnabled = table.optBoolean("Enable", false),
            server = table.optString("Address", "time.windows.com"),
            ntpPort = table.optInt("Port", 123),
            timeZone = table.optInt("TimeZone", 12)
        )
    }

    suspend fun syncTimeAndNtp(
        ip: String,
        port: Int,
        session: String,
        date: Date,
        ntpEnabled: Boolean,
        server: String,
        ntpPort: Int,
        timeZone: Int
    ) {
        val timeStr = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(date)
        callRpc(ip, port, session, "global.setCurrentTime", JSONObject().put("time", timeStr))
        val table = JSONObject().apply {
            put("Enable", ntpEnabled)
            put("Address", server)
            put("Port", ntpPort)
            put("TimeZone", timeZone)
        }
        callRpc(ip, port, session, "configManager.setConfig", JSONObject().apply {
            put("name", "NTP")
            put("table", table)
        })
    }

    suspend fun modifyPassword(ip: String, port: Int, session: String, oldPass: String, newPass: String) {
        callRpc(ip, port, session, "userManager.modifyPassword", JSONObject().apply {
            put("name", "admin")
            put("password", newPass)
            put("passwordOld", oldPass)
        })
    }

    suspend fun modifyNetwork(ip: String, port: Int, session: String, newIp: String, mask: String, gateway: String, dhcp: Boolean) {
        val eth0 = JSONObject().apply {
            put("IPAddress", newIp)
            put("SubnetMask", mask)
            put("DefaultGateway", gateway)
            put("DhcpEnable", dhcp)
        }
        callRpc(ip, port, session, "configManager.setConfig", JSONObject().apply {
            put("name", "Network")
            put("table", JSONObject().put("eth0", eth0))
        })
    }

    suspend fun getPorts(ip: String, port: Int, session: String): Rpc2PortInfo {
        val resp = callRpc(ip, port, session, "configManager.getConfig", JSONObject().put("name", "NetApp"))
        val table = resp.optJSONObject("params")?.optJSONObject("table") ?: JSONObject()
        return Rpc2PortInfo(
            tcpPort = table.optInt("TcpPort", 37777),
            httpPort = table.optInt("HttpPort", 80),
            rtspPort = table.optInt("RtspPort", 554)
        )
    }

    suspend fun setPorts(ip: String, port: Int, session: String, tcpPort: Int, httpPort: Int, rtspPort: Int) {
        val resp = callRpc(ip, port, session, "configManager.getConfig", JSONObject().put("name", "NetApp"))
        val table = resp.optJSONObject("params")?.optJSONObject("table") ?: JSONObject()
        table.put("TcpPort", tcpPort)
        table.put("HttpPort", httpPort)
        table.put("RtspPort", rtspPort)
        callRpc(ip, port, session, "configManager.setConfig", JSONObject().apply {
            put("name", "NetApp")
            put("table", table)
        })
    }

    suspend fun reboot(ip: String, port: Int, session: String) {
        callRpc(ip, port, session, "magicBox.reboot")
    }

    suspend fun factoryReset(ip: String, port: Int, session: String) {
        callRpc(ip, port, session, "magicBox.restoreDefault", JSONObject().put("type", 1))
    }

    suspend fun formatSdCard(ip: String, port: Int, session: String) {
        callRpc(ip, port, session, "storage.formatPartition", JSONObject().apply {
            put("name", "/dev/mmcblk0p1")
            put("type", 0)
        })
    }

    suspend fun fetchSnapshotBytes(ip: String, port: Int = 80, username: String, password: String): ByteArray? =
        withContext(Dispatchers.IO) {
            try {
                val url = URL("http://$ip:$port/cgi-bin/snapshot.cgi?channel=1")
                val conn = (url.openConnection() as HttpURLConnection).apply {
                    connectTimeout = 5000
                    readTimeout = 5000
                    val auth = android.util.Base64.encodeToString("$username:$password".toByteArray(), android.util.Base64.NO_WRAP)
                    setRequestProperty("Authorization", "Basic $auth")
                }
                if (conn.responseCode == 200) conn.inputStream.readBytes() else null
            } catch (_: Exception) {
                null
            }
        }

    private fun postJson(urlStr: String, body: JSONObject): JSONObject {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = 6000
            readTimeout = 8000
            doOutput = true
            setRequestProperty("Content-Type", "application/json")
        }
        conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        val text = conn.inputStream.bufferedReader().readText()
        return JSONObject(text)
    }
}
