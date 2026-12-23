package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews

/** "Today" home screen widget: a day's tasks (DayNav), tap to tick, + to add. */
class TodayWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context, id))
        manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)
    }

    override fun onDeleted(context: Context, ids: IntArray) = DayNav.forget(context, ids)

    override fun onReceive(context: Context, intent: Intent) {
        DayNav.handle(context, intent)?.let {
            redraw(context, it)
            return
        }
        if (intent.action == ACTION_TOGGLE) {
            val widgetId = DayNav.widgetId(intent)
            if (DayNav.state(context, widgetId).locked) {
                DayNav.setMenu(context, widgetId, true)
                redraw(context, widgetId)
                return
            }
            val taskId = intent.getLongExtra(EXTRA_TASK_ID, -1L)
            if (taskId >= 0) {
                val pending = goAsync()
                Thread {
                    try {
                        WidgetDb.toggle(context, taskId)
                        Widgets.refreshAll(context)
                    } finally {
                        pending.finish()
                    }
                }.start()
            }
            return
        }
        super.onReceive(context, intent)
    }

    companion object {
        const val ACTION_TOGGLE = "com.calmtasks.calm_tasks.TOGGLE_TASK"
        const val EXTRA_TASK_ID = "task_id"

        /** Redraw every placed widget from the database. */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
            if (ids.isEmpty()) return
            for (id in ids) manager.updateAppWidget(id, build(context, id))
            manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)
        }

        private fun redraw(context: Context, widgetId: Int) {
            val manager = AppWidgetManager.getInstance(context)
            manager.updateAppWidget(widgetId, build(context, widgetId))
            manager.notifyAppWidgetViewDataChanged(intArrayOf(widgetId), R.id.widget_list)
        }

        private fun build(context: Context, widgetId: Int): RemoteViews {
            val state = DayNav.state(context, widgetId)
            val tasks = if (state.past) WidgetDb.day(context, state.day) else WidgetDb.today(context)
            val left = tasks.count { !it.done }
            val done = tasks.size - left
            val views = RemoteViews(context.packageName, R.layout.widget_today)
            val style = WidgetStyle.load(context)
            val density = context.resources.displayMetrics.density
            style.background(views)
            views.setTextColor(R.id.widget_title, style.ink)
            views.setTextColor(R.id.widget_subtitle, style.subtle)
            views.setTextColor(R.id.widget_empty, style.subtle)
            views.setInt(R.id.widget_add, "setBackgroundResource", 0)
            views.setImageViewBitmap(R.id.widget_add, WidgetArt.add(style, 44f, density))

            views.setTextViewText(
                R.id.widget_subtitle,
                when {
                    state.past -> listOfNotNull(
                        if (state.editing) context.getString(R.string.day_editing) else null,
                        if (tasks.isEmpty()) null else context.getString(R.string.day_tasks, done, left),
                    ).joinToString(" · ")
                    tasks.isEmpty() -> context.getString(R.string.widget_nothing)
                    left == 0 -> context.getString(R.string.widget_all_done)
                    else -> context.resources.getQuantityString(R.plurals.widget_left, left, left) +
                        if (done > 0) " · " + context.getString(R.string.widget_done, done) else ""
                },
            )

            val self = TodayWidgetProvider::class.java
            DayNav.bind(context, views, self, widgetId, state, style)
            views.setTextViewText(R.id.widget_title, DayNav.label(context, state, long = true))
            views.setTextViewText(
                R.id.widget_empty,
                context.getString(if (state.past) R.string.day_nothing else R.string.widget_empty),
            )
            // New tasks go on today, so + only shows there.
            views.setViewVisibility(R.id.widget_add, if (state.past) View.GONE else View.VISIBLE)

            val service = Intent(context, TodayWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            @Suppress("DEPRECATION")
            views.setRemoteAdapter(R.id.widget_list, service)
            views.setEmptyView(R.id.widget_list, R.id.widget_empty)

            // Rows tick themselves off through a broadcast back to us.
            val toggle = Intent(context, self).setAction(ACTION_TOGGLE)
                .setData(Uri.parse("calmtasks://toggle/$widgetId"))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            views.setPendingIntentTemplate(
                R.id.widget_list,
                PendingIntent.getBroadcast(
                    context, 0, toggle,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                ),
            )

            val open = LaunchKey.open(context)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(
                R.id.widget_header,
                if (state.past) {
                    DayNav.intent(context, self, widgetId, DayNav.TODAY)
                } else {
                    PendingIntent.getActivity(context, 1, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                },
            )
            val add = LaunchKey.open(context)
                .setAction(MainActivity.ACTION_QUICK_ADD)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(
                R.id.widget_add,
                PendingIntent.getActivity(context, 2, add, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
            )
            return views
        }
    }
}
