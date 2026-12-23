package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar

/**
 * The day a widget shows (Today, Habits, Water, Food): ‹ › move between
 * days, up to today. Days before today are locked, so a stray tap changes
 * nothing: it opens the ⋯ menu instead, whose "Edit this day" unlocks that
 * day until you move on. Kept per placed widget; back to today each new day.
 */
object DayNav {
    private const val ACTION = "com.calmtasks.calm_tasks.WIDGET_DAY"
    private const val EXTRA_OP = "op"
    const val PREV = "prev"
    const val NEXT = "next"
    const val TODAY = "today"
    const val MENU = "menu"
    const val CLOSE = "close"
    const val EDIT = "edit"
    const val LOCK = "lock"

    data class State(val day: Calendar, val past: Boolean, val editing: Boolean, val menu: Boolean) {
        val key: String get() = Dates.key(day)

        /** Taps must not change this day. */
        val locked: Boolean get() = past && !editing

        /** Far enough back for this day's month and week counts. */
        val sinceKey: String get() = Dates.key(Dates.addDays(day, -42))
    }

    private fun prefs(context: Context) = context.getSharedPreferences("day_widgets", Context.MODE_PRIVATE)

    fun state(context: Context, widgetId: Int): State {
        val p = prefs(context)
        val today = Dates.today()
        val key = p.getString("day_$widgetId", null)
        if (key == null || key >= Dates.key(today) || p.getString("set_$widgetId", null) != Dates.key(today)) {
            return State(today, past = false, editing = false, menu = false)
        }
        return State(
            Dates.parse(key),
            past = true,
            editing = p.getBoolean("edit_$widgetId", false),
            menu = p.getBoolean("menu_$widgetId", false),
        )
    }

    fun setMenu(context: Context, widgetId: Int, open: Boolean) =
        prefs(context).edit().putBoolean("menu_$widgetId", open).apply()

    fun forget(context: Context, ids: IntArray) {
        val e = prefs(context).edit()
        for (id in ids) for (k in listOf("day", "set", "edit", "menu")) e.remove("${k}_$id")
        e.apply()
    }

    fun widgetId(intent: Intent): Int =
        intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)

    /** Handles ‹, ›, ⋯ and the menu. The widget to redraw, or null if [intent] is something else. */
    fun handle(context: Context, intent: Intent): Int? {
        if (intent.action != ACTION) return null
        val id = widgetId(intent)
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return null
        val s = state(context, id)
        when (intent.getStringExtra(EXTRA_OP)) {
            PREV -> show(context, id, Dates.addDays(s.day, -1))
            NEXT -> if (s.past) show(context, id, Dates.addDays(s.day, 1))
            TODAY -> show(context, id, Dates.today())
            MENU -> setMenu(context, id, true)
            CLOSE -> setMenu(context, id, false)
            EDIT, LOCK -> prefs(context).edit()
                .putBoolean("edit_$id", intent.getStringExtra(EXTRA_OP) == EDIT)
                .putBoolean("menu_$id", false)
                .apply()
        }
        return id
    }

    /** Moving to another day always locks again. */
    private fun show(context: Context, id: Int, day: Calendar) = prefs(context).edit()
        .putString("day_$id", Dates.key(day))
        .putString("set_$id", Dates.key(Dates.today()))
        .putBoolean("edit_$id", false)
        .putBoolean("menu_$id", false)
        .apply()

    fun intent(context: Context, provider: Class<*>, id: Int, op: String): PendingIntent =
        PendingIntent.getBroadcast(
            context, id,
            Intent(context, provider).setAction(ACTION)
                .setData(Uri.parse("calmtasks://day/$id/$op"))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                .putExtra(EXTRA_OP, op),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    /** "Today", "Yesterday", else "Dec 21" ([long]: "Mon, Dec 21"). */
    fun label(context: Context, s: State, long: Boolean): String = when {
        !s.past -> context.getString(R.string.cal_today)
        s.key == Dates.key(Dates.addDays(Dates.today(), -1)) -> context.getString(R.string.day_yesterday)
        else -> Dates.format(if (long) "EEE, MMM d" else "MMM d", s.day)
    }

    /**
     * The arrows, ⋯ and the menu (widget_day_menu.xml). [edit]: what "Edit
     * this day" does instead of unlocking (Food: opens the journal there).
     */
    fun bind(
        context: Context,
        views: RemoteViews,
        provider: Class<*>,
        id: Int,
        s: State,
        style: WidgetStyle,
        edit: PendingIntent? = null,
    ) {
        for (v in intArrayOf(R.id.day_prev, R.id.day_next, R.id.day_more, R.id.day_menu_close)) {
            views.setInt(v, "setColorFilter", style.subtle)
        }
        views.setOnClickPendingIntent(R.id.day_prev, intent(context, provider, id, PREV))
        views.setOnClickPendingIntent(R.id.day_next, intent(context, provider, id, NEXT))
        views.setInt(R.id.day_next, "setImageAlpha", if (s.past) 255 else 70)
        views.setViewVisibility(R.id.day_more, if (s.past) View.VISIBLE else View.GONE)
        views.setOnClickPendingIntent(R.id.day_more, intent(context, provider, id, MENU))

        views.setViewVisibility(R.id.day_menu, if (s.menu) View.VISIBLE else View.GONE)
        if (!s.menu) return
        style.paint(views, R.id.day_menu_bg, style.ground, 255)
        views.setTextViewText(R.id.day_menu_title, label(context, s, long = true))
        views.setTextColor(R.id.day_menu_title, style.ink)
        views.setTextViewText(
            R.id.day_menu_text,
            context.getString(if (s.editing) R.string.day_unlocked else R.string.day_locked),
        )
        views.setTextColor(R.id.day_menu_text, style.subtle)
        style.paint(views, R.id.day_menu_edit_bg, style.accent, 255)
        views.setTextColor(R.id.day_menu_edit_label, style.onAccent)
        views.setTextViewText(
            R.id.day_menu_edit_label,
            context.getString(if (s.editing) R.string.day_lock else R.string.day_edit),
        )
        style.paint(views, R.id.day_menu_today_bg, style.row, 255)
        views.setTextColor(R.id.day_menu_today_label, style.ink)
        views.setOnClickPendingIntent(
            R.id.day_menu_edit,
            edit ?: intent(context, provider, id, if (s.editing) LOCK else EDIT),
        )
        views.setOnClickPendingIntent(R.id.day_menu_today, intent(context, provider, id, TODAY))
        views.setOnClickPendingIntent(R.id.day_menu_close, intent(context, provider, id, CLOSE))
        // Also keeps taps from reaching what's under the menu.
        views.setOnClickPendingIntent(R.id.day_menu_bg, intent(context, provider, id, CLOSE))
    }
}
