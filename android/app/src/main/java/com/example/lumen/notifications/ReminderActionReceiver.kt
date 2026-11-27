package com.example.lumen.notifications

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.example.lumen.data.LumenRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class ReminderActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val appContext = context.applicationContext
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val repository = LumenRepository(appContext)
                when (intent.action) {
                    NotificationScheduler.ACTION_COMPLETE_ASSIGNMENT -> {
                        val id = intent.getStringExtra(NotificationScheduler.EXTRA_ITEM_ID).orEmpty()
                        repository.update { current ->
                            current.copy(
                                assignments = current.assignments.map {
                                    if (it.id == id) {
                                        it.copy(done = true, updatedAt = System.currentTimeMillis())
                                    } else {
                                        it
                                    }
                                }
                            )
                        }
                    }
                    NotificationScheduler.ACTION_MARK_NOTICE_READ -> {
                        val id = intent.getStringExtra(NotificationScheduler.EXTRA_ITEM_ID).orEmpty()
                        repository.update { current ->
                            current.copy(
                                notices = current.notices.map {
                                    if (it.id == id) it.copy(read = true) else it
                                }
                            )
                        }
                    }
                }
                val notificationId = intent.getIntExtra(NotificationScheduler.EXTRA_NOTIFICATION_ID, 0)
                NotificationScheduler.cancelNotification(appContext, notificationId)
                NotificationScheduler.sync(appContext, repository.snapshot())
            } finally {
                pending.finish()
            }
        }
    }
}
