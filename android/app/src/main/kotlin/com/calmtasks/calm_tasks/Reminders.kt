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
    private const val KEY_HABITS = "scheduled_habits"
    /** Notification and alarm ids for habits sit above any task id. */
    const val HABIT_BASE = 900_000_000
    private const val SNOOZE = "snooze_"
    private const val MAX = 60
    private const val SNOOZE_INDEX = 99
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

    /**
     * The alarm for one of a task's reminders: same intent each time, so it
     * can be canceled. Index 0 keeps the old single-reminder form; the
     * others (and [SNOOZE_INDEX]) differ by data URI.
     */
    private fun alarmIntent(context: Context, taskId: Long, index: Int, flags: Int): PendingIntent? {
        val uri = if (index == 0) "calmtasks://reminder/$taskId" else "calmtasks://reminder/$taskId/r$index"
        val intent = Intent(context, ReminderReceiver::class.java)
            .setAction(ReminderReceiver.ACTION_FIRE)
            .setData(Uri.parse(uri))
            .putExtra(ReminderReceiver.EXTRA_TASK_ID, taskId)
        return PendingIntent.getBroadcast(context, taskId.toInt(), intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    /** A habit's alarm: one per habit, for the next day it's due and not done. */
    private fun habitIntent(context: Context, habitId: Long, flags: Int, dayKey: String = ""): PendingIntent? {
        val intent = Intent(context, ReminderReceiver::class.java)
            .setAction(ReminderReceiver.ACTION_HABIT)
            .setData(Uri.parse("calmtasks://habit/$habitId"))
            .putExtra(ReminderReceiver.EXTRA_HABIT_ID, habitId)
            .putExtra(ReminderReceiver.EXTRA_DAY, dayKey)
        return PendingIntent.getBroadcast(
            context, HABIT_BASE + habitId.toInt(), intent, flags or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun setAlarm(am: AlarmManager, at: Long, pi: PendingIntent) {
        val exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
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

    @Synchronized
    fun schedule(context: Context) {
        scheduleTasks(context)
        scheduleHabits(context)
    }

    private fun scheduleHabits(context: Context) {
        val app = context.applicationContext
        val am = app.getSystemService(AlarmManager::class.java) ?: return
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        for (id in prefs.getStringSet(KEY_HABITS, emptySet()) ?: emptySet()) {
            val habitId = id.toLongOrNull() ?: continue
            habitIntent(app, habitId, PendingIntent.FLAG_NO_CREATE)?.let {
                am.cancel(it)
                it.cancel()
            }
        }
        val now = System.currentTimeMillis()
        val today = Dates.today()
        val set = mutableSetOf<String>()
        for (h in HabitDb.withReminders(app)) {
            val minutes = h.reminderMinutes ?: continue
            // More times in the day (pref habit.reminders.<id>: "480,1200"):
            // one alarm for the next of them; firing schedules the next.
            val more = WidgetStyle.readSetting(app, "pref.habit.reminders.${h.id}")
                ?.split(',')?.mapNotNull { it.trim().toIntOrNull() } ?: emptyList()
            val times = (listOf(minutes) + more).filter { it in 0 until 24 * 60 }.distinct().sorted()
            var placed = false
            for (d in 0..7) {
                if (placed) break
                val day = Dates.addDays(today, d)
                val key = Dates.key(day)
                if (!h.dueOn(day) || h.doneOn(key)) continue
                for (m in times) {
                    val at = (day.clone() as java.util.Calendar)
                        .apply { add(java.util.Calendar.MINUTE, m) }.timeInMillis
                    if (at <= now) continue
                    val pi = habitIntent(app, h.id, PendingIntent.FLAG_UPDATE_CURRENT, key) ?: break
                    setAlarm(am, at, pi)
                    set += h.id.toString()
                    placed = true
                    break
                }
            }
        }
        prefs.edit().putStringSet(KEY_HABITS, set).apply()
    }

    private fun scheduleTasks(context: Context) {
        val app = context.applicationContext
        val am = app.getSystemService(AlarmManager::class.java) ?: return
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        // Saved as "taskId:index" (older versions: just "taskId").
        for (key in prefs.getStringSet(KEY_IDS, emptySet()) ?: emptySet()) {
            val taskId = key.substringBefore(':').toLongOrNull() ?: continue
            val index = key.substringAfter(':', "0").toIntOrNull() ?: 0
            alarmIntent(app, taskId, index, PendingIntent.FLAG_NO_CREATE)?.let {
                am.cancel(it)
                it.cancel()
            }
        }

        val now = System.currentTimeMillis()
        // (taskId, index) -> when
        val times = HashMap<Pair<Long, Int>, Long>()
        val open = WidgetDb.reminders(app)
        val openIds = open.map { it.id }.toSet()
        for (r in open) {
            val all = (listOf(r.reminder) + r.more).distinct().sortedDescending()
            for ((i, before) in all.withIndex()) {
                val at = Dates.reminderAt(r.dueKey, r.dueMinutes, before)
                if (at > now) times[r.id to i] = at
            }
        }
        // Snoozes are an extra alarm; drop ones that are spent.
        val edit = prefs.edit()
        for ((key, value) in prefs.all) {
            if (!key.startsWith(SNOOZE)) continue
            val taskId = key.removePrefix(SNOOZE).toLongOrNull()
            val at = value as? Long
            if (taskId == null || at == null || at <= now || taskId !in openIds) {
                edit.remove(key)
            } else {
                times[taskId to SNOOZE_INDEX] = at
            }
        }

        val next = times.entries.sortedBy { it.value }.take(MAX)
        for ((k, at) in next) {
            val pi = alarmIntent(app, k.first, k.second, PendingIntent.FLAG_UPDATE_CURRENT) ?: continue
            setAlarm(am, at, pi)
        }
        edit.putStringSet(KEY_IDS, next.map { "${it.key.first}:${it.key.second}" }.toSet()).apply()
    }

    fun snooze(context: Context, taskId: Long) {
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putLong(SNOOZE + taskId, System.currentTimeMillis() + SNOOZE_MINUTES * 60_000L)
            .apply()
        schedule(context)
    }
}
