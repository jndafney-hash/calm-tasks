package com.calmtasks.calm_tasks

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar

/**
 * Plant widget: the thirstiest plant (pref.plants, written by the app)
 * as a round photo inside a water ring. A thirsty plant leans and fades a
 * little. Watered saves the time in pref.plants_watered (the app folds it
 * in) and plays a short animation: a drop falls, the ring fills, the plant
 * straightens up. Nothing moves otherwise.
 */
class PlantWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = build(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_WATER) {
            val id = intent.getStringExtra(EXTRA_ID)
            val pending = goAsync()
            Thread {
                try {
                    if (id != null) {
                        val before = plants(context).firstOrNull { it.id == id }
                        if (before != null) {
                            recordWatering(context, id, System.currentTimeMillis())
                            animate(context, before)
                        }
                    }
                    refreshAll(context)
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

    private data class PlantRow(
        val id: String,
        val name: String,
        val photo: String?,
        val days: Int,
        val last: Long?,
    ) {
        fun daysLeft(): Int {
            val today = Dates.today()
            val l = last ?: return 0
            val c = Calendar.getInstance().apply {
                timeInMillis = l
                set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
                add(Calendar.DAY_OF_MONTH, days)
            }
            return Math.round((c.timeInMillis - today.timeInMillis) / 86_400_000.0).toInt()
        }

        fun level(now: Long): Float {
            val l = last ?: return 0f
            return (1f - (now - l).toFloat() / (days * 86_400_000f)).coerceIn(0f, 1f)
        }
    }

    companion object {
        const val ACTION_WATER = "com.calmtasks.calm_tasks.PLANT_WATER"
        const val EXTRA_ID = "plant_id"
        private const val GREEN = 0xFF3E9B5F.toInt()
        private const val BLUE = 0xFF3D8BD9.toInt()
        private const val FRAMES = 16
        private const val FRAME_MS = 45L

        private fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context)
                .getAppWidgetIds(ComponentName(context, PlantWidgetProvider::class.java))

        fun refreshAll(context: Context) {
            val ids = ids(context)
            if (ids.isEmpty()) return
            val manager = AppWidgetManager.getInstance(context)
            val views = build(context)
            for (id in ids) manager.updateAppWidget(id, views)
        }

        /** The app's plants plus waterings this widget recorded. */
        private fun plants(context: Context): List<PlantRow> {
            val raw = WidgetStyle.readSetting(context, "pref.plants") ?: return emptyList()
            val extra = try {
                JSONObject(WidgetStyle.readSetting(context, "pref.plants_watered") ?: "{}")
            } catch (_: Exception) {
                JSONObject()
            }
            val out = mutableListOf<PlantRow>()
            try {
                val a = JSONArray(raw)
                for (i in 0 until a.length()) {
                    val o = a.optJSONObject(i) ?: continue
                    val id = o.optString("id")
                    if (id.isEmpty()) continue
                    var last: Long? = null
                    o.optJSONArray("watered")?.let { w ->
                        for (j in 0 until w.length()) last = maxOf(last ?: 0L, w.optLong(j))
                    }
                    extra.optJSONArray(id)?.let { w ->
                        for (j in 0 until w.length()) last = maxOf(last ?: 0L, w.optLong(j))
                    }
                    out += PlantRow(
                        id = id,
                        name = o.optString("name"),
                        photo = o.optString("photo").ifEmpty { null },
                        days = o.optInt("days", 7).coerceIn(1, 90),
                        last = last,
                    )
                }
            } catch (_: Exception) {
            }
            return out
        }

        /** Adds a watering to pref.plants_watered (id → last 10 times). */
        private fun recordWatering(context: Context, id: String, at: Long) {
            val file = context.getDatabasePath("calm_tasks.db")
            if (!file.exists()) return
            var db: SQLiteDatabase? = null
            try {
                db = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE)
                val key = "pref.plants_watered"
                val raw = db.rawQuery("SELECT value FROM settings WHERE key = ?", arrayOf(key)).use { c ->
                    if (c.moveToFirst()) c.getString(0) else null
                }
                val o = try { JSONObject(raw ?: "{}") } catch (_: Exception) { JSONObject() }
                val old = o.optJSONArray(id) ?: JSONArray()
                val next = JSONArray().put(at)
                for (j in 0 until minOf(old.length(), 9)) next.put(old.optLong(j))
                o.put(id, next)
                db.insertWithOnConflict(
                    "settings", null,
                    ContentValues().apply { put("key", key); put("value", o.toString()) },
                    SQLiteDatabase.CONFLICT_REPLACE,
                )
            } catch (_: Exception) {
            } finally {
                db?.close()
            }
        }

        private fun photo(path: String?, px: Int): Bitmap? {
            if (path == null) return null
            val f = File(path)
            if (!f.exists()) return null
            return try {
                val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, o)
                var s = 1
                while (o.outWidth / (s * 2) >= px && o.outHeight / (s * 2) >= px) s *= 2
                BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = s })
            } catch (_: Exception) {
                null
            }
        }

        /**
         * The round picture: photo (or a leaf), water ring, and for
         * animation frames a falling [drop] (0..1, -1 = none).
         * [lean] tilts it (degrees), [fade] 0..1 greys it a bit.
         */
        private fun art(
            pic: Bitmap?, level: Float, lean: Float, fade: Float,
            drop: Float, density: Float, track: Int,
        ): Bitmap {
            val d = minOf(density, 2.5f)
            val px = (110 * d).toInt()
            val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val c = Canvas(b)
            val stroke = 7 * d
            val ringBox = RectF(stroke / 2, stroke / 2, px - stroke / 2, px - stroke / 2)
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE; strokeWidth = stroke; strokeCap = Paint.Cap.ROUND
            }
            p.color = (BLUE and 0x00FFFFFF) or (0x30 shl 24)
            c.drawOval(ringBox, p)
            if (level > 0.01f) {
                p.color = BLUE
                c.drawArc(ringBox, -90f, 360f * level.coerceIn(0f, 1f), false, p)
            }
            // The photo, leaning from its bottom center.
            val inset = stroke * 1.9f
            val r = px / 2f - inset
            c.save()
            c.rotate(lean, px / 2f, px - inset)
            val fill = Paint(Paint.ANTI_ALIAS_FLAG)
            if (pic != null) {
                val shader = BitmapShader(pic, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
                val scale = (2 * r) / minOf(pic.width, pic.height)
                val m = Matrix().apply {
                    setScale(scale, scale)
                    postTranslate(
                        px / 2f - pic.width * scale / 2f,
                        px / 2f - pic.height * scale / 2f,
                    )
                }
                shader.setLocalMatrix(m)
                fill.shader = shader
                if (fade > 0f) {
                    fill.colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(1f - 0.55f * fade) })
                }
                c.drawCircle(px / 2f, px / 2f, r, fill)
            } else {
                fill.color = (GREEN and 0x00FFFFFF) or (0x2A shl 24)
                c.drawCircle(px / 2f, px / 2f, r, fill)
                // A simple leaf.
                val leaf = Path().apply {
                    moveTo(px / 2f, px / 2f + r * 0.55f)
                    cubicTo(px / 2f - r * 0.75f, px / 2f, px / 2f - r * 0.2f, px / 2f - r * 0.6f, px / 2f, px / 2f - r * 0.62f)
                    cubicTo(px / 2f + r * 0.2f, px / 2f - r * 0.6f, px / 2f + r * 0.75f, px / 2f, px / 2f, px / 2f + r * 0.55f)
                    close()
                }
                val lp = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = if (fade > 0.5f) 0xFF8FA58F.toInt() else GREEN
                }
                c.drawPath(leaf, lp)
            }
            c.restore()
            // A falling drop, then a splash ring.
            if (drop in 0f..1f) {
                val dp = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = BLUE }
                if (drop < 0.6f) {
                    val t = drop / 0.6f
                    val y = -6 * d + (px / 2f) * t * t
                    val s = 9 * d
                    val path = Path().apply {
                        moveTo(px / 2f, y - s)
                        cubicTo(px / 2f + s * 0.9f, y + s * 0.1f, px / 2f + s * 0.6f, y + s, px / 2f, y + s)
                        cubicTo(px / 2f - s * 0.6f, y + s, px / 2f - s * 0.9f, y + s * 0.1f, px / 2f, y - s)
                        close()
                    }
                    c.drawPath(path, dp)
                } else {
                    val t = (drop - 0.6f) / 0.4f
                    dp.style = Paint.Style.STROKE
                    dp.strokeWidth = 3 * d * (1 - t)
                    dp.alpha = (255 * (1 - t)).toInt()
                    c.drawCircle(px / 2f, px / 2f, r * (0.2f + 0.8f * t), dp)
                }
            }
            return b
        }

        private fun lean(daysLeft: Int): Float = when {
            daysLeft < 0 -> -12f
            daysLeft == 0 -> -7f
            else -> 0f
        }

        private fun fade(daysLeft: Int): Float = when {
            daysLeft < 0 -> 1f
            daysLeft == 0 -> 0.5f
            else -> 0f
        }

        private fun status(p: PlantRow): String {
            if (p.last == null) return "Water today"
            val d = p.daysLeft()
            return when {
                d < -1 -> "${-d} days overdue"
                d == -1 -> "1 day overdue"
                d == 0 -> "Water today"
                d == 1 -> "Water tomorrow"
                else -> "Water in $d days"
            }
        }

        private fun build(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_plant)
            val style = WidgetStyle.load(context)
            val density = context.resources.displayMetrics.density
            style.background(views)
            views.setTextColor(R.id.plant_title, GREEN)
            views.setTextViewText(R.id.plant_title, context.getString(R.string.plant_title))

            val open = LaunchKey.open(context)
                .setAction(MainActivity.ACTION_OPEN_PLANTS)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            val pi = PendingIntent.getActivity(
                context, 60, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            views.setOnClickPendingIntent(android.R.id.background, pi)
            views.setOnClickPendingIntent(R.id.plant_art, pi)

            val all = plants(context).sortedBy { it.daysLeft() }
            val p = all.firstOrNull()
            views.setTextColor(R.id.plant_name, style.ink)
            views.setTextColor(R.id.plant_more, style.subtle)
            if (p == null) {
                views.setTextViewText(R.id.plant_name, "No plants yet")
                views.setTextViewText(R.id.plant_status, "Tap to add one")
                views.setTextColor(R.id.plant_status, style.subtle)
                views.setTextViewText(R.id.plant_more, "")
                views.setViewVisibility(R.id.plant_water, View.GONE)
                views.setImageViewBitmap(R.id.plant_art, art(null, 0f, 0f, 0f, -1f, density, style.track))
                return views
            }
            val left = p.daysLeft()
            views.setTextViewText(R.id.plant_name, p.name)
            views.setTextViewText(R.id.plant_status, status(p))
            views.setTextColor(R.id.plant_status, if (left <= 0) BLUE else style.subtle)
            val thirsty = all.count { it.daysLeft() <= 0 }
            views.setTextViewText(
                R.id.plant_more,
                when {
                    all.size == 1 -> ""
                    thirsty > 1 -> "$thirsty of ${all.size} thirsty"
                    else -> "${all.size} plants"
                },
            )
            views.setViewVisibility(R.id.plant_water, View.VISIBLE)
            style.paint(views, R.id.plant_water_bg, BLUE, 255)
            val water = Intent(context, PlantWidgetProvider::class.java)
                .setAction(ACTION_WATER)
                .putExtra(EXTRA_ID, p.id)
            views.setOnClickPendingIntent(
                R.id.plant_water,
                PendingIntent.getBroadcast(
                    context, 61, water,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
            val pic = photo(p.photo, (110 * minOf(density, 2.5f)).toInt())
            views.setImageViewBitmap(
                R.id.plant_art,
                art(pic, p.level(System.currentTimeMillis()), lean(left), fade(left), -1f, density, style.track),
            )
            return views
        }

        /** One short, one-off animation after Watered (about 0.7 s). */
        private fun animate(context: Context, p: PlantRow) {
            val ids = ids(context)
            if (ids.isEmpty()) return
            val manager = AppWidgetManager.getInstance(context)
            val density = context.resources.displayMetrics.density
            val style = WidgetStyle.load(context)
            val pic = photo(p.photo, (110 * minOf(density, 2.5f)).toInt())
            val left = p.daysLeft()
            val from = p.level(System.currentTimeMillis())
            val startLean = lean(left)
            val startFade = fade(left)
            for (f in 1..FRAMES) {
                val t = f.toFloat() / FRAMES
                // The drop lands at 0.6; then ring fills and the plant
                // straightens with a small springy overshoot.
                val after = ((t - 0.5f) / 0.5f).coerceIn(0f, 1f)
                val e = 1 - (1 - after) * (1 - after) * (1 - after)
                val spring = Math.sin(after * Math.PI * 1.5).toFloat() * 4f * (1 - after)
                val lean = startLean * (1 - e) + spring
                val views = RemoteViews(context.packageName, R.layout.widget_plant)
                views.setImageViewBitmap(
                    R.id.plant_art,
                    art(pic, from + (1 - from) * e, lean, startFade * (1 - e), t, density, style.track),
                )
                manager.partiallyUpdateAppWidget(ids, views)
                try {
                    Thread.sleep(FRAME_MS)
                } catch (_: InterruptedException) {
                    return
                }
            }
        }
    }
}
