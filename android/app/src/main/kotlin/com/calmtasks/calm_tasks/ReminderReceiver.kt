package com.calmtasks.calm_tasks

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.text.format.DateFormat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/** Shows a reminder, and handles its Done and Snooze buttons. */
class ReminderReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action in HABIT_ACTIONS) {
            onHabit(context, intent)
            return
        }
        val taskId = intent.getLongExtra(EXTRA_TASK_ID, -1L)
        if (taskId < 0) return
        val pending = goAsync()
        Thread {
            try {
                when (intent.action) {
                    ACTION_FIRE -> {
                        show(context, taskId)
                        Reminders.schedule(context)
                    }
                    ACTION_DONE -> {
                        NotificationManagerCompat.from(context).cancel(taskId.toInt())
                        WidgetDb.complete(context, taskId)
                        Widgets.refreshAll(context)
                    }
                    ACTION_SNOOZE -> {
                        NotificationManagerCompat.from(context).cancel(taskId.toInt())
                        Reminders.snooze(context, taskId)
                    }
                }
            } finally {
                pending.finish()
            }
        }.start()
    }

    @SuppressLint("MissingPermission")
    private fun show(context: Context, taskId: Long) {
        val task = WidgetDb.openTask(context, taskId) ?: return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) return
        Reminders.ensureChannel(context)

        val due = Dates.parse(task.dueKey)
        val today = Dates.today()
        val dayText = when (Dates.key(due)) {
            Dates.key(today) -> context.getString(R.string.reminder_today)
            Dates.key(Dates.addDays(today, 1)) -> context.getString(R.string.reminder_tomorrow)
            else -> Dates.format("EEE, MMM d", due)
        }
        val whenText = if (task.dueMinutes == null) dayText else {
            val t = Dates.midnight(due).apply { add(java.util.Calendar.MINUTE, task.dueMinutes) }
            dayText + " · " + DateFormat.getTimeFormat(context).format(t.time)
        }
        val text = listOfNotNull(whenText, task.listName).joinToString("  ·  ")

        val open = Intent(context, MainActivity::class.java)
            .setAction(MainActivity.ACTION_OPEN_TASK)
            .setData(Uri.parse("calmtasks://task/$taskId"))
            .putExtra(EXTRA_TASK_ID, taskId)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val n = NotificationCompat.Builder(context, Reminders.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ContextCompat.getColor(context, R.color.notification_accent))
            .setContentTitle(task.title)
            .setContentText(text)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context, taskId.toInt(), open,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
            .addAction(0, context.getString(R.string.reminder_done), button(context, ACTION_DONE, taskId))
            .addAction(
                0,
                context.getString(R.string.reminder_snooze, Reminders.SNOOZE_MINUTES),
                button(context, ACTION_SNOOZE, taskId),
            )
            .build()
        try {
            NotificationManagerCompat.from(context).notify(taskId.toInt(), n)
        } catch (e: SecurityException) {
            // Notifications turned off: nothing to show.
        }
    }

    private fun onHabit(context: Context, intent: Intent) {
        val habitId = intent.getLongExtra(EXTRA_HABIT_ID, -1L)
        val day = intent.getStringExtra(EXTRA_DAY)?.takeIf { it.isNotEmpty() } ?: WidgetDb.todayKey()
        if (habitId < 0) return
        val pending = goAsync()
        Thread {
            try {
                val notifyId = Reminders.HABIT_BASE + habitId.toInt()
                when (intent.action) {
                    ACTION_HABIT -> {
                        HabitDb.habit(context, habitId)?.let { showHabit(context, it, day) }
                        Reminders.schedule(context)
                    }
                    ACTION_HABIT_DONE, ACTION_HABIT_PLUS -> {
                        val h = HabitDb.habit(context, habitId)
                        if (h != null) {
                            HabitDb.log(context, h, day, plusOne = intent.action == ACTION_HABIT_PLUS)
                        }
                        val after = HabitDb.habit(context, habitId)
                        if (after != null && !after.doneOn(day)) {
                            showHabit(context, after, day, quiet = true)
                        } else {
                            NotificationManagerCompat.from(context).cancel(notifyId)
                        }
                        Widgets.refreshAll(context)
                    }
                }
            } finally {
                pending.finish()
            }
        }.start()
    }

    @SuppressLint("MissingPermission")
    private fun showHabit(context: Context, h: HabitRow, day: String, quiet: Boolean = false) {
        if (h.doneOn(day)) return
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) return
        Reminders.ensureChannel(context)
        val notifyId = Reminders.HABIT_BASE + h.id.toInt()
        val text = if (h.amount) {
            val unit = if (h.unit.isEmpty()) "" else " ${h.unit}"
            "${formatAmount(h.valueOn(day))} of ${formatAmount(h.target)}$unit so far"
        } else {
            context.getString(R.string.habit_reminder_text)
        }
        val open = Intent(context, MainActivity::class.java)
            .setAction(MainActivity.ACTION_OPEN_HABITS)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val b = NotificationCompat.Builder(context, Reminders.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ContextCompat.getColor(context, R.color.notification_accent))
            .setContentTitle(h.name)
            .setContentText(text)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setOnlyAlertOnce(quiet)
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    context, notifyId, open,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
        if (h.amount) {
            b.addAction(0, "+" + formatAmount(h.step) + if (h.unit.isEmpty()) "" else " " + h.unit, habitButton(context, ACTION_HABIT_PLUS, h.id, day))
        }
        b.addAction(0, context.getString(R.string.reminder_done), habitButton(context, ACTION_HABIT_DONE, h.id, day))
        try {
            NotificationManagerCompat.from(context).notify(notifyId, b.build())
        } catch (e: SecurityException) {
            // Notifications turned off: nothing to show.
        }
    }

    private fun habitButton(context: Context, action: String, habitId: Long, day: String): PendingIntent {
        val i = Intent(context, ReminderReceiver::class.java)
            .setAction(action)
            .setData(Uri.parse("calmtasks://habit/$habitId/$action"))
            .putExtra(EXTRA_HABIT_ID, habitId)
            .putExtra(EXTRA_DAY, day)
        return PendingIntent.getBroadcast(
            context, Reminders.HABIT_BASE + habitId.toInt(), i,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun button(context: Context, action: String, taskId: Long): PendingIntent {
        val i = Intent(context, ReminderReceiver::class.java)
            .setAction(action)
            .setData(Uri.parse("calmtasks://reminder/$taskId/$action"))
            .putExtra(EXTRA_TASK_ID, taskId)
        return PendingIntent.getBroadcast(
            context, taskId.toInt(), i,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        const val ACTION_FIRE = "com.calmtasks.calm_tasks.REMINDER"
        const val ACTION_DONE = "com.calmtasks.calm_tasks.REMINDER_DONE"
        const val ACTION_SNOOZE = "com.calmtasks.calm_tasks.REMINDER_SNOOZE"
        const val EXTRA_TASK_ID = "task_id"
        const val ACTION_HABIT = "com.calmtasks.calm_tasks.HABIT_REMINDER"
        const val ACTION_HABIT_DONE = "com.calmtasks.calm_tasks.HABIT_DONE"
        const val ACTION_HABIT_PLUS = "com.calmtasks.calm_tasks.HABIT_PLUS"
        const val EXTRA_HABIT_ID = "habit_id"
        const val EXTRA_DAY = "day"
        private val HABIT_ACTIONS = setOf(ACTION_HABIT, ACTION_HABIT_DONE, ACTION_HABIT_PLUS)
    }
}
