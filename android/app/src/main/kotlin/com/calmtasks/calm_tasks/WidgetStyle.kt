package com.calmtasks.calm_tasks

import android.content.Context
import android.content.res.Configuration
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * The home screen widgets' colours, chosen in the app (Settings →
 * Appearance) and saved as `settings.widget_style` by
 * lib/core/theme_palette.dart (AppSettings.widgetStyleJson): keep the
 * names in step. Without it, the design's blues (res/values*).
 */
data class WidgetStyle(
    val ground: Int,
    val row: Int,
    val ink: Int,
    val muted: Int,
    val subtle: Int,
    val accent: Int,
    val onAccent: Int,
    val ring: Int,
    val done: Int,
    val overdue: Int,
    val track: Int,
    /** Background opacity, 0 (clear) – 255 (solid). */
    val alpha: Int,
    val dark: Boolean,
) {
    /** Rows and buttons stay a little more solid than the background. */
    val rowAlpha: Int get() = minOf(255, alpha + (255 - alpha) / 5 + if (alpha < 40) 20 else 0)

    /** Tints a white shape ImageView (widget_shape_*) as a background. */
    fun paint(views: RemoteViews, id: Int, color: Int, alpha: Int) {
        views.setInt(id, "setColorFilter", color or (0xFF shl 24))
        views.setInt(id, "setImageAlpha", alpha)
    }

    fun background(views: RemoteViews, id: Int = R.id.widget_bg) = paint(views, id, ground, alpha)

    fun rowBackground(views: RemoteViews, id: Int) = paint(views, id, row, rowAlpha)

    companion object {
        fun load(context: Context): WidgetStyle {
            val night = (context.resources.configuration.uiMode and
                Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            val json = readSetting(context, "widget_style")
            if (json != null) {
                try {
                    val o = JSONObject(json)
                    val dark = when (o.optString("mode")) {
                        "light" -> false
                        "dark" -> true
                        else -> night
                    }
                    val set = o.getJSONObject(if (dark) "dark" else "light")
                    fun c(name: String, fallback: Int) = set.optInt(name, fallback)
                    val base = fromResources(context, dark)
                    return WidgetStyle(
                        ground = c("ground", base.ground),
                        row = c("row", base.row),
                        ink = c("ink", base.ink),
                        muted = c("muted", base.muted),
                        subtle = c("subtle", base.subtle),
                        accent = c("accent", base.accent),
                        onAccent = c("onAccent", base.onAccent),
                        ring = c("ring", base.ring),
                        done = c("done", base.done),
                        overdue = c("overdue", base.overdue),
                        track = c("track", base.track),
                        alpha = o.optInt("alpha", 255).coerceIn(0, 255),
                        dark = dark,
                    )
                } catch (_: Exception) {
                    // Fall through to the defaults.
                }
            }
            return fromResources(context, night)
        }

        private fun fromResources(context: Context, dark: Boolean) = WidgetStyle(
            ground = context.getColor(R.color.widget_ground),
            row = context.getColor(R.color.widget_row),
            ink = context.getColor(R.color.widget_ink),
            muted = context.getColor(R.color.widget_muted),
            subtle = context.getColor(R.color.widget_subtle),
            accent = context.getColor(R.color.widget_accent),
            onAccent = context.getColor(R.color.widget_on_accent),
            ring = context.getColor(R.color.widget_ring),
            done = context.getColor(R.color.widget_done),
            overdue = context.getColor(R.color.widget_overdue),
            track = context.getColor(R.color.widget_track),
            alpha = 255,
            dark = dark,
        )

        /** One value from the app's `settings` table (schema v5), or null. */
        fun readSetting(context: Context, key: String): String? {
            val file = context.getDatabasePath("calm_tasks.db")
            if (!file.exists()) return null
            var db: SQLiteDatabase? = null
            return try {
                db = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY)
                db.rawQuery("SELECT value FROM settings WHERE key = ?", arrayOf(key)).use { c ->
                    if (c.moveToFirst()) c.getString(0) else null
                }
            } catch (_: Exception) {
                null
            } finally {
                db?.close()
            }
        }
    }
}

/** Small pictures for widgets, drawn in the chosen colours. */
object WidgetArt {
    private fun bitmap(sizeDp: Float, density: Float): Pair<Bitmap, Canvas> {
        val px = maxOf(1, (sizeDp * density).toInt())
        val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        return b to Canvas(b)
    }

    private val cache = HashMap<String, Bitmap>()

    /** Re-used per look: the same Bitmap object is sent once per update. */
    private fun cached(key: String, make: () -> Bitmap): Bitmap =
        synchronized(cache) {
            if (cache.size > 200) cache.clear()
            cache.getOrPut(key, make)
        }

    /** A task's tick circle. */
    fun check(done: Boolean, s: WidgetStyle, density: Float): Bitmap =
        cached("check:$done:${s.done}:${s.ring}:$density") {
            val (b, c) = bitmap(22f, density)
            val r = b.width / 2f
            if (done) {
                c.drawCircle(r, r, r * 0.92f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = s.done })
                tick(c, r, Color.WHITE, density)
            } else {
                c.drawCircle(
                    r, r, r * 0.84f,
                    Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        color = s.ring
                        style = Paint.Style.STROKE
                        strokeWidth = 2f * density
                    },
                )
            }
            b
        }

    private fun tick(c: Canvas, r: Float, color: Int, density: Float, scale: Float = 1f) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            style = Paint.Style.STROKE
            strokeWidth = 2.4f * density * scale
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        val path = android.graphics.Path().apply {
            moveTo(r * 0.58f, r * 1.04f)
            lineTo(r * 0.86f, r * 1.32f)
            lineTo(r * 1.44f, r * 0.72f)
        }
        c.drawPath(path, p)
    }

    /** The round + button. */
    fun add(s: WidgetStyle, sizeDp: Float, density: Float): Bitmap =
        cached("add:${s.accent}:${s.onAccent}:$sizeDp:$density") {
            val (b, c) = bitmap(sizeDp, density)
            val r = b.width / 2f
            c.drawCircle(r, r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = s.accent })
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = s.onAccent
                strokeWidth = 2.6f * density
                strokeCap = Paint.Cap.ROUND
            }
            val arm = r * 0.36f
            c.drawLine(r - arm, r, r + arm, r, p)
            c.drawLine(r, r - arm, r, r + arm, p)
            b
        }

    /**
     * A progress ring (habits): [fraction] of the way round in [color],
     * filled with a tick when done. [label] (one or two letters) inside
     * when not done.
     */
    fun habitRing(fraction: Double, color: Int, track: Int, label: String, labelColor: Int, sizeDp: Float, density: Float): Bitmap {
        val steps = (fraction.coerceIn(0.0, 1.0) * 24).toInt()
        return cached("hr:$steps:$color:$track:$label:$labelColor:$sizeDp:$density") {
            val (b, c) = bitmap(sizeDp, density)
            val r = b.width / 2f
            val stroke = 3.2f * density
            val box = RectF(stroke / 2, stroke / 2, b.width - stroke / 2, b.height - stroke / 2)
            val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = stroke
                strokeCap = Paint.Cap.ROUND
            }
            if (steps >= 24) {
                c.drawCircle(r, r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color })
                tick(c, r, Color.WHITE, density, r / (11f * density))
                return@cached b
            }
            ring.color = track
            c.drawOval(box, ring)
            c.drawCircle(
                r, r, r - stroke * 1.6f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = (color and 0x00FFFFFF) or (0x2A shl 24) },
            )
            if (steps > 0) {
                ring.color = color
                c.drawArc(box, -90f, 360f * steps / 24f, false, ring)
            }
            if (label.isNotEmpty()) {
                val t = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    this.color = labelColor
                    textSize = r * 0.72f
                    textAlign = Paint.Align.CENTER
                    isFakeBoldText = true
                }
                c.drawText(label, r, r - (t.descent() + t.ascent()) / 2, t)
            }
            b
        }
    }

    /**
     * A month cell's day: a thin ring that fills as that day's habits get
     * done (none: no ring), a filled circle for today.
     */
    fun dayRing(fraction: Double?, today: Boolean, s: WidgetStyle, sizeDp: Float, density: Float): Bitmap {
        val steps = fraction?.let { (it.coerceIn(0.0, 1.0) * 12).toInt() } ?: -1
        return cached("day:$steps:$today:${s.accent}:${s.done}:${s.track}:$sizeDp:$density") {
            val (b, c) = bitmap(sizeDp, density)
            val r = b.width / 2f
            val stroke = 2.2f * density
            val box = RectF(stroke / 2, stroke / 2, b.width - stroke / 2, b.height - stroke / 2)
            if (today) {
                c.drawCircle(r, r, r - stroke * 1.5f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = s.accent })
            }
            if (steps >= 0) {
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = stroke
                    strokeCap = Paint.Cap.ROUND
                    color = s.track
                }
                c.drawOval(box, p)
                if (steps > 0) {
                    p.color = s.done
                    c.drawArc(box, -90f, 360f * steps / 12f, false, p)
                }
            }
            b
        }
    }
}
