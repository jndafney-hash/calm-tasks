package com.calmtasks.calm_tasks

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * After a restart, an app update, or a clock or time zone change: set the reminders again and redraw the widgets.
 */
class SystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Exported for the system; anything else is ignored.
        if (intent.action !in SYSTEM_ACTIONS) return
        val pending = goAsync()
        Thread {
            try {
                Widgets.refreshAll(context)
            } finally {
                pending.finish()
            }
        }.start()
    }

    companion object {
        private val SYSTEM_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
        )
    }
}
