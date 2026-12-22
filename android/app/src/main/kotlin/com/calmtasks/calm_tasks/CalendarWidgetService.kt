package com.calmtasks.calm_tasks

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Paint
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import java.util.Calendar

/** Rows for the calendar widget's Day and Week views. */
class CalendarWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = Factory(
        applicationContext,
        intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID),
    )

    private sealed interface Row {
        data class Header(val day: Calendar, val open: Int) : Row
        data class Task(val task: WidgetTask, val day: String) : Row
    }

    private class Factory(private val context: Context, private val widgetId: Int) : RemoteViewsFactory {
        private var rows: List<Row> = emptyList()
        private var style: WidgetStyle? = null
        private val density = context.resources.displayMetrics.density

        private fun s(): WidgetStyle = style ?: WidgetStyle.load(context).also { style = it }

        override fun onCreate() {}
        override fun onDestroy() {}
        override fun getCount() = rows.size
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 2
        override fun hasStableIds() = false
        override fun getItemId(position: Int) = position.toLong()

        override fun onDataSetChanged() {
            style = WidgetStyle.load(context)
            val (mode, anchor) = CalendarWidgetProvider.state(context, widgetId)
            val todayKey = Dates.key(Dates.today())
            if (mode == CalendarWidgetProvider.MODE_DAY) {
                val key = Dates.key(anchor)
                rows = WidgetDb.range(context, key, key).map { Row.Task(mark(it.task, it.day, todayKey), it.day) }
            } else {
                val start = Dates.weekStart(anchor)
                val tasks = WidgetDb.range(context, Dates.key(start), Dates.key(Dates.addDays(start, 6)))
                    .groupBy { it.day }
                val out = mutableListOf<Row>()
                for (i in 0 until 7) {
                    val day = Dates.addDays(start, i)
                    val key = Dates.key(day)
                    val list = tasks[key].orEmpty()
                    out += Row.Header(day, list.count { !it.task.done })
                    list.forEach { out += Row.Task(mark(it.task, key, todayKey), key) }
                }
                rows = out
            }
        }

        private fun mark(t: WidgetTask, day: String, todayKey: String) =
            t.copy(overdue = !t.done && day < todayKey)

        override fun getViewAt(position: Int): RemoteViews = when (val row = rows.getOrNull(position)) {
            is Row.Header -> header(row)
            is Row.Task -> task(row)
            null -> RemoteViews(context.packageName, R.layout.widget_task_row)
        }

        private fun header(row: Row.Header): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.widget_cal_header)
            val key = Dates.key(row.day)
            val isToday = key == Dates.key(Dates.today())
            val label = Dates.format("EEE d", row.day).uppercase()
            v.setTextViewText(R.id.head_title, if (isToday) "$label · " + context.getString(R.string.cal_today).uppercase() else label)
            v.setTextColor(R.id.head_title, if (isToday) s().accent else s().subtle)
            v.setTextColor(R.id.head_note, s().muted)
            v.setTextViewText(
                R.id.head_note,
                if (row.open == 0) context.getString(R.string.cal_free)
                else context.resources.getQuantityString(R.plurals.cal_open, row.open, row.open),
            )
            v.setOnClickFillInIntent(R.id.head_root, Intent().putExtra(CalendarWidgetProvider.EXTRA_DAY, key))
            return v
        }

        private fun task(row: Row.Task): RemoteViews {
            val t = row.task
            val v = RemoteViews(context.packageName, R.layout.widget_task_row)
            s().rowBackground(v, R.id.row_bg)
            v.setTextViewText(R.id.row_title, t.title)
            v.setInt(
                R.id.row_title, "setPaintFlags",
                if (t.done) Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG else Paint.ANTI_ALIAS_FLAG,
            )
            v.setTextColor(R.id.row_title, if (t.done) s().muted else s().ink)
            v.setImageViewBitmap(R.id.row_check, WidgetArt.check(t.done, s(), density))
            v.setContentDescription(
                R.id.row_check,
                context.getString(if (t.done) R.string.widget_mark_not_done else R.string.widget_mark_done),
            )
            val time = t.dueMinutes?.let { m ->
                val c = Dates.today().apply { add(Calendar.MINUTE, m) }
                DateFormat.getTimeFormat(context).format(c.time)
            }
            v.setTextViewText(R.id.row_time, time ?: "")
            v.setViewVisibility(R.id.row_time, if (time == null || t.done) View.GONE else View.VISIBLE)
            v.setTextColor(R.id.row_time, if (t.overdue) s().overdue else s().accent)
            if (t.color != null) {
                v.setViewVisibility(R.id.row_dot, View.VISIBLE)
                v.setInt(R.id.row_dot, "setColorFilter", t.color)
            } else {
                v.setViewVisibility(R.id.row_dot, View.GONE)
            }
            v.setOnClickFillInIntent(R.id.row_root, Intent().putExtra(TodayWidgetProvider.EXTRA_TASK_ID, t.id))
            return v
        }
    }
}
