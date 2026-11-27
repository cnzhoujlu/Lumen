package com.example.lumen.data.xuexitong

import android.content.Context
import android.webkit.CookieManager
import com.example.lumen.data.security.SecretBox
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import org.json.JSONObject
import java.io.File

/**
 * Local-only session store for Chaoxing (学习通).
 *
 * Cookies captured from the in-app WebView login are encrypted at rest and replayed by
 * OkHttp. Nothing leaves the device for a LUMEN server; there is no LUMEN server.
 */
class XuexitongStore(context: Context) {

    private val file = File(context.filesDir, "lumen_xuexitong_session.json")
    private val prefs = context.getSharedPreferences("lumen_xuexitong", Context.MODE_PRIVATE)

    @Volatile
    private var jar: MutableMap<String, String> = loadJar()

    var nickname: String
        get() = prefs.getString("nickname", "").orEmpty()
        set(value) = prefs.edit().putString("nickname", value).apply()

    var uid: String
        get() = prefs.getString("uid", "").orEmpty()
        set(value) = prefs.edit().putString("uid", value).apply()

    var savedAt: Long
        get() = prefs.getLong("savedAt", 0L)
        set(value) = prefs.edit().putLong("savedAt", value).apply()

    val loggedIn: Boolean get() = jar.isNotEmpty()

    private fun loadJar(): MutableMap<String, String> {
        val raw = runCatching { file.takeIf { it.exists() }?.readText() }.getOrNull()
            ?: return mutableMapOf()
        val plain = SecretBox.decrypt(raw) ?: raw
        return runCatching {
            val json = JSONObject(plain)
            val map = mutableMapOf<String, String>()
            json.keys().forEach { key -> map[key] = json.optString(key) }
            map
        }.getOrDefault(mutableMapOf())
    }

    fun persistJar() {
        runCatching {
            val json = JSONObject()
            jar.forEach { (key, value) -> json.put(key, value) }
            file.writeText(SecretBox.encrypt(json.toString()))
        }
    }

    fun exportFromWebView(hosts: List<String> = DEFAULT_HOSTS): Map<String, String> {
        val manager = CookieManager.getInstance()
        runCatching { manager.flush() }
        val merged = mutableMapOf<String, String>()
        hosts.forEach { host ->
            val raw = runCatching { manager.getCookie("https://$host/") }.getOrNull().orEmpty()
            raw.split(';').forEach { part ->
                val trimmed = part.trim()
                val index = trimmed.indexOf('=')
                if (index > 0) {
                    val name = trimmed.substring(0, index).trim()
                    val value = trimmed.substring(index + 1).trim()
                    if (name.isNotEmpty()) merged[name] = value
                }
            }
        }
        jar = merged
        persistJar()
        savedAt = System.currentTimeMillis()
        return merged
    }

    fun cookiesFor(host: String): List<Cookie> {
        if (!host.contains("chaoxing") && !host.contains("cldisk")) return emptyList()
        return jar.mapNotNull { (name, value) ->
            runCatching {
                Cookie.Builder()
                    .domain(host)
                    .path("/")
                    .name(name)
                    .value(value)
                    .build()
            }.getOrNull()
        }
    }

    fun clear() {
        jar = mutableMapOf()
        runCatching { file.delete() }
        prefs.edit().clear().apply()
    }

    fun cookieJar(): CookieJar = object : CookieJar {
        override fun loadForRequest(url: HttpUrl): List<Cookie> = cookiesFor(url.host)

        override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
            if (cookies.isEmpty()) return
            cookies.forEach { jar[it.name] = it.value }
            persistJar()
        }
    }

    companion object {
        val DEFAULT_HOSTS = listOf(
            "chaoxing.com",
            "i.chaoxing.com",
            "passport2.chaoxing.com",
            "mooc1.chaoxing.com",
            "mooc1-api.chaoxing.com",
            "mooc2-ans.chaoxing.com",
            "notice.chaoxing.com",
            "kb.chaoxing.com",
            "pan-yz.chaoxing.com"
        )

        const val LOGIN_URL = "https://passport2.chaoxing.com/mlogin?fid=&refer=https%3A%2F%2Fi.chaoxing.com"
    }
}
