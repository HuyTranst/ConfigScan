package com.huytranst.configscan.network

import com.huytranst.configscan.data.DDNSFormConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

object DdnsService {
    suspend fun fetchDDNS(ip: String, port: Int, username: String, password: String): Pair<DDNSFormConfig, String> =
        withContext(Dispatchers.IO) {
            val cleanIp = ip.trim()
            val safePort = if (port > 0) port else 80
            require(cleanIp.isNotEmpty()) { "Vui lòng nhập IP thiết bị." }

            // 1. CGI
            try {
                val cgi = getCgi("http://$cleanIp:$safePort/cgi-bin/configManager.cgi?action=getConfig&name=DDNS", username, password)
                if (cgi.contains("table.DDNS")) {
                    return@withContext (parseCgi(cgi) to "HTTP CGI")
                }
            } catch (_: Exception) {
            }

            // 2. RPC2
            val sid = DahuaRpc2Client.login(cleanIp, safePort, username, password)
            try {
                val resp = DahuaRpc2Client.callRpc(cleanIp, safePort, sid, "configManager.getConfig", JSONObject().put("name", "DDNS"))
                return@withContext (parseRpc(resp) to "HTTP RPC2")
            } finally {
                DahuaRpc2Client.logout(cleanIp, safePort, sid)
            }
        }

    suspend fun saveDDNS(ip: String, port: Int, username: String, password: String, config: DDNSFormConfig): String =
        withContext(Dispatchers.IO) {
            val cleanIp = ip.trim()
            val safePort = if (port > 0) port else 80
            require(cleanIp.isNotEmpty()) { "Vui lòng nhập IP thiết bị." }

            val enStr = if (config.enabled) "true" else "false"
            val encType = URLEncoder.encode(config.serverType, "UTF-8")
            val encServer = URLEncoder.encode(config.serverIP, "UTF-8")
            val encDomain = URLEncoder.encode(config.domainName, "UTF-8")
            val encUser = URLEncoder.encode(config.user, "UTF-8")
            val encPass = URLEncoder.encode(config.password, "UTF-8")
            val timeVal = config.timeAlive.trim().toIntOrNull() ?: 10

            val userKey = if (config.rawCgiText.contains("table.DDNS[0].UserName")) "UserName" else "User"
            val passKey = if (config.rawCgiText.contains("table.DDNS[0].Password")) "Password" else "Pass"
            val typeKey = if (config.rawCgiText.contains("table.DDNS[0].Protocol")) "Protocol" else "Type"
            val timeKey = if (config.rawCgiText.contains("table.DDNS[0].AlivePeriod")) "AlivePeriod" else "KeepAlive"

            val url = "http://$cleanIp:$safePort/cgi-bin/configManager.cgi?action=setConfig" +
                "&DDNS[0].Enable=$enStr" +
                "&DDNS[0].$typeKey=$encType" +
                "&DDNS[0].Address=$encServer" +
                "&DDNS[0].HostName=$encDomain" +
                "&DDNS[0].$userKey=$encUser" +
                "&DDNS[0].$passKey=$encPass" +
                "&DDNS[0].$timeKey=$timeVal"

            try {
                val res = getCgi(url, username, password)
                if (res.lowercase().contains("ok")) {
                    return@withContext "Đã lưu DDNS thành công (HTTP CGI)."
                }
            } catch (_: Exception) {
            }

            val sid = DahuaRpc2Client.login(cleanIp, safePort, username, password)
            try {
                val item = if (config.rawRpcJson.isNotEmpty()) JSONObject(config.rawRpcJson) else JSONObject()
                item.put("Enable", config.enabled)
                item.put("Type", config.serverType)
                item.put("Address", config.serverIP)
                item.put("HostName", config.domainName)
                item.put("UserName", config.user)
                item.put("Password", config.password)
                item.put("KeepAlive", timeVal)
                item.put("AlivePeriod", timeVal)
                try {
                    DahuaRpc2Client.callRpc(cleanIp, safePort, sid, "configManager.setConfig", JSONObject().apply {
                        put("name", "DDNS")
                        put("table", JSONArray().put(item))
                    })
                } catch (_: Exception) {
                    DahuaRpc2Client.callRpc(cleanIp, safePort, sid, "configManager.setConfig", JSONObject().apply {
                        put("name", "DDNS")
                        put("table", item)
                    })
                }
                "Đã lưu DDNS thành công (HTTP RPC2)."
            } finally {
                DahuaRpc2Client.logout(cleanIp, safePort, sid)
            }
        }

    private fun getCgi(urlStr: String, username: String, password: String): String {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            connectTimeout = 5000
            readTimeout = 6000
            val auth = android.util.Base64.encodeToString("$username:$password".toByteArray(), android.util.Base64.NO_WRAP)
            setRequestProperty("Authorization", "Basic $auth")
        }
        return conn.inputStream.bufferedReader().readText()
    }

    private fun parseCgi(text: String): DDNSFormConfig {
        val cfg = DDNSFormConfig(rawCgiText = text)
        text.lineSequence().forEach { line ->
            val idx = line.indexOf('=')
            if (idx > 0) {
                val k = line.substring(0, idx).trim()
                val v = line.substring(idx + 1).trim()
                when {
                    k.endsWith(".Enable") -> cfg.enabled = v.equals("true", true) || v == "1"
                    k.endsWith(".Type") || k.endsWith(".Protocol") -> cfg.serverType = v
                    k.endsWith(".Address") || k.endsWith(".ServerIP") -> cfg.serverIP = v
                    k.endsWith(".HostName") || k.endsWith(".Domain") -> cfg.domainName = v
                    k.endsWith(".UserName") || k.endsWith(".User") -> cfg.user = v
                    k.endsWith(".Password") || k.endsWith(".Pass") -> cfg.password = v
                    k.endsWith(".AlivePeriod") || k.endsWith(".KeepAlive") -> cfg.timeAlive = v
                }
            }
        }
        return cfg
    }

    private fun parseRpc(resp: JSONObject): DDNSFormConfig {
        val table = resp.optJSONObject("params")?.opt("table")
        val item = when (table) {
            is JSONArray -> table.optJSONObject(0) ?: JSONObject()
            is JSONObject -> table
            else -> JSONObject()
        }
        return DDNSFormConfig(
            enabled = item.optBoolean("Enable", false),
            serverType = item.optString("Type", item.optString("Protocol", "DHDDNS")),
            serverIP = item.optString("Address", "www.dahuaddns.com"),
            domainName = item.optString("HostName", ""),
            user = item.optString("UserName", item.optString("User", "")),
            password = item.optString("Password", ""),
            timeAlive = item.optInt("AlivePeriod", item.optInt("KeepAlive", 10)).toString(),
            rawRpcJson = item.toString()
        )
    }
}
