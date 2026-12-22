package com.calmtasks.calm_tasks

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * Focus timer (channel `calm_tasks/focus`). The Dart side keeps the time;
 * this shows it: a quiet ongoing notification counting down (Android
 * draws the countdown itself, so nothing runs here), and an alarm that
 * says "done" at the end even if the app is closed.
 */
object Focus {
    private const val CHANNEL_RUNNING = "focus"
    private const val NOTE_ID = 880_000_001
    private const val DONE_ID = 880_000_002
    const val ACTION_DONE = "com.calmtasks.calm_tasks.FOCUS_DONE"
    const val EXTRA_TITLE = "title"
    const val EXTRA_TEXT = "text"

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = context.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_RUNNING) != null) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_RUNNING, "Focus timer", NotificationManager.IMPORTANCE_LOW)
                .apply {
                    description = "Shows the focus timer while it runs."
                    setShowBadge(false)
                },
        )
    }

    private fun allowed(context: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
        PackageManager.PERMISSION_GRANTED

    private fun openApp(context: Context): PendingIntent {
        val i = Intent(context, MainActivity::class.java)
            .setAction(ACTION_OPEN_FOCUS)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context, NOTE_ID, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun doneIntent(context: Context, title: String, text: String, flags: Int): PendingIntent? {
        val i = Intent(context, FocusReceiver::class.java)
            .setAction(ACTION_DONE)
            .putExtra(EXTRA_TITLE, title)
            .putExtra(EXTRA_TEXT, text)
        return PendingIntent.getBroadcast(context, DONE_ID, i, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    /**
     * Shows [title] counting down to [endAt] (or, paused, [pausedText]),
     * and sets the "done" alert ([doneTitle]/[doneText]) for [endAt].
     */
    @SuppressLint("MissingPermission")
    fun show(
        context: Context,
        title: String,
        endAt: Long?,
        pausedText: String?,
        doneTitle: String,
        doneText: String,
    ) {
        cancelAlarm(context)
        if (endAt != null) {
            val am = context.getSystemService(AlarmManager::class.java)
            val pi = doneIntent(context, doneTitle, doneText, PendingIntent.FLAG_UPDATE_CURRENT)!!
            val exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
            try {
                if (exact) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endAt, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endAt, pi)
                }
            } catch (_: SecurityException) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, endAt, pi)
            }
        }
        if (!allowed(context)) return
        ensureChannel(context)
        NotificationManagerCompat.from(context).cancel(DONE_ID)
        val b = NotificationCompat.Builder(context, CHANNEL_RUNNING)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ContextCompat.getColor(context, R.color.notification_accent))
            .setContentTitle(title)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
            .setContentIntent(openApp(context))
        if (endAt != null) {
            b.setWhen(endAt).setShowWhen(true).setUsesChronometer(true)
            if (Build.VERSION.SDK_INT >= 24) b.setChronometerCountDown(true)
        } else {
            b.setContentText(pausedText ?: "Paused")
        }
        NotificationManagerCompat.from(context).notify(NOTE_ID, b.build())
    }

    fun stop(context: Context) {
        cancelAlarm(context)
        NotificationManagerCompat.from(context).cancel(NOTE_ID)
    }

    private fun cancelAlarm(context: Context) {
        val pi = doneIntent(context, "", "", PendingIntent.FLAG_NO_CREATE) ?: return
        context.getSystemService(AlarmManager::class.java).cancel(pi)
        pi.cancel()
    }

    /** The end of a phase: replace the countdown with a gentle alert. */
    @SuppressLint("MissingPermission")
    fun done(context: Context, title: String, text: String) {
        NotificationManagerCompat.from(context).cancel(NOTE_ID)
        if (!allowed(context)) return
        Reminders.ensureChannel(context)
        val n = NotificationCompat.Builder(context, Reminders.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ContextCompat.getColor(context, R.color.notification_accent))
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(openApp(context))
            .build()
        NotificationManagerCompat.from(context).notify(DONE_ID, n)
    }

    const val CHANNEL = "calm_tasks/focus"
    const val ACTION_OPEN_FOCUS = "com.calmtasks.calm_tasks.OPEN_FOCUS"
}

class FocusReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Focus.ACTION_DONE) return
        Focus.done(
            context,
            intent.getStringExtra(Focus.EXTRA_TITLE) ?: "Focus done",
            intent.getStringExtra(Focus.EXTRA_TEXT) ?: "",
        )
    }
}
