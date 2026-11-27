package com.example.lumen.ui.xuexitong

import android.annotation.SuppressLint
import android.webkit.CookieManager
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.example.lumen.R
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.xuexitong.XuexitongReport
import com.example.lumen.data.xuexitong.XuexitongStore
import com.example.lumen.ui.LumenViewModel
import com.example.lumen.ui.components.DetailTopBar
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.components.SectionTitleRow
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowHairline
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMint
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft
import com.example.lumen.ui.theme.FlowSurface
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun XuexitongScreen(
    data: LumenData,
    viewModel: LumenViewModel,
    onBack: () -> Unit
) {
    var loginVisible by remember { mutableStateOf(false) }
    var syncing by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var warning by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    fun syncNow() {
        if (syncing) return
        syncing = true
        message = null
        scope.launch {
            val result = viewModel.syncXuexitong()
            syncing = false
            result.onSuccess { report: XuexitongReport ->
                message = "同步完成：课程 ${report.courseCount} · 作业 ${report.homeworkFetched} · " +
                    "考试 ${report.examsFetched} · 新增 ${report.newAssignments} / ${report.newExams}"
                warning = report.warnings.takeIf { it.isNotEmpty() }?.joinToString("\n")
            }.onFailure {
                message = it.message ?: "同步失败"
            }
        }
    }

    if (data.prefs.xuexitongRiskAcceptedAt == 0L) {
        XuexitongRiskConsent(
            onBack = onBack,
            onAccept = {
                viewModel.acceptXuexitongRisk()
                loginVisible = true
            }
        )
    } else {
        BackHandler(enabled = loginVisible) {
            loginVisible = false
        }
        Box(Modifier.fillMaxSize()) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .background(FlowBackground)
            ) {
                DetailTopBar(
                    title = "学习通桥接",
                    subtitle = "从 Pace 移植 · 本地只读 · 不抓取题目正文",
                    onBack = onBack
                )
                LazyColumn(
                    modifier = Modifier
                        .fillMaxSize()
                        .navigationBarsPadding(),
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 28.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    item {
                        BridgeStatusCard(
                            loggedIn = data.xuexitong.loggedIn,
                            nickname = data.xuexitong.nickname,
                            lastSyncAt = data.xuexitong.lastSyncAt,
                            assignments = data.xuexitong.importedAssignments,
                            exams = data.xuexitong.importedExams,
                            syncing = syncing,
                            onLogin = { loginVisible = true },
                            onSync = ::syncNow
                        )
                    }

                    if (message != null || warning != null) {
                        item {
                            SectionCard {
                                Column(Modifier.padding(14.dp)) {
                                    Text(
                                        text = message.orEmpty(),
                                        color = FlowAccentDeep,
                                        fontSize = 11.sp,
                                        lineHeight = 16.sp,
                                        fontWeight = FontWeight.Medium
                                    )
                                    warning?.let {
                                        Spacer(Modifier.height(5.dp))
                                        Text(
                                            text = it,
                                            color = FlowCoralDeep,
                                            fontSize = 10.sp,
                                            lineHeight = 15.sp
                                        )
                                    }
                                }
                            }
                        }
                    }

                    item {
                        SectionTitleRow(title = "它会抓取什么")
                        Spacer(Modifier.height(12.dp))
                        SectionCard {
                            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                                ScopeRow(R.drawable.ic_check, "会抓取", "考试/作业名称、课程名称、截止日期与时间、考试时间与考场", FlowMintDeep, FlowMintSoft)
                                ScopeRow(R.drawable.ic_close, "不会抓取", "作业正文、题目、附件、答案，也不会生成或保存 PDF", FlowCoralDeep, FlowCoralSoft)
                                ScopeRow(R.drawable.ic_lock, "不会上传", "所有请求由手机直连 chaoxing.com；LUMEN 没有服务器，密码也不落盘", FlowAccentDeep, FlowAccentSoft)
                            }
                        }
                    }

                    item {
                        SectionCard {
                            Column(Modifier.padding(16.dp)) {
                                Text(
                                    text = "实现说明",
                                    color = FlowInk,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                                Spacer(Modifier.height(5.dp))
                                Text(
                                    text = "Pace 项目实际使用的是 WebView 登录 + OkHttp 直连学习通，不是独立 MCP Server。LUMEN 原样移植了这条本地只读链路，并把解析范围收窄到标题、课程与截止时间。登录态用 Android Keystore 加密保存在本机。",
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp,
                                    lineHeight = 16.sp
                                )
                                if (data.xuexitong.loggedIn) {
                                    Spacer(Modifier.height(12.dp))
                                    Text(
                                        text = "断开学习通连接",
                                        color = FlowCoral,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(8.dp))
                                            .background(FlowCoralSoft)
                                            .clickable(role = Role.Button) {
                                                viewModel.signOutXuexitong()
                                                message = null
                                                warning = null
                                            }
                                            .padding(horizontal = 10.dp, vertical = 7.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }

            if (loginVisible) {
                ChaoxingLoginOverlay(
                    onCancel = { loginVisible = false },
                    onLoggedIn = {
                        loginVisible = false
                        viewModel.onXuexitongLoginSuccess()
                        syncNow()
                    }
                )
            }
        }
    }
}

@Composable
private fun BridgeStatusCard(
    loggedIn: Boolean,
    nickname: String,
    lastSyncAt: Long,
    assignments: Int,
    exams: Int,
    syncing: Boolean,
    onLogin: () -> Unit,
    onSync: () -> Unit
) {
    SectionCard {
        Column(Modifier.padding(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(44.dp)
                        .background(
                            if (loggedIn) FlowMintSoft else FlowAccentSoft,
                            RoundedCornerShape(14.dp)
                        ),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        painter = painterResource(if (loggedIn) R.drawable.ic_check else R.drawable.ic_lock),
                        contentDescription = null,
                        tint = if (loggedIn) FlowMintDeep else FlowAccentDeep,
                        modifier = Modifier.size(22.dp)
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = if (loggedIn) "已连接${if (nickname.isBlank()) "学习通" else " · $nickname"}" else "尚未连接学习通",
                        color = FlowInk,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Text(
                        text = if (lastSyncAt > 0) {
                            "上次同步 " + SimpleDateFormat("MM-dd HH:mm", Locale.CHINA).format(Date(lastSyncAt))
                        } else if (loggedIn) {
                            "已保存登录态，尚未同步"
                        } else {
                            "在应用内 WebView 登录，密码不交给 LUMEN"
                        },
                        color = FlowInkSecondary,
                        fontSize = 10.sp,
                        lineHeight = 15.sp
                    )
                }
            }

            if (loggedIn) {
                Spacer(Modifier.height(14.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    MiniStat("$assignments", "上次新增作业", Modifier.weight(1f))
                    MiniStat("$exams", "上次新增考试", Modifier.weight(1f))
                }
            }

            Spacer(Modifier.height(16.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (loggedIn) {
                    Text(
                        text = if (syncing) "同步中…" else "立即同步",
                        color = Color.White,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (syncing) FlowInkTertiary else FlowAccent)
                            .clickable(enabled = !syncing, role = Role.Button, onClick = onSync)
                            .padding(vertical = 11.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                    Text(
                        text = "重新登录",
                        color = FlowAccentDeep,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(FlowAccentSoft)
                            .clickable(role = Role.Button, onClick = onLogin)
                            .padding(vertical = 11.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                } else {
                    Text(
                        text = "在应用内登录学习通",
                        color = Color.White,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(FlowAccent)
                            .clickable(role = Role.Button, onClick = onLogin)
                            .padding(vertical = 11.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                }
            }
        }
    }
}

@Composable
private fun MiniStat(value: String, label: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(FlowBackground)
            .padding(vertical = 10.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(value, color = FlowInk, fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Text(label, color = FlowInkSecondary, fontSize = 9.sp)
    }
}

@Composable
private fun ScopeRow(iconRes: Int, title: String, body: String, color: Color, soft: Color) {
    Row(verticalAlignment = Alignment.Top) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .background(soft, RoundedCornerShape(9.dp)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                painter = painterResource(iconRes),
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(15.dp)
            )
        }
        Spacer(Modifier.width(9.dp))
        Column {
            Text(title, color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Text(body, color = FlowInkSecondary, fontSize = 10.sp, lineHeight = 15.sp)
        }
    }
}

@Composable
private fun XuexitongRiskConsent(onBack: () -> Unit, onAccept: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "连接学习通之前",
            subtitle = "第三方平台 · 只读 · 仅本机",
            onBack = onBack
        )
        Column(
            modifier = Modifier
                .weight(1f)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            SectionCard {
                Column(Modifier.padding(18.dp)) {
                    Text(
                        text = "LUMEN 与超星学习通没有关联、合作或授权关系。",
                        color = FlowInk,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = "这是从 Pace 项目移植的本地只读桥接，用于把考试/作业名称、课程与截止时间拉进你的时间线。它不会提交作业、不会签到、不会刷课，也不会抓取题目正文或 PDF。",
                        color = FlowInkSecondary,
                        fontSize = 11.sp,
                        lineHeight = 17.sp
                    )
                }
            }
            RiskPoint("只在本机处理", "登录在 WebView 内完成，Cookie 加密保存在本机，数据不经过 LUMEN 服务器。", FlowAccentDeep, FlowAccentSoft)
            RiskPoint("可能触发风控", "学习通接口和风控策略由第三方控制；登录失效或页面改版都可能导致同步失败。", FlowCoralDeep, FlowCoralSoft)
            RiskPoint("仅限本人账号", "请只用于自己的账号，不批量抓取、不代登录、不共享会话。", FlowMintDeep, FlowMintSoft)
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    text = "暂不使用",
                    color = FlowInkSecondary,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(12.dp))
                        .background(FlowSurface)
                        .border(1.dp, FlowDivider, RoundedCornerShape(12.dp))
                        .clickable(role = Role.Button, onClick = onBack)
                        .padding(vertical = 11.dp),
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center
                )
                Text(
                    text = "理解并继续",
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(12.dp))
                        .background(FlowAccent)
                        .clickable(role = Role.Button, onClick = onAccept)
                        .padding(vertical = 11.dp),
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center
                )
            }
            Spacer(Modifier.height(28.dp))
        }
    }
}

@Composable
private fun RiskPoint(title: String, body: String, color: Color, soft: Color) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(FlowSurface)
            .border(1.dp, FlowDivider, RoundedCornerShape(16.dp))
            .padding(14.dp),
        verticalAlignment = Alignment.Top
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .background(soft, RoundedCornerShape(9.dp)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                painter = painterResource(R.drawable.ic_info),
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(15.dp)
            )
        }
        Spacer(Modifier.width(9.dp))
        Column {
            Text(title, color = FlowInk, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text(body, color = FlowInkSecondary, fontSize = 10.sp, lineHeight = 15.sp)
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun ChaoxingLoginOverlay(
    onCancel: () -> Unit,
    onLoggedIn: () -> Unit
) {
    var loading by remember { mutableStateOf(true) }
    var reloadKey by remember { mutableIntStateOf(0) }
    var completed by remember { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { context ->
                WebView(context).apply {
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    settings.useWideViewPort = true
                    settings.loadWithOverviewMode = true
                    settings.textZoom = 100
                    settings.userAgentString =
                        "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
                            "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"
                    settings.setSupportZoom(true)
                    settings.builtInZoomControls = true
                    settings.displayZoomControls = false
                    val web = this
                    CookieManager.getInstance().apply {
                        setAcceptCookie(true)
                        setAcceptThirdPartyCookies(web, true)
                    }
                    webViewClient = object : WebViewClient() {
                        override fun onPageFinished(view: WebView, url: String) {
                            loading = false
                            runCatching {
                                view.evaluateJavascript(
                                    "(function(){" +
                                        "var doc=document.documentElement;" +
                                        "var sw=Math.max(doc.scrollWidth, document.body?document.body.scrollWidth:0);" +
                                        "var vw=window.innerWidth||360;" +
                                        "if(sw>vw*1.02){doc.style.zoom=(vw/sw).toFixed(3);}" +
                                        "})()",
                                    null
                                )
                            }
                            val cookie = CookieManager.getInstance()
                                .getCookie("https://i.chaoxing.com/")
                            val looksLikeLoginPage = url.contains("/mlogin") ||
                                url.contains("/login") ||
                                url.contains("passport2.chaoxing.com")
                            if (!completed && !looksLikeLoginPage && cookie?.contains("_uid=") == true) {
                                completed = true
                                onLoggedIn()
                            }
                        }
                    }
                    loadUrl(XuexitongStore.LOGIN_URL)
                }
            },
            update = { web ->
                if (reloadKey > 0) web.loadUrl(XuexitongStore.LOGIN_URL)
            },
            onRelease = { web ->
                web.stopLoading()
                web.destroy()
            }
        )

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .background(FlowSurface.copy(alpha = 0.96f))
                .padding(horizontal = 14.dp, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .background(FlowBackground)
                    .clickable(role = Role.Button, onClick = onCancel),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    painter = painterResource(R.drawable.ic_close),
                    contentDescription = "关闭",
                    tint = FlowInk,
                    modifier = Modifier.size(18.dp)
                )
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = "登录学习通",
                    color = FlowInk,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold
                )
                Text(
                    text = if (loading) "正在加载学习通…" else "登录完成后会自动同步，只抓取标题、课程和截止时间",
                    color = FlowInkSecondary,
                    fontSize = 9.sp
                )
            }
            Text(
                text = "刷新",
                color = FlowAccentDeep,
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(FlowAccentSoft)
                    .clickable(role = Role.Button) { reloadKey += 1 }
                    .padding(horizontal = 9.dp, vertical = 6.dp)
            )
        }
    }
}
