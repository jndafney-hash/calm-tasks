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
 * The Clay bake timer (build 328), like the focus timer: a quiet ongoing
 * notification Android counts down by itself, and an alarm that says
 * "out of the oven" at the end even if the app is closed.
 */
object Bake {
    private const val CHANNEL_RUNNING = "bake"
    private const val NOTE_ID = 880_000_011
    private const val DONE_ID = 880_000_012
    const val ACTION_DONE = "com.calmtasks.calm_tasks.BAKE_DONE"
    const val EXTRA_TITLE = "title"
    const val EXTRA_TEXT = "text"

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = context.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_RUNNING) != null) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_RUNNING, "Bake timer", NotificationManager.IMPORTANCE_LOW)
                .apply {
                    description = "Shows the clay bake timer while it runs."
                    setShowBadge(false)
                },
        )
    }

    private fun allowed(context: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
        PackageManager.PERMISSION_GRANTED

    private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
        context, NOTE_ID,
        Intent(context, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun doneIntent(context: Context, title: String, text: String, flags: Int): PendingIntent? {
        val i = Intent(context, BakeReceiver::class.java)
            .setAction(ACTION_DONE)
            .putExtra(EXTRA_TITLE, title)
            .putExtra(EXTRA_TEXT, text)
        return PendingIntent.getBroadcast(context, DONE_ID, i, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    @SuppressLint("MissingPermission")
    fun show(context: Context, title: String, endAt: Long?, pausedText: String?, doneTitle: String, doneText: String) {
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
}

class BakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Bake.ACTION_DONE) return
        Bake.done(
            context,
            intent.getStringExtra(Bake.EXTRA_TITLE) ?: "Bake done",
            intent.getStringExtra(Bake.EXTRA_TEXT) ?: "",
        )
    }
}
