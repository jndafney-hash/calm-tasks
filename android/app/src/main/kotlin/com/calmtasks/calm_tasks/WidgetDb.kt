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

/** A task on a given day (yyyy-MM-dd), for the calendar widget. */
data class DayTask(val day: String, val task: WidgetTask)

/** An open task with a reminder (minutes before; due time or 9:00). */
data class ReminderTask(
    val id: Long,
    val title: String,
    val dueKey: String,
    val dueMinutes: Int?,
    val reminder: Int,
    val listName: String?,
    /** Further reminders (minutes before), column more_reminders. */
    val more: List<Int> = emptyList(),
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

    fun todayKey(): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Calendar.getInstance().time)

    private fun startOfToday(): Long = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    /**
     * Leaves out tasks in archived projects. Only once the app has added
     * the column (schema 9): before that, nothing is archived.
     */
    /** "t.more_reminders" if the database has it yet, else NULL. */
    private fun moreColumn(db: SQLiteDatabase): String = try {
        db.rawQuery("PRAGMA table_info(tasks)", null).use { c ->
            var has = false
            while (c.moveToNext()) if (c.getString(1) == "more_reminders") has = true
            if (has) "t.more_reminders" else "NULL"
        }
    } catch (_: Exception) {
        "NULL"
    }

    private fun parseMore(s: String?): List<Int> =
        s?.split(',')?.mapNotNull { it.trim().toIntOrNull() } ?: emptyList()

    private fun active(db: SQLiteDatabase): String = try {
        db.rawQuery("PRAGMA table_info(lists)", null).use { c ->
            var has = false
            while (c.moveToNext()) if (c.getString(1) == "archived") has = true
            if (has) "AND COALESCE(l.archived, 0) = 0" else ""
        }
    } catch (_: Exception) {
        ""
    }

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
                WHERE t.parent_id IS NULL AND t.due_date IS NOT NULL AND t.due_date <= ? ${active(db)}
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

    /** A day before today: top-level tasks due then or finished then. */
    fun day(context: Context, day: Calendar): List<WidgetTask> {
        val db = open(context, false) ?: return emptyList()
        val out = mutableListOf<WidgetTask>()
        try {
            db.rawQuery(
                """
                SELECT t.id, t.title, t.completed_at, t.due_minutes, l.color
                FROM tasks t LEFT JOIN lists l ON l.id = t.list_id
                WHERE t.parent_id IS NULL ${active(db)}
                  AND (t.due_date = ? OR (t.completed_at >= ? AND t.completed_at < ?))
                ORDER BY t.completed_at IS NOT NULL, t.due_minutes IS NULL, t.due_minutes,
                  t.priority DESC, t.sort_order, t.id
                LIMIT 50
                """.trimIndent(),
                arrayOf(
                    Dates.key(day),
                    day.timeInMillis.toString(),
                    Dates.addDays(day, 1).timeInMillis.toString(),
                ),
            ).use { c ->
                while (c.moveToNext()) {
                    out += WidgetTask(
                        id = c.getLong(0),
                        title = c.getString(1),
                        done = !c.isNull(2),
                        overdue = false,
                        dueMinutes = if (c.isNull(3)) null else c.getInt(3),
                        color = if (c.isNull(4)) null else c.getInt(4),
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

    /** Every dated task (subtasks too) from [fromKey] to [toKey], inclusive. */
    fun range(context: Context, fromKey: String, toKey: String): List<DayTask> {
        val db = open(context, false) ?: return emptyList()
        val out = mutableListOf<DayTask>()
        try {
            db.rawQuery(
                """
                SELECT t.id, t.title, t.completed_at, t.due_date, t.due_minutes, l.color
                FROM tasks t LEFT JOIN lists l ON l.id = t.list_id
                WHERE t.due_date IS NOT NULL AND t.due_date >= ? AND t.due_date <= ? ${active(db)}
                ORDER BY t.due_date, t.completed_at IS NOT NULL,
                  t.due_minutes IS NULL, t.due_minutes, t.priority DESC, t.sort_order, t.id
                LIMIT 400
                """.trimIndent(),
                arrayOf(fromKey, toKey),
            ).use { c ->
                while (c.moveToNext()) {
                    out += DayTask(
                        day = c.getString(3),
                        task = WidgetTask(
                            id = c.getLong(0),
                            title = c.getString(1),
                            done = !c.isNull(2),
                            overdue = false,
                            dueMinutes = if (c.isNull(4)) null else c.getInt(4),
                            color = if (c.isNull(5)) null else c.getInt(5),
                        ),
                    )
                }
            }
        } catch (e: Exception) {
            // Not set up yet: nothing to show.
        } finally {
            db.close()
        }
        return out
    }

    /** Open tasks with a reminder, due today or later. */
    fun reminders(context: Context): List<ReminderTask> {
        val db = open(context, false) ?: return emptyList()
        val out = mutableListOf<ReminderTask>()
        try {
            db.rawQuery(
                """
                SELECT t.id, t.title, t.due_date, t.due_minutes, t.reminder, l.name, ${moreColumn(db)}
                FROM tasks t LEFT JOIN lists l ON l.id = t.list_id
                WHERE t.completed_at IS NULL AND t.reminder IS NOT NULL ${active(db)}
                  AND t.due_date IS NOT NULL AND t.due_date >= ?
                """.trimIndent(),
                arrayOf(todayKey()),
            ).use { c ->
                while (c.moveToNext()) {
                    out += ReminderTask(
                        id = c.getLong(0),
                        title = c.getString(1),
                        dueKey = c.getString(2),
                        dueMinutes = if (c.isNull(3)) null else c.getInt(3),
                        reminder = c.getInt(4),
                        listName = if (c.isNull(5)) null else c.getString(5),
                        more = parseMore(if (c.isNull(6)) null else c.getString(6)),
                    )
                }
            }
        } catch (e: Exception) {
            // Older database (no reminder column yet) or busy: none this time.
        } finally {
            db.close()
        }
        return out
    }

    /** One open task, for a reminder about to show. Null if done or gone. */
    fun openTask(context: Context, id: Long): ReminderTask? {
        val db = open(context, false) ?: return null
        return try {
            db.rawQuery(
                """
                SELECT t.id, t.title, t.due_date, t.due_minutes, t.reminder, l.name
                FROM tasks t LEFT JOIN lists l ON l.id = t.list_id
                WHERE t.id = ? AND t.completed_at IS NULL
                """.trimIndent(),
                arrayOf(id.toString()),
            ).use { c ->
                if (!c.moveToFirst()) null else ReminderTask(
                    id = c.getLong(0),
                    title = c.getString(1),
                    dueKey = c.getString(2),
                    dueMinutes = if (c.isNull(3)) null else c.getInt(3),
                    reminder = if (c.isNull(4)) 0 else c.getInt(4),
                    listName = if (c.isNull(5)) null else c.getString(5),
                )
            }
        } catch (e: Exception) {
            null
        } finally {
            db.close()
        }
    }

    /** Ticks a task off (and its open subtasks). Does nothing if it's done. */
    fun complete(context: Context, id: Long) {
        val db = open(context, true) ?: return
        try {
            db.execSQL(
                """
                WITH RECURSIVE tree(id) AS (
                  SELECT ? UNION ALL SELECT t.id FROM tasks t JOIN tree ON t.parent_id = tree.id
                )
                UPDATE tasks SET completed_at = ?
                WHERE id IN (SELECT id FROM tree) AND completed_at IS NULL
                """.trimIndent(),
                arrayOf(id, System.currentTimeMillis()),
            )
        } catch (e: Exception) {
            // Leave it; the app shows the real state.
        } finally {
            db.close()
        }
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
