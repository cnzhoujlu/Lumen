package com.example.lumen.notifications

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.example.lumen.data.LumenRepository

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val appContext = context.applicationContext
        val data = runCatching { LumenRepository(appContext).snapshot() }.getOrNull() ?: return
        if (!data.prefs.notifications.restoreAfterBoot) return
        NotificationScheduler.sync(appContext, data)
    }
}
