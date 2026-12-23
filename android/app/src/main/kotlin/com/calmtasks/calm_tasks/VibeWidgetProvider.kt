package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.graphics.Typeface
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

/**
 * Vibe code widget: up to four projects from pref.vibe_widget (written by
 * the app, lib/data/vibe_sync.dart writeVibeWidget), each with its light
 * (red blocked, yellow waiting on you, green moving) and what's going on.
 * Tap a row to open that project. Nothing moves.
 */
class VibeWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = build(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }

    companion object {
        private val ROWS = intArrayOf(R.id.vibe_row_0, R.id.vibe_row_1, R.id.vibe_row_2, R.id.vibe_row_3)

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, VibeWidgetProvider::class.java))
            if (ids.isEmpty()) return
            val views = build(context)
            for (id in ids) manager.updateAppWidget(id, views)
        }

        private fun color(s: String): Int = when (s) {
            "red" -> 0xFFD9534F.toInt()
            "yellow" -> 0xFFE0A526.toInt()
            else -> 0xFF3DA35D.toInt()
        }

        private fun build(context: Context): RemoteViews {
            val style = WidgetStyle.load(context)
            val views = RemoteViews(context.packageName, R.layout.widget_vibe)
            style.background(views)
            views.setTextColor(R.id.vibe_title, style.muted)
            val rows = try {
                JSONArray(WidgetStyle.readSetting(context, "pref.vibe_widget") ?: "[]")
            } catch (_: Exception) {
                JSONArray()
            }
            for ((i, rowId) in ROWS.withIndex()) {
                val o = rows.optJSONObject(i)
                if (o == null) {
                    if (i == 0) {
                        views.setViewVisibility(rowId, View.VISIBLE)
                        views.setTextColor(rowId, style.muted)
                        views.setTextViewText(rowId, "No vibe code projects yet")
                    } else {
                        views.setViewVisibility(rowId, View.GONE)
                    }
                    continue
                }
                val text = SpannableStringBuilder()
                text.append("● ", ForegroundColorSpan(color(o.optString("s"))), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                text.append(o.optString("n"), StyleSpan(Typeface.BOLD), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                val t = o.optString("t")
                if (t.isNotEmpty()) {
                    text.append("  ")
                    text.append(t, ForegroundColorSpan(style.muted), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                views.setViewVisibility(rowId, View.VISIBLE)
                views.setTextColor(rowId, style.ink)
                views.setTextViewText(rowId, text)
                val id = o.optLong("id", -1L)
                if (id >= 0) {
                    val open = LaunchKey.open(context)
                        .setAction(MainActivity.ACTION_OPEN_PROJECT)
                        .putExtra(MainActivity.EXTRA_PROJECT, id)
                    val pi = PendingIntent.getActivity(
                        context, 700 + i, open,
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                    )
                    views.setOnClickPendingIntent(rowId, pi)
                }
            }
            return views
        }
    }
}
