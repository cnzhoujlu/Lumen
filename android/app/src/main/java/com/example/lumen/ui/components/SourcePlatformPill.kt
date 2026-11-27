package com.example.lumen.ui.components

import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft

@Composable
fun SourcePlatformPill(
    label: String,
    packageName: String,
    modifier: Modifier = Modifier
) {
    if (label.isBlank()) return
    val context = LocalContext.current
    Text(
        text = label,
        color = FlowAccentDeep,
        fontSize = 9.sp,
        fontWeight = FontWeight.Medium,
        modifier = modifier
            .clip(CircleShape)
            .background(FlowAccentSoft)
            .clickable(role = Role.Button) {
                if (packageName.isBlank()) {
                    Toast.makeText(context, "来源：$label", Toast.LENGTH_SHORT).show()
                    return@clickable
                }
                val intent = context.packageManager.getLaunchIntentForPackage(packageName)
                if (intent == null) {
                    Toast.makeText(context, "未安装 $label", Toast.LENGTH_SHORT).show()
                } else {
                    runCatching {
                        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    }.onFailure {
                        Toast.makeText(context, "无法打开 $label", Toast.LENGTH_SHORT).show()
                    }
                }
            }
            .padding(horizontal = 7.dp, vertical = 3.dp)
    )
}
