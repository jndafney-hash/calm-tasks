package com.calmtasks.calm_tasks

import android.content.Context
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit

/**
 * Battery alerts (build 340): devices paired with Calm Companion whose
 * low/full alert is on. About every 15 minutes Android asks each one for
 * its report on the local network (plain HTTP to its own address, with its
 * pairing token) and posts a notification when it drops to the chosen
 * level or reaches 100 %. Nothing goes online; the token is never logged.
 */
object BatteryWatch {
    private const val PREFS = "battery_watch"
    private const val WORK = "battery-watch"
    private const val KEEP_SEC = 6 * 3600L

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** {"<id>": {"i","n","h","p","t","low","full"}} */
    private fun watches(ctx: Context) = JSONObject(prefs(ctx).getString("watches", "{}") ?: "{}")

    /** {"<id>": {"lowSent", "fullSent", "h": [[sec, pct, 0/1], ...]}} */
    private fun state(ctx: Context) = JSONObject(prefs(ctx).getString("state", "{}") ?: "{}")

    fun set(ctx: Context, id: String, json: String?) {
        val w = watches(ctx)
        if (json == null) w.remove(id) else w.put(id, JSONObject(json))
        prefs(ctx).edit().putString("watches", w.toString()).apply()
        schedule(ctx)
    }

    fun samples(ctx: Context, id: String): String =
        state(ctx).optJSONObject(id)?.optJSONArray("h")?.toString() ?: "[]"

    fun schedule(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        if (watches(ctx).length() == 0) {
            wm.cancelUniqueWork(WORK)
            return
        }
        val req = PeriodicWorkRequestBuilder<BatteryWatchWorker>(15, TimeUnit.MINUTES)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        wm.enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, req)
    }

    fun check(ctx: Context) {
        val w = watches(ctx)
        val st = state(ctx)
        val now = System.currentTimeMillis() / 1000
        for (id in w.keys()) {
            val x = w.optJSONObject(id) ?: continue
            val bat = fetch(x.optString("h"), x.optInt("p"), x.optString("t")) ?: continue
            if (!bat.has("percent")) continue
            val pct = bat.optDouble("percent").toInt().coerceIn(0, 100)
            val charging = bat.optBoolean("charging")
            val s = st.optJSONObject(id) ?: JSONObject()
            // Keep the last 6 hours for the app's chart and time left.
            val old = s.optJSONArray("h") ?: JSONArray()
            val h = JSONArray()
            for (i in 0 until old.length()) {
                val e = old.optJSONArray(i) ?: continue
                if (now - e.optLong(0) < KEEP_SEC) h.put(e)
            }
            h.put(JSONArray().put(now).put(pct).put(if (charging) 1 else 0))
            s.put("h", h)
            val name = x.optString("n", "Your device")
            val low = x.optInt("low", -1)
            if (low > 0) {
                if (!charging && pct <= low && !s.optBoolean("lowSent")) {
                    post(ctx, id, "🔋 $name is at $pct%", "Plug it in before your next session.")
                    s.put("lowSent", true)
                } else if (charging || pct > low + 5) {
                    s.put("lowSent", false)
                }
            }
            if (x.optBoolean("full")) {
                if (pct >= 100 && !s.optBoolean("fullSent")) {
                    post(ctx, id, "⚡ $name is full", "100% · you can unplug it.")
                    s.put("fullSent", true)
                } else if (pct < 95) {
                    s.put("fullSent", false)
                }
            }
            st.put(id, s)
        }
        // Forget state for devices no longer watched.
        val keys = st.keys().asSequence().toList()
        for (k in keys) if (!w.has(k)) st.remove(k)
        prefs(ctx).edit().putString("state", st.toString()).apply()
    }

    private fun post(ctx: Context, id: String, title: String, text: String) {
        try {
            Reminders.ensureChannel(ctx)
            val nid = 7_400_000 + (id.hashCode() and 0xFFFF)
            val n = NotificationCompat.Builder(ctx, Reminders.CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(MainActivity.notifyOpen(ctx, nid, null))
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(nid, n)
        } catch (_: SecurityException) {
        }
    }

    /** The report's "battery" object, or null if it didn't answer. */
    private fun fetch(host: String, port: Int, token: String): JSONObject? {
        if (host.isEmpty() || port <= 0 || token.isEmpty()) return null
        return try {
            val c = URL("http", host, port, "/v1/report").openConnection() as HttpURLConnection
            c.connectTimeout = 4_000
            c.readTimeout = 15_000
            c.setRequestProperty("Authorization", "Bearer $token")
            try {
                if (c.responseCode != 200) null
                else JSONObject(c.inputStream.bufferedReader().use { it.readText() }).optJSONObject("battery")
            } finally {
                c.disconnect()
            }
        } catch (_: Exception) {
            null
        }
    }
}

class BatteryWatchWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        BatteryWatch.check(applicationContext)
        Result.success()
    }
}
