package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

/**
 * Habits widget: a day's habits (DayNav) as round buttons, like Today in the app.
 * Tap ticks a yes/no habit (again to undo), adds one step to an amount,
 * or opens the app's log form for a habit with fields (a run's distance…).
 */
class HabitsWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context, id))
    }

    override fun onDeleted(context: Context, ids: IntArray) = DayNav.forget(context, ids)

    override fun onReceive(context: Context, intent: Intent) {
        DayNav.handle(context, intent)?.let {
            redraw(context, it)
            return
        }
        if (intent.action == ACTION_TAP) {
            val state = DayNav.state(context, DayNav.widgetId(intent))
            // Drawn for a day that is locked by now (or no longer shown).
            if (state.locked || intent.getStringExtra(EXTRA_DAY) != state.key) {
                refreshAll(context)
                return
            }
            val id = intent.getLongExtra(EXTRA_HABIT, -1L)
            val pending = goAsync()
            Thread {
                try {
                    val h = HabitDb.habit(context, id, state.sinceKey)
                    if (h != null) {
                        val day = state.key
                        when {
                            h.amount -> HabitDb.addAmount(context, h, day, h.step)
                            h.doneOn(day) -> HabitDb.clear(context, h, day)
                            else -> HabitDb.log(context, h, day, plusOne = false)
                        }
                    }
                    Widgets.refreshAll(context)
                } catch (_: Exception) {
                } finally {
                    pending.finish()
                }
            }.start()
            return
        }
        super.onReceive(context, intent)
    }

    companion object {
        const val ACTION_TAP = "com.calmtasks.calm_tasks.HABIT_TAP"
        const val EXTRA_HABIT = "habit_id"
        private const val EXTRA_DAY = "day"

        private const val CELLS = 8

        private val CELL = intArrayOf(
            R.id.habit_cell_0, R.id.habit_cell_1, R.id.habit_cell_2, R.id.habit_cell_3,
            R.id.habit_cell_4, R.id.habit_cell_5, R.id.habit_cell_6, R.id.habit_cell_7,
        )
        private val RING = intArrayOf(
            R.id.habit_ring_0, R.id.habit_ring_1, R.id.habit_ring_2, R.id.habit_ring_3,
            R.id.habit_ring_4, R.id.habit_ring_5, R.id.habit_ring_6, R.id.habit_ring_7,
        )
        private val NAME = intArrayOf(
            R.id.habit_name_0, R.id.habit_name_1, R.id.habit_name_2, R.id.habit_name_3,
            R.id.habit_name_4, R.id.habit_name_5, R.id.habit_name_6, R.id.habit_name_7,
        )
        private val SUB = intArrayOf(
            R.id.habit_sub_0, R.id.habit_sub_1, R.id.habit_sub_2, R.id.habit_sub_3,
            R.id.habit_sub_4, R.id.habit_sub_5, R.id.habit_sub_6, R.id.habit_sub_7,
        )

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, HabitsWidgetProvider::class.java))
            if (ids.isEmpty()) return
            for (id in ids) manager.updateAppWidget(id, build(context, id))
        }

        private fun redraw(context: Context, widgetId: Int) =
            AppWidgetManager.getInstance(context).updateAppWidget(widgetId, build(context, widgetId))

        private fun openApp(context: Context, code: Int, action: String, habitId: Long? = null, day: String? = null): PendingIntent {
            val i = LaunchKey.open(context)
                .setAction(action)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (habitId != null) {
                i.putExtra(EXTRA_HABIT, habitId)
                    .putExtra(CalendarWidgetProvider.EXTRA_DAY, day)
                    .setData(Uri.parse("calmtasks://habit-log/$habitId/$day"))
            }
            return PendingIntent.getActivity(
                context, code, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        private fun build(context: Context, widgetId: Int): RemoteViews {
            val state = DayNav.state(context, widgetId)
            val self = HabitsWidgetProvider::class.java
            val views = RemoteViews(context.packageName, R.layout.widget_habits)
            val style = WidgetStyle.load(context)
            val density = context.resources.displayMetrics.density
            style.background(views)
            views.setTextColor(R.id.habits_title, style.ink)
            views.setTextColor(R.id.habits_subtitle, style.subtle)
            views.setTextColor(R.id.habits_empty, style.subtle)
            val openHabits = openApp(context, 40, MainActivity.ACTION_OPEN_HABITS)
            // Circles tick; a tap anywhere else opens Habits.
            views.setOnClickPendingIntent(android.R.id.background, openHabits)
            DayNav.bind(context, views, self, widgetId, state, style)
            views.setTextViewText(
                R.id.habits_title,
                if (state.past) DayNav.label(context, state, long = true) else context.getString(R.string.habits_title),
            )
            views.setTextViewText(
                R.id.habits_empty,
                context.getString(if (state.past) R.string.habits_empty_past else R.string.habits_empty),
            )
            views.setOnClickPendingIntent(
                R.id.habits_header,
                if (state.past) DayNav.intent(context, self, widgetId, DayNav.TODAY) else openHabits,
            )
            views.setOnClickPendingIntent(R.id.habits_empty, openHabits)

            val day = state.key
            val due = HabitDb.all(context, state.sinceKey)
                .filter { it.dueOn(state.day) || (state.past && it.valueOn(day) > 0) }
            val done = due.count { it.doneOn(day) }
            views.setTextViewText(
                R.id.habits_subtitle,
                (if (state.editing) context.getString(R.string.day_editing) + " · " else "") + when {
                    due.isEmpty() -> ""
                    done == due.size ->
                        context.getString(if (state.past) R.string.habits_all_done_past else R.string.habits_all_done)
                    else -> context.getString(R.string.habits_progress, done, due.size)
                },
            )
            views.setImageViewBitmap(
                R.id.habits_progress,
                WidgetArt.habitRing(
                    if (due.isEmpty()) 0.0 else done.toDouble() / due.size,
                    style.done, style.track, "", style.ink, 34f, density,
                ),
            )
            views.setViewVisibility(R.id.habits_progress, if (due.isEmpty()) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.habits_empty, if (due.isEmpty()) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.habit_row_0, if (due.isEmpty()) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.habit_row_1, if (due.size > 4) View.VISIBLE else View.GONE)

            val font = iconFont(context)
            val codes = iconCodes(context)
            val shown = if (due.size > CELLS) due.take(CELLS - 1) else due
            for (i in 0 until CELLS) {
                val h = shown.getOrNull(i)
                if (h == null) {
                    // "+N more" in the last cell when there are too many.
                    if (i == CELLS - 1 && due.size > CELLS) {
                        views.setViewVisibility(CELL[i], View.VISIBLE)
                        views.setImageViewBitmap(
                            RING[i],
                            WidgetArt.habitRing(0.0, style.ring, style.track, "…", style.subtle, 46f, density),
                        )
                        views.setTextViewText(NAME[i], context.getString(R.string.habits_more, due.size - shown.size))
                        views.setTextColor(NAME[i], style.subtle)
                        views.setTextViewText(SUB[i], "")
                        views.setOnClickPendingIntent(CELL[i], openHabits)
                    } else {
                        views.setViewVisibility(CELL[i], if (i < 4 || due.size > 4) View.INVISIBLE else View.GONE)
                    }
                    continue
                }
                val value = h.valueOn(day)
                val isDone = value >= h.goal
                views.setViewVisibility(CELL[i], View.VISIBLE)
                views.setImageViewBitmap(
                    RING[i],
                    ring(
                        if (h.amount) value / h.goal else if (isDone) 1.0 else 0.0,
                        isDone, h.color, style, codes?.getOrNull(h.icon), font,
                        h.name.take(1).uppercase(), h.hasFields, density,
                    ),
                )
                views.setTextViewText(NAME[i], h.name)
                views.setTextColor(NAME[i], style.ink)
                views.setTextViewText(
                    SUB[i],
                    when {
                        h.amount -> "${formatAmount(value)}/${formatAmount(h.goal)}"
                        h.hasFields && !isDone -> context.getString(R.string.habits_log)
                        else -> ""
                    },
                )
                views.setTextColor(SUB[i], if (isDone) style.done else style.subtle)
                views.setContentDescription(CELL[i], "${h.name}, " + if (isDone) "done" else "not done")
                views.setOnClickPendingIntent(
                    CELL[i],
                    if (state.locked) {
                        DayNav.intent(context, self, widgetId, DayNav.MENU)
                    } else if (h.hasFields) {
                        openApp(context, 4100 + i, MainActivity.ACTION_LOG_HABIT, h.id, day)
                    } else {
                        PendingIntent.getBroadcast(
                            context, 4000 + i,
                            Intent(context, self)
                                .setAction(ACTION_TAP)
                                .setData(Uri.parse("calmtasks://habit/$widgetId/${h.id}"))
                                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                                .putExtra(EXTRA_DAY, day)
                                .putExtra(EXTRA_HABIT, h.id),
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                        )
                    },
                )
            }
            return views
        }

        /** The app's icon font (its habit icons), or null. */
        private var fontCache: Typeface? = null
        private var fontTried = false

        private fun iconFont(context: Context): Typeface? {
            if (!fontTried) {
                fontTried = true
                fontCache = try {
                    Typeface.createFromAsset(context.assets, "flutter_assets/fonts/MaterialIcons-Regular.otf")
                } catch (_: Exception) {
                    null
                }
            }
            return fontCache
        }

        /** Code points of the app's habitIcons, saved by the app at start. */
        private fun iconCodes(context: Context): List<Int>? {
            val json = WidgetStyle.readSetting(context, "habit_icon_codes") ?: return null
            return try {
                val a = JSONArray(json)
                List(a.length()) { a.getInt(it) }
            } catch (_: Exception) {
                null
            }
        }

        private val cache = HashMap<String, Bitmap>()

        /** A round habit button: progress ring, the icon (or a letter), a tick when done. */
        private fun ring(
            fraction: Double,
            done: Boolean,
            color: Int,
            ws: WidgetStyle,
            code: Int?,
            font: Typeface?,
            letter: String,
            fields: Boolean,
            density: Float,
        ): Bitmap {
            val steps = (fraction.coerceIn(0.0, 1.0) * 24).toInt()
            val key = "$steps:$done:$color:${ws.track}:${ws.ground}:$code:$letter:$fields:$density"
            synchronized(cache) {
                if (cache.size > 120) cache.clear()
                cache[key]?.let { return it }
            }
            val px = (46f * density).toInt()
            val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val c = Canvas(b)
            val r = px / 2f
            val stroke = 3.4f * density
            val box = RectF(stroke / 2, stroke / 2, px - stroke / 2, px - stroke / 2)
            val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = stroke
                strokeCap = Paint.Cap.ROUND
                this.color = (color and 0x00FFFFFF) or (0x40 shl 24)
            }
            c.drawOval(box, ring)
            // Inner disc: full color when done, a soft tint otherwise.
            c.drawCircle(
                r, r, r - stroke * 2.1f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = if (done) color else (color and 0x00FFFFFF) or (0x26 shl 24)
                },
            )
            if (steps > 0) {
                ring.color = color
                c.drawArc(box, -90f, 360f * steps / 24f, false, ring)
            }
            val fg = if (done) Color.WHITE else color
            if (done) {
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = fg
                    style = Paint.Style.STROKE
                    strokeWidth = 2.6f * density
                    strokeCap = Paint.Cap.ROUND
                    strokeJoin = Paint.Join.ROUND
                }
                val path = android.graphics.Path().apply {
                    moveTo(r * 0.68f, r * 1.02f)
                    lineTo(r * 0.92f, r * 1.25f)
                    lineTo(r * 1.36f, r * 0.78f)
                }
                c.drawPath(path, p)
            } else {
                val t = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = fg
                    textAlign = Paint.Align.CENTER
                }
                if (code != null && font != null) {
                    t.typeface = font
                    t.textSize = r * 0.85f
                    c.drawText(String(Character.toChars(code)), r, r - (t.descent() + t.ascent()) / 2, t)
                } else {
                    t.isFakeBoldText = true
                    t.textSize = r * 0.7f
                    c.drawText(letter, r, r - (t.descent() + t.ascent()) / 2, t)
                }
            }
            if (fields && !done) {
                // A small + badge: tapping opens the log form.
                val br = 7.5f * density
                val cx = px - br
                val cy = px - br
                c.drawCircle(cx, cy, br, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = ws.ground or (0xFF shl 24) })
                c.drawCircle(cx, cy, br - 1.6f * density, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color })
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = Color.WHITE
                    strokeWidth = 1.6f * density
                    strokeCap = Paint.Cap.ROUND
                }
                val arm = br * 0.42f
                c.drawLine(cx - arm, cy, cx + arm, cy, p)
                c.drawLine(cx, cy - arm, cx, cy + arm, p)
            }
            synchronized(cache) { cache[key] = b }
            return b
        }
    }
}
