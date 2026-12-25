package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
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
 * Build bells (build 263): builds you rang the 🔔 on. While any are left,
 * Android checks the repos' public CI runs about every 15 minutes (only
 * with a network) and posts a notification when one finishes. Reads the
 * public GitHub API only: no login, nothing personal sent.
 */
object BuildBell {
    private const val PREFS = "build_bell"
    private const val KEY = "watches"
    private const val WORK = "build-bell"

    /** [{"r": "owner/repo", "b": 263, "n": "Calm Tasks"}] */
    fun get(ctx: Context): String =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]"

    fun set(ctx: Context, json: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, json).apply()
        schedule(ctx)
    }

    fun schedule(ctx: Context) {
        val wm = WorkManager.getInstance(ctx)
        if (JSONArray(get(ctx)).length() == 0) {
            wm.cancelUniqueWork(WORK)
            return
        }
        val req = PeriodicWorkRequestBuilder<BuildBellWorker>(15, TimeUnit.MINUTES)
            .setConstraints(
                Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build(),
            )
            .build()
        wm.enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, req)
    }

    /** Same id for the same build, so the app and the worker never post twice. */
    fun idFor(repo: String, build: Int): Int = 7_300_000 + ((repo.hashCode() * 31 + build) and 0xFFFF)

        fun notify(ctx: Context, name: String, build: Int, ok: Boolean, repo: String, last: Boolean = false) {
        try {
            Reminders.ensureChannel(ctx)
            // Build 334: opens that app's test (or its page if it failed).
            val open = MainActivity.notifyOpen(
                ctx,
                idFor(repo, build),
                (if (ok) "vibe_build:" else "vibe_fail:") + "$repo|$build",
            )
                        val title = if (!ok) "❌ $name $build failed" else if (last) "✅ $name $build is done: all planned builds are in" else "✅ $name $build is done"
            val text = if (ok) "Update or test it when you're ready." else "Open Calm Tasks to tell Claude."
            val n = NotificationCompat.Builder(ctx, Reminders.CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            NotificationManagerCompat.from(ctx).notify(idFor(repo, build), n)
        } catch (_: SecurityException) {
        }
    }

    /** Checks every watch once; returns the ones still waiting. */
    fun check(ctx: Context) {
        val list = JSONArray(get(ctx))
        val left = JSONArray()
        val runs = HashMap<String, JSONArray?>()
        for (i in 0 until list.length()) {
            val w = list.optJSONObject(i) ?: continue
            val repo = w.optString("r")
            val build = w.optInt("b")
            if (!repo.contains('/') || build <= 0) continue
            val r = runs.getOrPut(repo) { fetch(repo) }
            var done: JSONObject? = null
            if (r != null) {
                for (j in 0 until r.length()) {
                    val run = r.optJSONObject(j) ?: continue
                                        if (run.optInt("run_number") == build &&
                        run.optString("status") == "completed" &&
                        run.optString("head_branch") == "main"
                    ) done = run
                }
            }
            if (done == null) {
                left.put(w)
            } else {
                                notify(ctx, w.optString("n", repo), build, done.optString("conclusion") == "success", repo, w.optString("a") == "last")
            }
        }
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, left.toString()).apply()
        if (left.length() == 0) WorkManager.getInstance(ctx).cancelUniqueWork(WORK)
    }

    private fun fetch(repo: String): JSONArray? = try {
        val c = URL("https://api.github.com/repos/$repo/actions/runs?per_page=20").openConnection() as HttpURLConnection
        c.connectTimeout = 10_000
        c.readTimeout = 15_000
        c.setRequestProperty("Accept", "application/vnd.github+json")
        c.setRequestProperty("User-Agent", "CalmTasks")
        if (c.responseCode == 200) {
            JSONObject(c.inputStream.bufferedReader().readText()).optJSONArray("workflow_runs")
        } else {
            null
        }
    } catch (_: Exception) {
        null
    }
}

class BuildBellWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        BuildBell.check(applicationContext)
        Result.success()
    }
}
