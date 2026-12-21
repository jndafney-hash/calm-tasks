package com.calmtasks.calm_tasks

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/** One row of the Today widget. */
data class WidgetTask(
    val id: Long,
    val title: String,
    val done: Boolean,
    val overdue: Boolean,
    val dueMinutes: Int?,
    val color: Int?,
)

/**
 * Reads and ticks tasks straight from the app's SQLite file
 * (lib/data/sqlite_task_repository.dart). Keep the columns in step.
 */
object WidgetDb {
    private const val NAME = "calm_tasks.db"

    private fun open(context: Context, writable: Boolean): SQLiteDatabase? {
        val file = context.getDatabasePath(NAME)
        if (!file.exists()) return null
        return try {
            SQLiteDatabase.openDatabase(
                file.path, null,
                if (writable) SQLiteDatabase.OPEN_READWRITE else SQLiteDatabase.OPEN_READONLY,
            )
        } catch (e: Exception) {
            null
        }
    }

    private fun todayKey(): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)

    private fun startOfToday(): Long = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    /** Top-level tasks due today or earlier, plus those finished today. */
    fun today(context: Context): List<WidgetTask> {
        val db = open(context, false) ?: return emptyList()
        val today = todayKey()
        val out = mutableListOf<WidgetTask>()
        try {
            db.rawQuery(
                """
                SELECT t.id, t.title, t.completed_at, t.due_date, t.due_minutes, l.color
                FROM tasks t LEFT JOIN lists l ON l.id = t.list_id
                WHERE t.parent_id IS NULL AND t.due_date IS NOT NULL AND t.due_date <= ?
                  AND (t.completed_at IS NULL OR t.completed_at >= ?)
                ORDER BY t.completed_at IS NOT NULL, t.due_date,
                  t.due_minutes IS NULL, t.due_minutes, t.priority DESC, t.sort_order, t.id
                LIMIT 50
                """.trimIndent(),
                arrayOf(today, startOfToday().toString()),
            ).use { c ->
                while (c.moveToNext()) {
                    val done = !c.isNull(2)
                    out += WidgetTask(
                        id = c.getLong(0),
                        title = c.getString(1),
                        done = done,
                        overdue = !done && c.getString(3) < today,
                        dueMinutes = if (c.isNull(4)) null else c.getInt(4),
                        color = if (c.isNull(5)) null else c.getInt(5),
                    )
                }
            }
        } catch (e: Exception) {
            // Database busy or not set up yet: show nothing this time.
        } finally {
            db.close()
        }
        return out
    }

    /** Same rule as the app: finishing a task finishes its open subtasks. */
    fun toggle(context: Context, id: Long) {
        val db = open(context, true) ?: return
        try {
            db.beginTransaction()
            val done = db.rawQuery("SELECT completed_at FROM tasks WHERE id = ?", arrayOf(id.toString()))
                .use { c -> if (c.moveToFirst()) !c.isNull(0) else null }
            if (done == true) {
                db.execSQL("UPDATE tasks SET completed_at = NULL WHERE id = ?", arrayOf(id))
            } else if (done == false) {
                val now = System.currentTimeMillis()
                db.execSQL(
                    """
                    WITH RECURSIVE tree(id) AS (
                      SELECT ? UNION ALL SELECT t.id FROM tasks t JOIN tree ON t.parent_id = tree.id
                    )
                    UPDATE tasks SET completed_at = ?
                    WHERE id IN (SELECT id FROM tree) AND completed_at IS NULL
                    """.trimIndent(),
                    arrayOf(id, now),
                )
            }
            db.setTransactionSuccessful()
        } catch (e: Exception) {
            // Leave it; the next refresh shows the real state.
        } finally {
            try { db.endTransaction() } catch (_: Exception) {}
            db.close()
        }
    }
}
