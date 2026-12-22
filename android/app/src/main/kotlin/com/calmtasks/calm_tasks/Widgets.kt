package com.calmtasks.calm_tasks

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent

/** Everything that follows the database: all widgets and the reminders. */
object Widgets {
    const val ACTION_MIDNIGHT = "com.calmtasks.calm_tasks.MIDNIGHT"

    fun refreshAll(context: Context) {
        val app = context.applicationContext
        TodayWidgetProvider.refreshAll(app)
        CalendarWidgetProvider.refreshAll(app)
        WaterWidgetProvider.refreshAll(app)
        HabitsWidgetProvider.refreshAll(app)
        Reminders.schedule(app)
        scheduleMidnight(app)
    }

    /** Wakes [SystemReceiver] just after midnight so "today" moves on. */
    private fun scheduleMidnight(context: Context) {
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        val at = Dates.addDays(Dates.today(), 1).timeInMillis + 60_000L
        val pi = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, SystemReceiver::class.java).setAction(ACTION_MIDNIGHT),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.set(AlarmManager.RTC, at, pi)
    }
}
