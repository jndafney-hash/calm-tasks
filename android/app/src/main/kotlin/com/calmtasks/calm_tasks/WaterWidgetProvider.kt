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
import android.widget.RemoteViews

/**
 * Water widget: the first "glass" habit as a glass that fills up, with
 * + (one step, logged like the app's + Glass) and undo. Tapping the glass
 * opens the app on Today.
 */
class WaterWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = build(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_ADD || intent.action == ACTION_UNDO) {
            val pending = goAsync()
            Thread {
                try {
                    val h = HabitDb.glassHabit(context)
                    if (h != null) {
                        val day = WidgetDb.todayKey()
                        if (intent.action == ACTION_ADD) {
                            HabitDb.addAmount(context, h, day, h.step)
                        } else {
                            HabitDb.undoAmount(context, h, day)
                        }
                    }
                    Widgets.refreshAll(context)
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

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, WaterWidgetProvider::class.java))
            if (ids.isEmpty()) return
            val views = build(context)
            for (id in ids) manager.updateAppWidget(id, views)
        }

        private fun build(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_water)
            val h = HabitDb.glassHabit(context)
            val density = context.resources.displayMetrics.density

            val open = Intent(context, MainActivity::class.java)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val openPi = PendingIntent.getActivity(
                context, 30, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            views.setOnClickPendingIntent(R.id.water_open, openPi)

            if (h == null) {
                views.setTextViewText(R.id.water_name, context.getString(R.string.water_title))
                views.setTextViewText(R.id.water_count, "–")
                views.setTextViewText(R.id.water_status, context.getString(R.string.water_setup))
                views.setTextViewText(R.id.water_add, context.getString(R.string.water_setup_count))
                views.setImageViewBitmap(R.id.water_glass, glass(0.0, 0, 0xFF5B8DB8.toInt(), density))
                views.setOnClickPendingIntent(R.id.water_add, openPi)
                return views
            }

            val day = WidgetDb.todayKey()
            val value = h.valueOn(day)
            val goal = h.goal
            val unit = if (h.unit.isEmpty()) "glasses" else h.unit
            views.setTextViewText(R.id.water_name, h.name)
            views.setTextViewText(R.id.water_count, "${formatAmount(value)} / ${formatAmount(goal)}")
            views.setTextViewText(
                R.id.water_status,
                if (value >= goal) {
                    context.getString(R.string.water_done)
                } else {
                    context.getString(R.string.water_left, "${formatAmount(goal - value)} $unit")
                },
            )
            val stepLabel = if (h.unit.isEmpty() || h.unit.startsWith("glass")) {
                "+ Glass"
            } else {
                "+ ${formatAmount(h.step)} ${h.unit}"
            }
            views.setTextViewText(R.id.water_add, stepLabel)
            val marks = if (goal / h.step <= 12) Math.round(goal / h.step).toInt() else 0
            views.setImageViewBitmap(
                R.id.water_glass,
                glass(if (goal > 0) value / goal else 0.0, marks, h.color, density),
            )
            views.setOnClickPendingIntent(R.id.water_add, broadcast(context, ACTION_ADD, 31))
            views.setOnClickPendingIntent(R.id.water_undo, broadcast(context, ACTION_UNDO, 32))
            return views
        }

        private fun broadcast(context: Context, action: String, code: Int): PendingIntent =
            PendingIntent.getBroadcast(
                context, code,
                Intent(context, WaterWidgetProvider::class.java).setAction(action),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

        /** The same glass the app draws (lib/ui/habits/water_card.dart). */
        private fun glass(fraction: Double, marks: Int, color: Int, density: Float): Bitmap {
            val w = 48f * density
            val h = 68f * density
            val bmp = Bitmap.createBitmap(w.toInt(), h.toInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            val inset = 2f * density
            val top = inset
            val bottom = h - inset
            val botL = w * 0.17f
            val botR = w * 0.83f
            val r = 6f * density
            val glass = Path().apply {
                moveTo(inset, top)
                lineTo(botL, bottom - r)
                quadTo(botL + 1, bottom, botL + r, bottom)
                lineTo(botR - r, bottom)
                quadTo(botR - 1, bottom, botR, bottom - r)
                lineTo(w - inset, top)
            }
            val level = fraction.coerceIn(0.0, 1.0).toFloat()
            val inner = top + 4f * density
            val surface = bottom - (bottom - inner) * level
            if (level > 0.001f) {
                c.save()
                c.clipPath(Path(glass).apply { close() })
                val water = Path().apply {
                    moveTo(0f, surface)
                    var x = 0f
                    while (x <= w) {
                        lineTo(x, surface + Math.sin(x / w * Math.PI * 2).toFloat() * 1.4f * density)
                        x += 2f
                    }
                    lineTo(w, h)
                    lineTo(0f, h)
                    close()
                }
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    shader = LinearGradient(
                        0f, surface, 0f, h,
                        withAlpha(color, 140), withAlpha(color, 230), Shader.TileMode.CLAMP,
                    )
                }
                c.drawPath(water, p)
                c.restore()
            }
            if (marks > 1) {
                val mp = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = withAlpha(color, 90)
                    strokeWidth = 1.2f * density
                    strokeCap = Paint.Cap.ROUND
                }
                for (i in 1 until marks) {
                    val y = bottom - (bottom - inner) * i / marks
                    val t = (y - top) / (bottom - top)
                    val left = inset + (botL - inset) * t
                    c.drawLine(left + 3 * density, y, left + 8 * density, y, mp)
                }
            }
            c.drawPath(
                glass,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = withAlpha(color, 190)
                    style = Paint.Style.STROKE
                    strokeWidth = 2.5f * density
                    strokeJoin = Paint.Join.ROUND
                    strokeCap = Paint.Cap.ROUND
                },
            )
            c.drawLine(
                w * 0.74f, top + 8 * density, w * 0.69f, bottom - 14 * density,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = Color.argb(150, 255, 255, 255)
                    strokeWidth = 2.5f * density
                    strokeCap = Paint.Cap.ROUND
                },
            )
            return bmp
        }

        private fun withAlpha(color: Int, alpha: Int): Int =
            Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color))
    }
}
