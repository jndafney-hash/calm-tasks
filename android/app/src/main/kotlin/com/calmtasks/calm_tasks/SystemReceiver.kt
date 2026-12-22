package com.calmtasks.calm_tasks

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * After a restart, an app update, a clock or time zone change, and at
 * midnight: set the reminders again and redraw the widgets.
 */
class SystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        Thread {
            try {
                Widgets.refreshAll(context)
            } finally {
                pending.finish()
            }
        }.start()
    }
}
