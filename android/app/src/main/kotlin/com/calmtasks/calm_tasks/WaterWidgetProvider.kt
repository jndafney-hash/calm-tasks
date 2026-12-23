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
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Shader
import android.net.Uri
import android.view.View
import android.widget.RemoteViews

/**
 * Water widget: the first "glass" habit as a big glass that fills up, with
 * + (one step, logged like the app's + Glass) and undo. On + or undo the
 * water rises or falls with a wave and bubbles for about a second (Android
 * lets widgets move only as a short burst of frames). Tapping the glass
 * opens the app on Today. Quick amounts (pref `water_quick`, 16.9 / 32 / 64
 * by default, up to 4) show under + when the habit counts oz or ml; the
 * pencil opens the app's editor for them. ‹ › show other days (DayNav).
 */
class WaterWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context, id))
    }

    override fun onDeleted(context: Context, ids: IntArray) = DayNav.forget(context, ids)

    override fun onReceive(context: Context, intent: Intent) {
        DayNav.handle(context, intent)?.let {
            redraw(context, it)
            return
        }
        if (intent.action == ACTION_ADD || intent.action == ACTION_UNDO || intent.action == ACTION_ADD_AMOUNT) {
            val state = DayNav.state(context, DayNav.widgetId(intent))
            // Drawn for a day that is locked by now (or no longer shown).
            if (state.locked || intent.getStringExtra(EXTRA_DAY) != state.key) {
                refreshAll(context)
                return
            }
            val pending = goAsync()
            Thread {
                try {
                    val h = HabitDb.glassHabit(context, state.sinceKey)
                    if (h != null) {
                        val day = state.key
                        val before = h.valueOn(day)
                        val amount = intent.getDoubleExtra(EXTRA_AMOUNT, 0.0)
                        if (intent.action == ACTION_ADD_AMOUNT) {
                            if (amount > 0 && amount < 100000) HabitDb.addAmount(context, h, day, amount)
                        } else if (intent.action == ACTION_ADD) {
                            HabitDb.addAmount(context, h, day, h.step)
                        } else {
                            HabitDb.undoAmount(context, h, day)
                        }
                        val after = HabitDb.glassHabit(context, state.sinceKey)?.valueOn(day) ?: before
                        animate(context, h, before, after, state)
                    }
                    Widgets.refreshAll(context)
                } catch (_: Exception) {
                    // The next redraw shows the real state.
                } finally {
                    pending.finish()
                }
            }.start()
            return
        }
        super.onReceive(context, intent)
    }

    companion object {
        const val ACTION_ADD = "com.calmtasks.calm_tasks.WATER_ADD"
        const val ACTION_UNDO = "com.calmtasks.calm_tasks.WATER_UNDO"
        const val ACTION_ADD_AMOUNT = "com.calmtasks.calm_tasks.WATER_ADD_AMOUNT"
        const val EXTRA_AMOUNT = "amount"
        private const val EXTRA_DAY = "day"
        private val QUICK = intArrayOf(R.id.water_q0, R.id.water_q1, R.id.water_q2, R.id.water_q3)
        private val QUICK_BG = intArrayOf(R.id.water_q0_bg, R.id.water_q1_bg, R.id.water_q2_bg, R.id.water_q3_bg)
        private val QUICK_LABEL = intArrayOf(
            R.id.water_q0_label, R.id.water_q1_label, R.id.water_q2_label, R.id.water_q3_label,
        )

        /** Same rules as lib/core/water.dart. */
        private fun quickAmounts(context: Context): List<Double> {
            val raw = WidgetStyle.readSetting(context, "pref.water_quick")?.trim()
            if (raw.isNullOrEmpty()) return listOf(16.9, 32.0, 64.0)
            if (raw == "none") return emptyList()
            val out = mutableListOf<Double>()
            for (p in raw.split(Regex("[,\\s]+"))) {
                val v = p.trim().toDoubleOrNull() ?: continue
                if (v > 0 && v < 100000 && v !in out) out.add(v)
                if (out.size == 4) break
            }
            return out
        }

        private const val FRAMES = 14
        private const val FRAME_MS = 55L

        /** Glass picture size: tall, like the app's (74 x 104). */
        private const val GLASS_W = 92f
        private const val GLASS_H = 130f

        private fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context)
                .getAppWidgetIds(ComponentName(context, WaterWidgetProvider::class.java))

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = ids(context)
            if (ids.isEmpty()) return
            for (id in ids) manager.updateAppWidget(id, build(context, id))
        }

        private fun redraw(context: Context, widgetId: Int) =
            AppWidgetManager.getInstance(context).updateAppWidget(widgetId, build(context, widgetId))

        /** Pixels per dp for the glass: capped so frames stay small. */
        private fun scale(context: Context) =
            minOf(context.resources.displayMetrics.density, 2.25f)

        private fun marks(h: HabitRow): Int =
            if (h.goal / h.step <= 12) Math.round(h.goal / h.step).toInt() else 0

        /** The water moving from [from] to [to], then settling. */
        private fun animate(context: Context, h: HabitRow, from: Double, to: Double, state: DayNav.State) {
            val manager = AppWidgetManager.getInstance(context)
            // Only the widgets showing that day.
            val ids = ids(context).filter { DayNav.state(context, it).key == state.key }.toIntArray()
            if (ids.isEmpty() || h.goal <= 0) return
            val s = scale(context)
            val a = (from / h.goal).coerceIn(0.0, 1.0)
            val b = (to / h.goal).coerceIn(0.0, 1.0)
            val rising = to >= from
            // Count first, so the number changes with the tap.
            val head = RemoteViews(context.packageName, R.layout.widget_water)
            fillText(context, head, h, to, WidgetStyle.load(context), state)
            manager.partiallyUpdateAppWidget(ids, head)
            for (f in 1..FRAMES) {
                val t = f.toDouble() / FRAMES
                // Ease out, with a small overshoot on the way up.
                val e = 1 - Math.pow(1 - t, 3.0)
                val over = if (rising) Math.sin(t * Math.PI) * 0.035 * (1 - t) else 0.0
                val level = a + (b - a) * e + over
                val views = RemoteViews(context.packageName, R.layout.widget_water)
                views.setImageViewBitmap(
                    R.id.water_glass,
                    glass(
                        level, marks(h), h.color, s,
                        wave = (1 - t).toFloat() * 3.2f + 0.8f,
                        phase = t.toFloat() * 2.4f,
                        bubbles = if (rising) t.toFloat() else -1f,
                    ),
                )
                manager.partiallyUpdateAppWidget(ids, views)
                try {
                    Thread.sleep(FRAME_MS)
                } catch (_: InterruptedException) {
                    return
                }
            }
        }

        private fun fillText(context: Context, views: RemoteViews, h: HabitRow, value: Double, style: WidgetStyle, state: DayNav.State) {
            val goal = h.goal
            val unit = if (h.unit.isEmpty()) "glasses" else h.unit
            views.setTextViewText(R.id.water_name, h.name)
            views.setTextViewText(R.id.water_count, formatAmount(value))
            views.setTextViewText(
                R.id.water_goal,
                context.getString(R.string.water_goal, "${formatAmount(goal)} $unit"),
            )
            views.setTextViewText(
                R.id.water_status,
                if (value >= goal) {
                    context.getString(R.string.water_done)
                } else {
                    context.getString(
                        if (state.past) R.string.water_short else R.string.water_left,
                        "${formatAmount(goal - value)} $unit",
                    )
                },
            )
            views.setTextColor(R.id.water_status, if (value >= goal) style.done else style.subtle)
        }

        private fun build(context: Context, widgetId: Int): RemoteViews {
            val state = DayNav.state(context, widgetId)
            val self = WaterWidgetProvider::class.java
            val views = RemoteViews(context.packageName, R.layout.widget_water)
            val style = WidgetStyle.load(context)
            val h = HabitDb.glassHabit(context, state.sinceKey)
            val s = scale(context)

            style.background(views)
            style.paint(views, R.id.water_undo_bg, style.row, style.rowAlpha)
            views.setInt(R.id.water_undo_icon, "setColorFilter", style.subtle)
            views.setTextColor(R.id.water_count, style.ink)
            views.setTextColor(R.id.water_goal, style.subtle)
            views.setTextColor(R.id.water_add_label, style.onAccent)

            val open = LaunchKey.open(context)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val openPi = PendingIntent.getActivity(
                context, 30, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            DayNav.bind(context, views, self, widgetId, state, style)
            views.setTextViewText(R.id.day_label, DayNav.label(context, state, long = false))
            views.setTextColor(R.id.day_label, style.subtle)
            views.setOnClickPendingIntent(
                R.id.day_label,
                if (state.past) DayNav.intent(context, self, widgetId, DayNav.TODAY) else openPi,
            )
            // A locked day: no buttons, just "Locked" (tap for the menu).
            views.setViewVisibility(R.id.water_locked, if (state.locked) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.water_buttons, if (state.locked) View.GONE else View.VISIBLE)
            style.paint(views, R.id.water_locked_bg, style.row, style.rowAlpha)
            views.setInt(R.id.water_locked_icon, "setColorFilter", style.subtle)
            views.setTextColor(R.id.water_locked_label, style.subtle)
            views.setOnClickPendingIntent(R.id.water_locked, DayNav.intent(context, self, widgetId, DayNav.MENU))
            views.setOnClickPendingIntent(R.id.water_glass, openPi)
            views.setOnClickPendingIntent(R.id.water_text, openPi)

            if (h == null) {
                val blue = 0xFF5B8DB8.toInt()
                views.setTextColor(R.id.water_name, style.accent)
                views.setTextViewText(R.id.water_name, context.getString(R.string.water_title))
                views.setTextViewText(R.id.water_count, "–")
                views.setTextViewText(R.id.water_goal, "")
                views.setTextViewText(R.id.water_status, context.getString(R.string.water_setup))
                views.setTextColor(R.id.water_status, style.subtle)
                views.setTextViewText(R.id.water_add_label, context.getString(R.string.water_setup_count))
                style.paint(views, R.id.water_add_bg, style.accent, 255)
                views.setImageViewBitmap(R.id.water_glass, glass(0.0, 0, blue, s))
                views.setOnClickPendingIntent(R.id.water_add, openPi)
                views.setOnClickPendingIntent(R.id.water_undo, openPi)
                return views
            }

            val day = state.key
            val value = h.valueOn(day)
            // The habit's own color for its name and button, like the app.
            views.setTextColor(R.id.water_name, h.color)
            style.paint(views, R.id.water_add_bg, h.color, 255)
            views.setTextColor(R.id.water_add_label, Color.WHITE)
            fillText(context, views, h, value, style, state)
            val stepLabel = if (h.unit.isEmpty() || h.unit.startsWith("glass")) {
                "+  Glass"
            } else {
                "+  ${formatAmount(h.step)} ${h.unit}"
            }
            views.setTextViewText(R.id.water_add_label, stepLabel)
            views.setImageViewBitmap(
                R.id.water_glass,
                glass(if (h.goal > 0) value / h.goal else 0.0, marks(h), h.color, s),
            )
            views.setOnClickPendingIntent(R.id.water_add, broadcast(context, ACTION_ADD, 31, widgetId, day))
            views.setOnClickPendingIntent(R.id.water_undo, broadcast(context, ACTION_UNDO, 32, widgetId, day))

            val quick = if (h.unit.isNotEmpty() && !h.unit.startsWith("glass")) quickAmounts(context) else emptyList()
            views.setViewVisibility(R.id.water_quick, if (quick.isEmpty() || state.locked) View.GONE else View.VISIBLE)
            for (i in QUICK.indices) {
                val a = quick.getOrNull(i)
                views.setViewVisibility(QUICK[i], if (a == null) View.GONE else View.VISIBLE)
                if (a == null) continue
                style.paint(views, QUICK_BG[i], style.row, style.rowAlpha)
                views.setTextViewText(QUICK_LABEL[i], "+${formatAmount(a)}")
                views.setTextColor(QUICK_LABEL[i], h.color)
                views.setContentDescription(QUICK[i], "Add ${formatAmount(a)} ${h.unit}")
                views.setOnClickPendingIntent(QUICK[i], broadcast(context, ACTION_ADD_AMOUNT, 33 + i, widgetId, day, a))
            }
            style.paint(views, R.id.water_edit_bg, style.row, style.rowAlpha)
            views.setInt(R.id.water_edit_icon, "setColorFilter", style.subtle)
            val edit = LaunchKey.open(context)
                .setAction(MainActivity.ACTION_WATER_AMOUNTS)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            views.setOnClickPendingIntent(
                R.id.water_edit,
                PendingIntent.getActivity(
                    context, 37, edit, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
            return views
        }

        private fun broadcast(
            context: Context,
            action: String,
            code: Int,
            widgetId: Int,
            day: String,
            amount: Double = 0.0,
        ): PendingIntent =
            PendingIntent.getBroadcast(
                context, code,
                Intent(context, WaterWidgetProvider::class.java).setAction(action)
                    .setData(Uri.parse("calmtasks://water/$widgetId"))
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                    .putExtra(EXTRA_DAY, day)
                    .putExtra(EXTRA_AMOUNT, amount),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

        /**
         * The same glass the app draws (lib/ui/habits/water_card.dart):
         * tapered, level marks, a wave on top ([wave] dp high, moved by
         * [phase]), rising [bubbles] (0–1 through the animation; < 0 none)
         * and a highlight.
         */
        private fun glass(
            fraction: Double,
            marks: Int,
            color: Int,
            density: Float,
            wave: Float = 1.2f,
            phase: Float = 0f,
            bubbles: Float = -1f,
        ): Bitmap {
            val w = GLASS_W * density
            val h = GLASS_H * density
            val bmp = Bitmap.createBitmap(w.toInt(), h.toInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            val inset = 3f * density
            val top = inset
            val bottom = h - inset
            val botL = w * 0.17f
            val botR = w * 0.83f
            val r = 10f * density
            val glass = Path().apply {
                moveTo(inset, top)
                lineTo(botL, bottom - r)
                quadTo(botL + 1, bottom, botL + r, bottom)
                lineTo(botR - r, bottom)
                quadTo(botR - 1, bottom, botR, bottom - r)
                lineTo(w - inset, top)
            }
            val clip = Path(glass).apply { close() }

            // A faint tint inside, so an empty glass still reads as a glass.
            c.drawPath(clip, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = withAlpha(color, 22) })

            val level = fraction.coerceIn(0.0, 1.08).toFloat()
            val inner = top + 7f * density
            val surface = bottom - (bottom - inner) * level
            if (level > 0.001f) {
                c.save()
                c.clipPath(clip)
                val amp = wave * density
                fun waterPath(shift: Float, scale: Float) = Path().apply {
                    moveTo(0f, surface)
                    var x = 0f
                    while (x <= w) {
                        val y = surface + Math.sin((x / w * 2 + phase + shift) * Math.PI).toFloat() * amp * scale
                        lineTo(x, y)
                        x += 2f
                    }
                    lineTo(w, h)
                    lineTo(0f, h)
                    close()
                }
                // A paler back wave, then the water.
                c.drawPath(waterPath(0.5f, 0.8f), Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = withAlpha(color, 70) })
                c.drawPath(
                    waterPath(0f, 1f),
                    Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        shader = LinearGradient(
                            0f, surface, 0f, h,
                            withAlpha(color, 150), withAlpha(color, 235), Shader.TileMode.CLAMP,
                        )
                    },
                )
                if (bubbles >= 0f) {
                    val bp = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        this.color = Color.argb((170 * (1 - bubbles)).toInt().coerceIn(0, 255), 255, 255, 255)
                        style = Paint.Style.STROKE
                        strokeWidth = 1.3f * density
                    }
                    for (i in 0 until 6) {
                        val x = w * (0.28f + 0.09f * i + if (i % 2 == 0) 0.02f else -0.03f)
                        val start = bottom - 6 * density - i * 7 * density
                        val rise = ((bubbles * 1.4f + i * 0.13f) % 1f) * (start - surface)
                        val y = start - rise
                        if (y > surface + 3 * density) {
                            c.drawCircle(x, y, (1.6f + (i % 3)) * density, bp)
                        }
                    }
                }
                c.restore()
            }
            if (marks > 1) {
                val mp = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = withAlpha(color, 100)
                    strokeWidth = 1.6f * density
                    strokeCap = Paint.Cap.ROUND
                }
                for (i in 1 until marks) {
                    val y = bottom - (bottom - inner) * i / marks
                    val t = (y - top) / (bottom - top)
                    val left = inset + (botL - inset) * t
                    c.drawLine(left + 4 * density, y, left + 11 * density, y, mp)
                }
            }
            c.drawPath(
                glass,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = withAlpha(color, 200)
                    style = Paint.Style.STROKE
                    strokeWidth = 3.2f * density
                    strokeJoin = Paint.Join.ROUND
                    strokeCap = Paint.Cap.ROUND
                },
            )
            c.drawLine(
                w * 0.75f, top + 12 * density, w * 0.70f, bottom - 22 * density,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = Color.argb(150, 255, 255, 255)
                    strokeWidth = 3.2f * density
                    strokeCap = Paint.Cap.ROUND
                },
            )
            return bmp
        }

        private fun withAlpha(color: Int, alpha: Int): Int =
            Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color))
    }
}
