package com.calmtasks.calm_tasks

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build

/**
 * Task reminders. The app's database is the truth: every change (app,
 * widget, boot) calls [schedule], which cancels what was set before and
 * sets alarms for the next [MAX] reminders still to come.
 */
object Reminders {
    const val CHANNEL_ID = "reminders"
    private const val PREFS = "reminders"
    private const val KEY_IDS = "scheduled"
    private const val SNOOZE = "snooze_"
    private const val MAX = 60
    const val SNOOZE_MINUTES = 10

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = context.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.reminders_channel),
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = context.getString(R.string.reminders_channel_description) },
        )
    }

    /** The alarm for one task: same intent each time, so it can be cancelled. */
    private fun alarmIntent(context: Context, taskId: Long, flags: Int): PendingIntent? {
        val intent = Intent(context, ReminderReceiver::class.java)
            .setAction(ReminderReceiver.ACTION_FIRE)
            .setData(Uri.parse("calmtasks://reminder/$taskId"))
            .putExtra(ReminderReceiver.EXTRA_TASK_ID, taskId)
        return PendingIntent.getBroadcast(context, taskId.toInt(), intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    @Synchronized
    fun schedule(context: Context) {
        val app = context.applicationContext
        val am = app.getSystemService(AlarmManager::class.java) ?: return
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        for (id in prefs.getStringSet(KEY_IDS, emptySet()) ?: emptySet()) {
            val taskId = id.toLongOrNull() ?: continue
            alarmIntent(app, taskId, PendingIntent.FLAG_NO_CREATE)?.let {
                am.cancel(it)
                it.cancel()
            }
        }

        val now = System.currentTimeMillis()
        val times = HashMap<Long, Long>()
        val open = WidgetDb.reminders(app)
        val openIds = open.map { it.id }.toSet()
        for (r in open) {
            val at = Dates.reminderAt(r.dueKey, r.dueMinutes, r.reminder)
            if (at > now) times[r.id] = at
        }
        // Snoozes win over the planned time; drop ones that are spent.
        val edit = prefs.edit()
        for ((key, value) in prefs.all) {
            if (!key.startsWith(SNOOZE)) continue
            val taskId = key.removePrefix(SNOOZE).toLongOrNull()
            val at = value as? Long
            if (taskId == null || at == null || at <= now || taskId !in openIds) {
                edit.remove(key)
            } else {
                times[taskId] = at
            }
        }

        val next = times.entries.sortedBy { it.value }.take(MAX)
        val exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
        for ((taskId, at) in next) {
            val pi = alarmIntent(app, taskId, PendingIntent.FLAG_UPDATE_CURRENT) ?: continue
            try {
                if (exact) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
                }
            } catch (e: SecurityException) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            }
        }
        edit.putStringSet(KEY_IDS, next.map { it.key.toString() }.toSet()).apply()
    }

    fun snooze(context: Context, taskId: Long) {
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putLong(SNOOZE + taskId, System.currentTimeMillis() + SNOOZE_MINUTES * 60_000L)
            .apply()
        schedule(context)
    }
}
