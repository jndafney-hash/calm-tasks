package com.calmtasks.calm_tasks

import android.content.Context
import android.content.Intent
import android.graphics.Paint
import android.text.format.DateFormat
import android.widget.RemoteViews
import android.widget.RemoteViewsService

class TodayWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        Factory(applicationContext, DayNav.widgetId(intent))

    private class Factory(private val context: Context, private val widgetId: Int) : RemoteViewsFactory {
        private var tasks: List<WidgetTask> = emptyList()
        private var style: WidgetStyle? = null
        private val density = context.resources.displayMetrics.density

        override fun onCreate() {}
        override fun onDestroy() {}
        override fun onDataSetChanged() {
            val s = DayNav.state(context, widgetId)
            tasks = if (s.past) WidgetDb.day(context, s.day) else WidgetDb.today(context)
            style = WidgetStyle.load(context)
        }
        override fun getCount() = tasks.size
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = tasks.getOrNull(position)?.id ?: position.toLong()
        override fun hasStableIds() = true

        override fun getViewAt(position: Int): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_task_row)
            val t = tasks.getOrNull(position) ?: return views
            val s = style ?: WidgetStyle.load(context).also { style = it }
            s.rowBackground(views, R.id.row_bg)

            views.setTextViewText(R.id.row_title, t.title)
            views.setInt(
                R.id.row_title, "setPaintFlags",
                if (t.done) Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG else Paint.ANTI_ALIAS_FLAG,
            )
            views.setTextColor(
                R.id.row_title,
                if (t.done) s.muted else s.ink,
            )
            views.setImageViewBitmap(R.id.row_check, WidgetArt.check(t.done, s, density))
            views.setContentDescription(
                R.id.row_check,
                context.getString(if (t.done) R.string.widget_mark_not_done else R.string.widget_mark_done),
            )

            val time = when {
                t.overdue -> context.getString(R.string.widget_overdue)
                t.dueMinutes != null -> formatTime(t.dueMinutes)
                else -> null
            }
            views.setTextViewText(R.id.row_time, time ?: "")
            views.setViewVisibility(R.id.row_time, if (time == null || t.done) android.view.View.GONE else android.view.View.VISIBLE)
            views.setTextColor(
                R.id.row_time,
                if (t.overdue) s.overdue else s.accent,
            )

            if (t.color != null) {
                views.setViewVisibility(R.id.row_dot, android.view.View.VISIBLE)
                views.setInt(R.id.row_dot, "setColorFilter", t.color)
            } else {
                views.setViewVisibility(R.id.row_dot, android.view.View.GONE)
            }

            views.setOnClickFillInIntent(
                R.id.row_root,
                Intent().putExtra(TodayWidgetProvider.EXTRA_TASK_ID, t.id),
            )
            return views
        }

        private fun formatTime(minutes: Int): String {
            val h = minutes / 60
            val m = minutes % 60
            return if (DateFormat.is24HourFormat(context)) {
                "%02d:%02d".format(h, m)
            } else {
                val h12 = if (h % 12 == 0) 12 else h % 12
                "%d:%02d %s".format(h12, m, if (h < 12) "AM" else "PM")
            }
        }
    }
}
