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
import java.util.Calendar

/**
 * Calendar home screen widget: Day / Week / Month, ‹ › to move, tap the
 * title to come back to today (or, on today, open the app). Month: tap a
 * day to see it. Week: tap a day's heading to see it. Tap a task to tick it.
 * Each placed widget keeps its own view; it returns to today each new day.
 */
class CalendarWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context, id))
        manager.notifyAppWidgetViewDataChanged(ids, R.id.cal_list)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = prefs(context).edit()
        for (id in ids) edit.remove("mode_$id").remove("anchor_$id").remove("set_$id")
        edit.apply()
    }

    override fun onReceive(context: Context, intent: Intent) {
        val widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        when (intent.action) {
            ACTION_MODE -> {
                setState(context, widgetId, intent.getStringExtra(EXTRA_MODE), null)
                redraw(context, widgetId)
            }
            ACTION_STEP -> {
                val (mode, anchor) = state(context, widgetId)
                val dir = intent.getIntExtra(EXTRA_DIR, 1)
                val next = when (mode) {
                    MODE_DAY -> Dates.addDays(anchor, dir)
                    MODE_WEEK -> Dates.addDays(anchor, 7 * dir)
                    else -> Dates.monthStart(anchor).apply { add(Calendar.MONTH, dir) }
                }
                setState(context, widgetId, null, Dates.key(next))
                redraw(context, widgetId)
            }
            ACTION_TITLE -> {
                setState(context, widgetId, null, Dates.key(Dates.today()))
                redraw(context, widgetId)
            }
            ACTION_PICK -> {
                val taskId = intent.getLongExtra(TodayWidgetProvider.EXTRA_TASK_ID, -1L)
                val day = intent.getStringExtra(EXTRA_DAY)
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
                } else if (day != null) {
                    setState(context, widgetId, MODE_DAY, day)
                    redraw(context, widgetId)
                }
            }
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        const val ACTION_MODE = "com.calmtasks.calm_tasks.CAL_MODE"
        const val ACTION_STEP = "com.calmtasks.calm_tasks.CAL_STEP"
        const val ACTION_TITLE = "com.calmtasks.calm_tasks.CAL_TITLE"
        const val ACTION_PICK = "com.calmtasks.calm_tasks.CAL_PICK"
        const val EXTRA_MODE = "mode"
        const val EXTRA_DIR = "dir"
        const val EXTRA_DAY = "day"
        const val MODE_DAY = "day"
        const val MODE_WEEK = "week"
        const val MODE_MONTH = "month"

        private fun prefs(context: Context) =
            context.getSharedPreferences("calendar_widget", Context.MODE_PRIVATE)

        /** (mode, anchor day). The anchor goes back to today each new day. */
        fun state(context: Context, widgetId: Int): Pair<String, Calendar> {
            val p = prefs(context)
            val mode = p.getString("mode_$widgetId", MODE_MONTH) ?: MODE_MONTH
            val today = Dates.key(Dates.today())
            val anchor = if (p.getString("set_$widgetId", null) == today) {
                Dates.parse(p.getString("anchor_$widgetId", today))
            } else {
                Dates.today()
            }
            return mode to anchor
        }

        private fun setState(context: Context, widgetId: Int, mode: String?, anchor: String?) {
            val current = state(context, widgetId)
            prefs(context).edit()
                .putString("mode_$widgetId", mode ?: current.first)
                .putString("anchor_$widgetId", anchor ?: Dates.key(current.second))
                .putString("set_$widgetId", Dates.key(Dates.today()))
                .apply()
        }

        private fun showsToday(mode: String, anchor: Calendar): Boolean {
            val today = Dates.today()
            return when (mode) {
                MODE_DAY -> Dates.key(anchor) == Dates.key(today)
                MODE_WEEK -> Dates.key(Dates.weekStart(anchor)) == Dates.key(Dates.weekStart(today))
                else -> anchor.get(Calendar.YEAR) == today.get(Calendar.YEAR) &&
                    anchor.get(Calendar.MONTH) == today.get(Calendar.MONTH)
            }
        }

        private fun redraw(context: Context, widgetId: Int) {
            val manager = AppWidgetManager.getInstance(context)
            manager.updateAppWidget(widgetId, build(context, widgetId))
            manager.notifyAppWidgetViewDataChanged(intArrayOf(widgetId), R.id.cal_list)
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, CalendarWidgetProvider::class.java))
            if (ids.isEmpty()) return
            for (id in ids) manager.updateAppWidget(id, build(context, id))
            manager.notifyAppWidgetViewDataChanged(ids, R.id.cal_list)
        }

        /** A broadcast back to us; [tag] keeps each PendingIntent distinct. */
        private fun broadcast(context: Context, widgetId: Int, tag: String, action: String, fill: Intent.() -> Unit = {}): PendingIntent {
            val i = Intent(context, CalendarWidgetProvider::class.java)
                .setAction(action)
                .setData(Uri.parse("calmtasks://calendar/$widgetId/$tag"))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                .apply(fill)
            return PendingIntent.getBroadcast(
                context, widgetId, i,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun build(context: Context, widgetId: Int): RemoteViews {
            val (mode, anchor) = state(context, widgetId)
            val views = RemoteViews(context.packageName, R.layout.widget_calendar)
            val today = Dates.today()
            val style = WidgetStyle.load(context)
            val density = context.resources.displayMetrics.density
            style.background(views)
            style.paint(views, R.id.cal_track, style.track, style.rowAlpha)
            views.setTextColor(R.id.cal_title, style.ink)
            views.setTextColor(R.id.cal_empty, style.subtle)
            views.setInt(R.id.cal_prev, "setColorFilter", style.subtle)
            views.setInt(R.id.cal_next, "setColorFilter", style.subtle)
            views.setInt(R.id.cal_add, "setBackgroundResource", 0)
            views.setImageViewBitmap(R.id.cal_add, WidgetArt.add(style, 36f, density))

            // Title.
            val title = when (mode) {
                MODE_DAY -> when (Dates.key(anchor)) {
                    Dates.key(today) -> context.getString(R.string.cal_today) + " · " + Dates.format("MMM d", anchor)
                    else -> Dates.format("EEE, MMM d", anchor)
                }
                MODE_WEEK -> {
                    val start = Dates.weekStart(anchor)
                    val end = Dates.addDays(start, 6)
                    if (start.get(Calendar.MONTH) == end.get(Calendar.MONTH)) {
                        Dates.format("MMM d", start) + " – " + Dates.format("d", end)
                    } else {
                        Dates.format("MMM d", start) + " – " + Dates.format("MMM d", end)
                    }
                }
                else -> if (anchor.get(Calendar.YEAR) == today.get(Calendar.YEAR)) {
                    Dates.format("LLLL", anchor)
                } else {
                    Dates.format("LLLL yyyy", anchor)
                }
            }
            views.setTextViewText(R.id.cal_title, title)
            // Away from today: back to today. On today: open the app's calendar
            // (directly, as Android won't let a broadcast start an activity).
            views.setOnClickPendingIntent(
                R.id.cal_title,
                if (showsToday(mode, anchor)) {
                    PendingIntent.getActivity(
                        context, widgetId,
                        Intent(context, MainActivity::class.java)
                            .setAction(MainActivity.ACTION_OPEN_CALENDAR)
                            .setData(Uri.parse("calmtasks://calendar-open/$widgetId"))
                            .putExtra(EXTRA_DAY, Dates.key(today))
                            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                    )
                } else {
                    broadcast(context, widgetId, "title", ACTION_TITLE)
                },
            )
            views.setOnClickPendingIntent(R.id.cal_prev, broadcast(context, widgetId, "prev", ACTION_STEP) { putExtra(EXTRA_DIR, -1) })
            views.setOnClickPendingIntent(R.id.cal_next, broadcast(context, widgetId, "next", ACTION_STEP) { putExtra(EXTRA_DIR, 1) })

            // Quick add, on the day being shown (today in week/month).
            val addDay = if (mode == MODE_DAY) Dates.key(anchor) else Dates.key(today)
            views.setOnClickPendingIntent(
                R.id.cal_add,
                PendingIntent.getActivity(
                    context, widgetId,
                    Intent(context, MainActivity::class.java)
                        .setAction(MainActivity.ACTION_QUICK_ADD)
                        .setData(Uri.parse("calmtasks://add/$addDay"))
                        .putExtra(EXTRA_DAY, addDay)
                        .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )

            // Day / Week / Month switch.
            for ((ids, m) in listOf(
                (R.id.cal_mode_day to R.id.cal_seg_day) to MODE_DAY,
                (R.id.cal_mode_week to R.id.cal_seg_week) to MODE_WEEK,
                (R.id.cal_mode_month to R.id.cal_seg_month) to MODE_MONTH,
            )) {
                val (id, bg) = ids
                val on = m == mode
                views.setViewVisibility(bg, if (on) View.VISIBLE else View.INVISIBLE)
                style.paint(views, bg, style.row, 255)
                views.setTextColor(id, if (on) style.accent else style.subtle)
                views.setOnClickPendingIntent(id, broadcast(context, widgetId, "mode_$m", ACTION_MODE) { putExtra(EXTRA_MODE, m) })
            }

            if (mode == MODE_MONTH) {
                views.setViewVisibility(R.id.cal_month, View.VISIBLE)
                views.setViewVisibility(R.id.cal_list_box, View.GONE)
                fillMonth(context, views, widgetId, anchor, today, style, density)
            } else {
                views.setViewVisibility(R.id.cal_month, View.GONE)
                views.setViewVisibility(R.id.cal_list_box, View.VISIBLE)
                val service = Intent(context, CalendarWidgetService::class.java).apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                    // Distinct per widget and view, so Android doesn't reuse a stale factory.
                    data = Uri.parse("calmtasks://calendar-list/$widgetId/$mode/${Dates.key(anchor)}")
                }
                @Suppress("DEPRECATION")
                views.setRemoteAdapter(R.id.cal_list, service)
                views.setEmptyView(R.id.cal_list, R.id.cal_empty)
                views.setPendingIntentTemplate(
                    R.id.cal_list,
                    PendingIntent.getBroadcast(
                        context, widgetId,
                        Intent(context, CalendarWidgetProvider::class.java)
                            .setAction(ACTION_PICK)
                            .setData(Uri.parse("calmtasks://calendar/$widgetId/pick"))
                            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId),
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                    ),
                )
            }
            return views
        }

        private fun fillMonth(
            context: Context,
            views: RemoteViews,
            widgetId: Int,
            anchor: Calendar,
            today: Calendar,
            style: WidgetStyle,
            density: Float,
        ) {
            val first = Dates.monthStart(anchor)
            val start = Dates.weekStart(first)
            val month = first.get(Calendar.MONTH)
            val todayKey = Dates.key(today)

            for (c in 0 until 7) {
                views.setTextViewText(CalendarIds.HEAD[c], Dates.format("EEEEE", Dates.addDays(start, c)))
                views.setTextColor(CalendarIds.HEAD[c], style.subtle)
            }

            // Habit rings: share of each day's due habits done (past and today).
            val habits = HabitDb.all(context, Dates.key(Dates.addDays(start, -31)))
            val todayKey0 = Dates.key(today)

            // Open / done counts per day.
            val end = Dates.addDays(start, 41)
            val open = HashMap<String, Int>()
            val done = HashMap<String, Int>()
            for (d in WidgetDb.range(context, Dates.key(start), Dates.key(end))) {
                val map = if (d.task.done) done else open
                map[d.day] = (map[d.day] ?: 0) + 1
            }

            // 5 or 6 weeks: as many as the month needs.
            val lastDay = Dates.addDays(Dates.monthStart(first).apply { add(Calendar.MONTH, 1) }, -1)
            var rows = 0
            var week = start
            while (!week.after(lastDay)) {
                week = Dates.addDays(week, 7)
                rows++
            }
            for (r in 0 until 6) {
                views.setViewVisibility(CalendarIds.ROW[r], if (r < rows) View.VISIBLE else View.GONE)
            }

            for (i in 0 until 42) {
                val day = Dates.addDays(start, i)
                val key = Dates.key(day)
                val inMonth = day.get(Calendar.MONTH) == month
                val isToday = key == todayKey
                views.setTextViewText(CalendarIds.DAY[i], day.get(Calendar.DAY_OF_MONTH).toString())
                val due = if (key > todayKey0 || habits.isEmpty()) emptyList() else habits.filter { it.dueOn(day) }
                val fraction = if (due.isEmpty()) null else due.count { it.doneOn(key) }.toDouble() / due.size
                views.setImageViewBitmap(
                    CalendarIds.RING[i],
                    WidgetArt.dayRing(if (inMonth) fraction else null, isToday, style, 26f, density),
                )
                views.setTextColor(
                    CalendarIds.DAY[i],
                    when {
                        isToday -> style.onAccent
                        inMonth -> style.ink
                        else -> style.muted
                    },
                )
                val o = open[key] ?: 0
                val dn = done[key] ?: 0
                views.setTextViewText(
                    CalendarIds.DOT[i],
                    when {
                        o > 0 -> "•".repeat(minOf(o, 3))
                        dn > 0 -> "✓"
                        else -> ""
                    },
                )
                views.setTextColor(
                    CalendarIds.DOT[i],
                    when {
                        o == 0 -> style.done
                        key < todayKey -> style.overdue
                        else -> style.accent
                    },
                )
                views.setOnClickPendingIntent(
                    CalendarIds.CELL[i],
                    broadcast(context, widgetId, "day_$i", ACTION_PICK) { putExtra(EXTRA_DAY, key) },
                )
            }
        }
    }
}
