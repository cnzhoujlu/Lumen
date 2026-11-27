package com.example.lumen.data.xuexitong

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import org.jsoup.Jsoup
import java.util.concurrent.TimeUnit

data class CxCourse(
    val courseId: String,
    val classId: String,
    val name: String,
    val teacher: String
)

data class CxHomework(
    val courseName: String,
    val title: String,
    val status: String,
    val deadlineRaw: String? = null,
    val deadlineIso: String? = null,
    val deadlineMinute: Int? = null,
    val detailFetched: Boolean = false
)

data class CxExam(
    val name: String,
    val timeRaw: String,
    val dateIso: String?,
    val startMinute: Int?,
    val endMinute: Int?,
    val location: String?,
    val status: String
)

class ChaoxingException(message: String) : Exception(message)

/**
 * Read-only Chaoxing client adapted from the Pace project.
 *
 * Deliberately narrower than the Pace version:
 *  - only course names, assignment/exam names and deadlines are parsed;
 *  - assignment body / question extraction and PDF generation were removed;
 *  - no sign-in, submission or any write operation is implemented.
 */
class ChaoxingClient(private val store: XuexitongStore) {

    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .followRedirects(true)
        .cookieJar(store.cookieJar())
        .build()

    private val mutex = Mutex()
    private var lastRequestAt = 0L

    private val desktopUa =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
            "(KHTML, like Gecko) Chrome/124.0 Safari/537.36"

    private suspend fun get(
        url: String,
        referer: String = "https://mooc1.chaoxing.com/",
        accept: String = "text/html,application/json;q=0.9,*/*;q=0.8"
    ): String = mutex.withLock {
        val now = System.currentTimeMillis()
        val wait = 800 - (now - lastRequestAt)
        if (wait > 0) delay(wait)
        val request = Request.Builder()
            .url(url)
            .header("User-Agent", desktopUa)
            .header("Referer", referer)
            .header("Accept", accept)
            .header("Accept-Language", "zh-CN,zh;q=0.9")
            .get()
            .build()
        lastRequestAt = System.currentTimeMillis()
        withContext(Dispatchers.IO) {
            client.newCall(request).execute().use { response ->
                val body = response.body?.string().orEmpty()
                val finalUrl = response.request.url.toString()
                if (!response.isSuccessful) {
                    throw ChaoxingException("请求失败（HTTP ${response.code}）")
                }
                if (finalUrl.contains("passport2.chaoxing.com/login") ||
                    (body.contains("用户登录") && body.length < 4000)
                ) {
                    throw ChaoxingException("登录状态已失效，请重新在应用内登录学习通")
                }
                if (finalUrl.contains("antispiderShowVerify") || body.contains("antispider")) {
                    throw ChaoxingException("触发了学习通风控验证，请在学习通页面完成验证后重试")
                }
                body
            }
        }
    }

    suspend fun fetchCourses(): List<CxCourse> {
        val body = get(
            "https://mooc1-api.chaoxing.com/mycourse/backclazzdata?view=json&getTchClazzType=1&mcode=",
            referer = "https://i.chaoxing.com/"
        )
        val out = mutableListOf<CxCourse>()
        runCatching {
            val root = JSONObject(body)
            val channels = root.optJSONArray("channelList") ?: return@runCatching
            for (i in 0 until channels.length()) {
                val channel = channels.optJSONObject(i) ?: continue
                val content = channel.optJSONObject("content") ?: continue
                val course = content.optJSONObject("course") ?: continue
                val data = course.optJSONArray("data") ?: continue
                for (j in 0 until data.length()) {
                    val item = data.optJSONObject(j) ?: continue
                    val name = item.optString("name")
                    if (name.isBlank()) continue
                    val square = item.optString("courseSquareUrl")
                    val courseId = square.substringAfter("courseId=", "").substringBefore("&")
                    val classId = square.substringAfter("classId=", "").substringBefore("&")
                    out += CxCourse(
                        courseId = courseId.ifBlank { item.optString("courseid") },
                        classId = classId.ifBlank { item.optString("clazzid") },
                        name = name,
                        teacher = item.optString("teacherfactor")
                    )
                }
            }
        }.onFailure { if (it is ChaoxingException) throw it }
        if (out.isEmpty() && !body.trimStart().startsWith("{")) {
            throw ChaoxingException("无法解析课程列表，学习通可能更新了接口")
        }
        return out.distinctBy { it.courseId to it.classId }
    }

    suspend fun fetchExams(): List<CxExam> {
        val body = get(
            "https://mooc1-api.chaoxing.com/exam-ans/exam/test/examcode/examlist",
            referer = "https://i.chaoxing.com/"
        )
        val rows = Regex("""<tr[^>]*class="[^"]*dataTr[^"]*"[^>]*>(.*?)</tr>""", RegexOption.DOT_MATCHES_ALL)
            .findAll(body)
        return rows.mapNotNull { match ->
            val cells = Regex("""<td[^>]*>(.*?)</td>""", RegexOption.DOT_MATCHES_ALL)
                .findAll(match.groupValues[1])
                .map { stripHtml(it.groupValues[1]) }
                .toList()
            if (cells.size < 3) return@mapNotNull null
            val timeRaw = cells.getOrNull(2).orEmpty()
            val (dateIso, start, end) = parseExamTime(timeRaw)
            CxExam(
                name = cells[0],
                timeRaw = timeRaw,
                dateIso = dateIso,
                startMinute = start,
                endMinute = end,
                location = cells.getOrNull(4)?.takeIf { it.length < 40 && it != "—" },
                status = cells.getOrNull(3).orEmpty()
            )
        }.filter { it.name.isNotBlank() }.distinctBy { it.name to it.timeRaw }.toList()
    }

    suspend fun fetchHomework(courses: List<CxCourse>): List<CxHomework> {
        val out = mutableListOf<CxHomework>()
        var detailBudget = 24

        for (course in courses.take(12)) {
            val middle = runCatching {
                get(
                    "https://mooc1.chaoxing.com/visit/stucoursemiddle?courseid=${course.courseId}" +
                        "&clazzid=${course.classId}&cpi=0&ismooc2=1&v=2",
                    referer = "https://mooc1.chaoxing.com/"
                )
            }.getOrElse { continue }

            val middleDoc = Jsoup.parse(middle)
            val pageEnc = inputValue(middleDoc, "enc")
            val openc = inputValue(middleDoc, "openc")
            val workEnc = inputValue(middleDoc, "workEnc").ifBlank { pageEnc }
            if (workEnc.isBlank()) continue

            val listUrl = "https://mooc1.chaoxing.com/mooc2/work/list?courseId=${course.courseId}" +
                "&classId=${course.classId}&cpi=0&ut=s&openc=$openc&enc=$workEnc" +
                "&t=${System.currentTimeMillis()}&stuenc=$pageEnc&isdisplaytable=2"
            val listHtml = runCatching {
                get(listUrl, referer = "https://mooc1.chaoxing.com/")
            }.getOrElse { continue }
            val listDoc = Jsoup.parse(listHtml)
            val rows = listDoc.select("li[data]").ifEmpty {
                listDoc.select("li[onclick*=goTask]")
            }

            for (row in rows) {
                val title = (row.selectFirst("p.overHidden2")?.text()
                    ?: row.attr("title").takeIf { it.isNotBlank() }
                    ?: row.selectFirst("p")?.text()
                    ?: continue).trim()
                if (title.isBlank()) continue
                val status = row.selectFirst("p.status")?.text().orEmpty()
                val detailRel = row.attr("data").ifBlank { row.attr("data-url") }
                val detailUrl = detailRel.takeIf { it.isNotBlank() }?.let { absolute(it) }

                var deadlineIso: String? = null
                var deadlineMinute: Int? = null
                var deadlineRaw: String? = null
                var detailFetched = false

                if (detailBudget > 0 && detailUrl != null) {
                    detailBudget--
                    val detailHtml = runCatching {
                        get(detailUrl, referer = "https://mooc1.chaoxing.com/")
                    }.getOrNull().orEmpty()
                    if (detailHtml.isNotBlank()) {
                        detailFetched = true
                        val parsed = parseDeadline(Jsoup.parse(detailHtml, detailUrl))
                        deadlineIso = parsed.first
                        deadlineMinute = parsed.second
                        deadlineRaw = parsed.third
                    }
                }

                out += CxHomework(
                    courseName = course.name,
                    title = title,
                    status = status,
                    deadlineRaw = deadlineRaw,
                    deadlineIso = deadlineIso,
                    deadlineMinute = deadlineMinute,
                    detailFetched = detailFetched
                )
            }
        }
        return out.distinctBy { Triple(it.courseName, it.title, it.deadlineIso) }
    }

    private fun parseDeadline(doc: org.jsoup.nodes.Document): Triple<String?, Int?, String?> {
        val text = doc.text()

        Regex("""(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\s+(\d{1,2}):(\d{2})\s*[至到\-–~]\s*(\d{4})?[-/.]?(\d{1,2})?[-/.]?(\d{1,2})?\s*(\d{1,2}):(\d{2})""")
            .find(text)?.let { match ->
                val endMonth = match.groupValues[7].ifBlank { match.groupValues[2] }
                val endDay = match.groupValues[8].ifBlank { match.groupValues[3] }
                val year = match.groupValues[1]
                val iso = "%04d-%02d-%02d".format(year.toInt(), endMonth.toInt(), endDay.toInt())
                val minute = match.groupValues[9].toInt() * 60 + match.groupValues[10].toInt()
                return Triple(iso, minute, match.value)
            }

        Regex("""(\d{1,2})[-/月](\d{1,2})日?\s+(\d{1,2}):(\d{2})\s*[至到\-–~]\s*(\d{1,2})[-/月](\d{1,2})日?\s+(\d{1,2}):(\d{2})""")
            .find(text)?.let { match ->
                val month = match.groupValues[5].toInt()
                val day = match.groupValues[6].toInt()
                val today = java.time.LocalDate.now()
                var date = runCatching { java.time.LocalDate.of(today.year, month, day) }.getOrNull()
                if (date != null && date.isBefore(today.minusMonths(6))) {
                    date = runCatching { java.time.LocalDate.of(today.year + 1, month, day) }.getOrNull()
                }
                val minute = match.groupValues[7].toInt() * 60 + match.groupValues[8].toInt()
                if (date != null) return Triple(date.toString(), minute, match.value)
            }

        val labelled = doc.selectFirst(":contains(截止)")?.text().orEmpty()
        Regex("""(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\s+(\d{1,2}):(\d{2})""").find(labelled)?.let { match ->
            val iso = "%04d-%02d-%02d".format(
                match.groupValues[1].toInt(),
                match.groupValues[2].toInt(),
                match.groupValues[3].toInt()
            )
            return Triple(iso, match.groupValues[4].toInt() * 60 + match.groupValues[5].toInt(), match.value)
        }
        return Triple(null, null, null)
    }

    private fun inputValue(doc: org.jsoup.nodes.Document, id: String): String =
        doc.selectFirst("#$id")?.attr("value")
            ?: doc.selectFirst("input[name=$id]")?.attr("value")
            ?: ""

    private fun absolute(path: String): String {
        val unescaped = path.replace("&amp;", "&")
        return when {
            unescaped.startsWith("http") -> unescaped
            unescaped.startsWith("//") -> "https:$unescaped"
            unescaped.startsWith("/") -> "https://mooc1.chaoxing.com$unescaped"
            else -> "https://mooc1.chaoxing.com/$unescaped"
        }
    }

    private fun stripHtml(raw: String): String = raw
        .replace(Regex("""<[^>]+>"""), "")
        .replace("&nbsp;", " ")
        .replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace(Regex("""\s+"""), " ")
        .trim()

    private fun parseExamTime(raw: String): Triple<String?, Int?, Int?> {
        val match = Regex("""(\d{4}-\d{2}-\d{2})\s+(\d{2}):(\d{2})\s*至\s*(\d{4}-\d{2}-\d{2})?\s*(\d{2}):(\d{2})""")
            .find(raw) ?: return Triple(null, null, null)
        val start = match.groupValues[2].toInt() * 60 + match.groupValues[3].toInt()
        val end = match.groupValues[5].toInt() * 60 + match.groupValues[6].toInt()
        return Triple(match.groupValues[1], start, end)
    }
}
