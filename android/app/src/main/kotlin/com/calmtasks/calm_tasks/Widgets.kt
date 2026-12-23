package com.calmtasks.calm_tasks

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.BroadcastReceiver
import android.content.Intent
import java.security.MessageDigest
import java.util.UUID

/** Everything that follows the database: all widgets and the reminders. */
object Widgets {
    const val ACTION_MIDNIGHT = "com.calmtasks.calm_tasks.MIDNIGHT"

    fun refreshAll(context: Context) {
        val app = context.applicationContext
        TodayWidgetProvider.refreshAll(app)
        CalendarWidgetProvider.refreshAll(app)
        WaterWidgetProvider.refreshAll(app)
        HabitsWidgetProvider.refreshAll(app)
        FoodWidgetProvider.refreshAll(app)
        PlantWidgetProvider.refreshAll(app)
        VibeWidgetProvider.refreshAll(app)
        Reminders.schedule(app)
        scheduleMidnight(app)
    }

    /** Wakes [SystemReceiver] just after midnight so "today" moves on. */
    private fun scheduleMidnight(context: Context) {
        val am = context.getSystemService(AlarmManager::class.java) ?: return
        val at = Dates.addDays(Dates.today(), 1).timeInMillis + 60_000L
        val pi = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, MidnightReceiver::class.java).setAction(ACTION_MIDNIGHT),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.set(AlarmManager.RTC, at, pi)
    }
}

/** The midnight redraw (not exported: only our own alarm can send it). */
class MidnightReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Widgets.ACTION_MIDNIGHT) return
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

/**
 * The app's own widgets and notifications open it with an action (quick
 * add, open a task, log a habit). MainActivity has to be reachable by the
 * launcher, so any other app could send those too: each of ours carries
 * a random key only this app knows, and actions without it are ignored.
 */
object LaunchKey {
    private const val EXTRA = "com.calmtasks.calm_tasks.LAUNCH_KEY"

    @Volatile
    private var cached: String? = null

    private fun key(context: Context): String = cached ?: synchronized(this) {
        cached ?: run {
            val prefs = context.applicationContext.getSharedPreferences("launch", Context.MODE_PRIVATE)
            val k = prefs.getString("key", null)
                ?: UUID.randomUUID().toString().also { prefs.edit().putString("key", it).apply() }
            cached = k
            k
        }
    }

    /** An intent that opens the app, carrying the key. */
    fun open(context: Context): Intent =
        Intent(context, MainActivity::class.java).putExtra(EXTRA, key(context))

    fun trusted(context: Context, intent: Intent?): Boolean {
        val given = try {
            intent?.getStringExtra(EXTRA)
        } catch (_: RuntimeException) {
            null // Malformed extras from another app.
        } ?: return false
        return MessageDigest.isEqual(given.toByteArray(), key(context).toByteArray())
    }
}
