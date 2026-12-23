package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import kotlin.math.roundToInt

/**
 * Food widget: a day's calories (DayNav) as a ring (kcal left in the middle) and
 * up to 4 pinned nutrients as bars (the app's Goals screen picks them).
 * Read-only from the food_log table; any tap opens the food journal (on a
 * day before today: the menu, and from there the journal on that day).
 */
class FoodWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context, id))
    }

    override fun onDeleted(context: Context, ids: IntArray) = DayNav.forget(context, ids)

    override fun onReceive(context: Context, intent: Intent) {
        DayNav.handle(context, intent)?.let {
            redraw(context, it)
            return
        }
        super.onReceive(context, intent)
    }

    private data class Nut(val label: String, val unit: String, val goal: Double)

    companion object {
        private val ROW = intArrayOf(R.id.food_row_0, R.id.food_row_1, R.id.food_row_2, R.id.food_row_3)
        private val LABEL = intArrayOf(R.id.food_label_0, R.id.food_label_1, R.id.food_label_2, R.id.food_label_3)
        private val VALUE = intArrayOf(R.id.food_value_0, R.id.food_value_1, R.id.food_value_2, R.id.food_value_3)
        private val BAR = intArrayOf(R.id.food_bar_0, R.id.food_bar_1, R.id.food_bar_2, R.id.food_bar_3)

        private const val PEACH = 0xFFEE8A5B.toInt()

        /** Labels, units and US daily values (same as core/nutrition.dart). */
        private val NUTS = mapOf(
            "kcal" to Nut("Calories", "kcal", 2000.0),
            "protein" to Nut("Protein", "g", 50.0),
            "carbs" to Nut("Carbs", "g", 275.0),
            "fat" to Nut("Fat", "g", 78.0),
            "fiber" to Nut("Fiber", "g", 28.0),
            "sugar" to Nut("Sugar", "g", 50.0),
            "added_sugar" to Nut("Added sugar", "g", 50.0),
            "sat_fat" to Nut("Saturated fat", "g", 20.0),
            "trans_fat" to Nut("Trans fat", "g", 2.0),
            "cholesterol" to Nut("Cholesterol", "mg", 300.0),
            "sodium" to Nut("Sodium", "mg", 2300.0),
            "potassium" to Nut("Potassium", "mg", 4700.0),
            "calcium" to Nut("Calcium", "mg", 1300.0),
            "iron" to Nut("Iron", "mg", 18.0),
            "magnesium" to Nut("Magnesium", "mg", 420.0),
            "zinc" to Nut("Zinc", "mg", 11.0),
            "phosphorus" to Nut("Phosphorus", "mg", 1250.0),
            "vit_a" to Nut("Vitamin A", "µg", 900.0),
            "vit_c" to Nut("Vitamin C", "mg", 90.0),
            "vit_d" to Nut("Vitamin D", "µg", 20.0),
            "vit_e" to Nut("Vitamin E", "mg", 15.0),
            "vit_k" to Nut("Vitamin K", "µg", 120.0),
            "b1" to Nut("Thiamin", "mg", 1.2),
            "b2" to Nut("Riboflavin", "mg", 1.3),
            "b3" to Nut("Niacin", "mg", 16.0),
            "b6" to Nut("Vitamin B6", "mg", 1.7),
            "folate" to Nut("Folate", "µg", 400.0),
            "b12" to Nut("Vitamin B12", "µg", 2.4),
        )

        private fun color(key: String, fallback: Int): Int = when (key) {
            "kcal" -> PEACH
            "protein" -> 0xFF5B8DEF.toInt()
            "carbs" -> 0xFFE9A93A.toInt()
            "fat" -> 0xFFD9708F.toInt()
            "fiber" -> 0xFF4FA37C.toInt()
            "sugar", "added_sugar" -> 0xFFB57BD6.toInt()
            "sodium" -> 0xFF6C8EA8.toInt()
            else -> fallback
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, FoodWidgetProvider::class.java))
            if (ids.isEmpty()) return
            for (id in ids) manager.updateAppWidget(id, build(context, id))
        }

        fun closeMenus(context: Context) {
            val ids = AppWidgetManager.getInstance(context)
                .getAppWidgetIds(ComponentName(context, FoodWidgetProvider::class.java))
            for (id in ids) DayNav.setMenu(context, id, false)
            refreshAll(context)
        }

        private fun redraw(context: Context, widgetId: Int) =
            AppWidgetManager.getInstance(context).updateAppWidget(widgetId, build(context, widgetId))

        /** [day]'s totals from food_log (nutrients per serving × servings). */
        private fun totals(context: Context, day: String): Map<String, Double> {
            val out = HashMap<String, Double>()
            val file = context.getDatabasePath("calm_tasks.db")
            if (!file.exists()) return out
            var db: SQLiteDatabase? = null
            try {
                db = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY)
                db.rawQuery(
                    "SELECT servings, nutrients FROM food_log WHERE day = ?",
                    arrayOf(day),
                ).use { c ->
                    while (c.moveToNext()) {
                        val servings = c.getDouble(0)
                        val o = try { JSONObject(c.getString(1) ?: "{}") } catch (_: Exception) { JSONObject() }
                        for (k in o.keys()) {
                            val v = o.optDouble(k, 0.0)
                            if (!v.isNaN()) out[k] = (out[k] ?: 0.0) + v * servings
                        }
                    }
                }
            } catch (_: Exception) {
                // No food_log yet (app not updated): nothing eaten.
            } finally {
                db?.close()
            }
            return out
        }

        private fun goals(context: Context): Map<String, Double> {
            val out = NUTS.mapValues { it.value.goal }.toMutableMap()
            val raw = WidgetStyle.readSetting(context, "pref.nutri_goals")
            if (!raw.isNullOrEmpty()) {
                try {
                    val o = JSONObject(raw)
                    for (k in o.keys()) if (out.containsKey(k)) out[k] = o.getDouble(k)
                } catch (_: Exception) {
                }
            }
            return out
        }

        private fun pinned(context: Context): List<String> {
            val raw = WidgetStyle.readSetting(context, "pref.nutri_card")
                ?: return listOf("protein", "carbs", "fat")
            return raw.split(',').filter { it != "kcal" && NUTS.containsKey(it) }.take(4)
        }

        private fun fmt(v: Double): String {
            val r = if (v >= 10 || v == Math.floor(v)) v.roundToInt().toString()
            else String.format(java.util.Locale.US, "%.1f", v)
            return if (v >= 1000) String.format(java.util.Locale.US, "%,d", v.roundToInt()) else r
        }

        private fun ring(eaten: Double, goal: Double, track: Int, ink: Int, subtle: Int, density: Float): Bitmap {
            val d = minOf(density, 2.5f)
            val px = (96 * d).toInt()
            val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val c = Canvas(b)
            val stroke = 9 * d
            val box = RectF(stroke / 2, stroke / 2, px - stroke / 2, px - stroke / 2)
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE; strokeWidth = stroke; strokeCap = Paint.Cap.ROUND
            }
            p.color = (PEACH and 0x00FFFFFF) or (0x33 shl 24)
            c.drawOval(box, p)
            val over = eaten > goal
            val frac = if (goal <= 0) 0.0 else (eaten / goal).coerceIn(0.0, 1.0)
            if (frac > 0) {
                p.color = if (over) 0xFFD9534F.toInt() else PEACH
                c.drawArc(box, -90f, (360 * frac).toFloat(), false, p)
            }
            val t = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textAlign = Paint.Align.CENTER; isFakeBoldText = true
                color = if (over) 0xFFD9534F.toInt() else ink
                textSize = px * 0.22f
            }
            c.drawText(fmt(Math.abs(goal - eaten)), px / 2f, px / 2f + t.textSize * 0.2f, t)
            val s = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textAlign = Paint.Align.CENTER; color = subtle; textSize = px * 0.11f
            }
            c.drawText(if (over) "kcal over" else "kcal left", px / 2f, px / 2f + t.textSize * 0.85f, s)
            return b
        }

        private fun bar(frac: Double, color: Int, density: Float): Bitmap {
            val d = minOf(density, 2.5f)
            val w = (160 * d).toInt()
            val h = (7 * d).toInt().coerceAtLeast(2)
            val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val c = Canvas(b)
            val p = Paint(Paint.ANTI_ALIAS_FLAG)
            val r = h / 2f
            p.color = (color and 0x00FFFFFF) or (0x30 shl 24)
            c.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), r, r, p)
            val f = frac.coerceIn(0.0, 1.0)
            if (f > 0) {
                p.color = color
                c.drawRoundRect(RectF(0f, 0f, maxOf(h.toFloat(), (w * f).toFloat()), h.toFloat()), r, r, p)
            }
            return b
        }

        private fun build(context: Context, widgetId: Int): RemoteViews {
            val state = DayNav.state(context, widgetId)
            val self = FoodWidgetProvider::class.java
            val views = RemoteViews(context.packageName, R.layout.widget_food)
            val style = WidgetStyle.load(context)
            val density = context.resources.displayMetrics.density
            style.background(views)
            views.setTextColor(R.id.food_title, PEACH)
            views.setTextViewText(R.id.food_title, context.getString(R.string.food_title))

            val open = LaunchKey.open(context)
                .setAction(MainActivity.ACTION_OPEN_FOOD)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (state.past) {
                open.putExtra(CalendarWidgetProvider.EXTRA_DAY, state.key)
                    .setData(Uri.parse("calmtasks://food/${state.key}"))
            }
            val journal = PendingIntent.getActivity(
                context, 50, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            DayNav.bind(context, views, self, widgetId, state, style, edit = journal)
            val pi = if (state.past) DayNav.intent(context, self, widgetId, DayNav.MENU) else journal
            views.setTextViewText(R.id.day_label, DayNav.label(context, state, long = false))
            views.setTextColor(R.id.day_label, style.subtle)
            views.setOnClickPendingIntent(
                R.id.day_label,
                if (state.past) DayNav.intent(context, self, widgetId, DayNav.TODAY) else journal,
            )
            views.setOnClickPendingIntent(android.R.id.background, pi)
            views.setOnClickPendingIntent(R.id.food_ring, pi)

            val t = totals(context, state.key)
            val g = goals(context)
            views.setImageViewBitmap(
                R.id.food_ring,
                ring(t["kcal"] ?: 0.0, g["kcal"] ?: 2000.0, style.track, style.ink, style.subtle, density),
            )
            val keys = pinned(context)
            for (i in 0 until 4) {
                val k = keys.getOrNull(i)
                if (k == null) {
                    views.setViewVisibility(ROW[i], View.GONE)
                    continue
                }
                val n = NUTS[k]!!
                val v = t[k] ?: 0.0
                val goal = g[k] ?: n.goal
                views.setViewVisibility(ROW[i], View.VISIBLE)
                views.setTextViewText(LABEL[i], n.label)
                views.setTextColor(LABEL[i], style.ink)
                views.setTextViewText(VALUE[i], "${fmt(v)} / ${fmt(goal)} ${n.unit}")
                views.setTextColor(VALUE[i], style.subtle)
                views.setImageViewBitmap(
                    BAR[i],
                    bar(if (goal <= 0) 0.0 else v / goal, color(k, style.accent), density),
                )
            }
            return views
        }
    }
}
