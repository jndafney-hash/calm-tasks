package com.calmtasks.calm_tasks

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.util.Calendar

/** A habit as stored in the app's `habits` table (lib/core/habits.dart). */
data class HabitRow(
    val id: Long,
    val name: String,
    val amount: Boolean,
    val target: Double,
    val unit: String,
    val repeat: Int,
    val weekdays: Int,
    val times: Int,
    val reminderMinutes: Int?,
    val createdKey: String,
    /** Day key → logged value. */
    val logs: Map<String, Double>,
) {
    val goal: Double get() = if (amount) target else 1.0

    fun valueOn(key: String): Double = logs[key] ?: 0.0
    fun doneOn(key: String): Boolean = valueOn(key) >= goal

    /**
     * Same rule as HabitIndex.dueOn in lib/core/habits.dart: change both.
     * repeat: 0 daily, 1 weekdays (bit0 = Monday), 2 times a week, 3 times a month.
     */
    fun dueOn(day: Calendar): Boolean {
        val key = Dates.key(day)
        if (key < createdKey) return false
        return when (repeat) {
            0 -> true
            1 -> {
                val monIndex = (day.get(Calendar.DAY_OF_WEEK) + 5) % 7
                weekdays and (1 shl monIndex) != 0
            }
            else -> {
                if (doneOn(key)) return true
                val from: Calendar
                val to: Calendar
                if (repeat == 3) {
                    from = Dates.monthStart(day)
                    to = Dates.addDays(
                        (from.clone() as Calendar).apply { add(Calendar.MONTH, 1) }, -1,
                    )
                } else {
                    from = Dates.weekStart(day)
                    to = Dates.addDays(from, 6)
                }
                val a = Dates.key(from)
                val b = Dates.key(to)
                logs.count { (k, v) -> k >= a && k <= b && v >= goal } < times
            }
        }
    }
}

/** Reads and logs habits straight from the app's SQLite file. */
object HabitDb {
    private fun open(context: Context, writable: Boolean): SQLiteDatabase? {
        val file = context.getDatabasePath("calm_tasks.db")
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

    /** Active habits with a reminder (or the one [onlyId]), with ~6 weeks of logs. */
    fun withReminders(context: Context, onlyId: Long? = null): List<HabitRow> {
        val db = open(context, false) ?: return emptyList()
        val out = mutableListOf<HabitRow>()
        try {
            val since = Dates.key(Dates.addDays(Dates.today(), -42))
            val where = if (onlyId != null) "id = $onlyId" else "reminder_minutes IS NOT NULL"
            db.rawQuery(
                """
                SELECT id, name, kind, target, unit, repeat, weekdays, times,
                  reminder_minutes, created_at
                FROM habits WHERE archived = 0 AND $where
                """.trimIndent(),
                null,
            ).use { c ->
                while (c.moveToNext()) {
                    val id = c.getLong(0)
                    val logs = HashMap<String, Double>()
                    db.rawQuery(
                        "SELECT day, value FROM habit_logs WHERE habit_id = ? AND day >= ?",
                        arrayOf(id.toString(), since),
                    ).use { l -> while (l.moveToNext()) logs[l.getString(0)] = l.getDouble(1) }
                    val created = Calendar.getInstance().apply { timeInMillis = c.getLong(9) }
                    out += HabitRow(
                        id = id,
                        name = c.getString(1),
                        amount = c.getInt(2) == 1,
                        target = if (c.isNull(3)) 1.0 else c.getDouble(3),
                        unit = c.getString(4) ?: "",
                        repeat = c.getInt(5),
                        weekdays = if (c.isNull(6)) 0x7F else c.getInt(6),
                        times = if (c.isNull(7)) 3 else c.getInt(7),
                        reminderMinutes = if (c.isNull(8)) null else c.getInt(8),
                        createdKey = Dates.key(Dates.midnight(created)),
                        logs = logs,
                    )
                }
            }
        } catch (e: Exception) {
            // Older database without habits: nothing to remind.
        } finally {
            db.close()
        }
        return out
    }

    fun habit(context: Context, id: Long): HabitRow? = withReminders(context, id).firstOrNull()

    /** Done: the goal for a yes/no habit, +1 (or the whole goal) for an amount. */
    fun log(context: Context, habit: HabitRow, dayKey: String, plusOne: Boolean) {
        val value = if (plusOne) habit.valueOn(dayKey) + 1 else habit.goal
        val db = open(context, true) ?: return
        try {
            db.execSQL(
                "INSERT OR REPLACE INTO habit_logs(habit_id, day, value) VALUES(?, ?, ?)",
                arrayOf<Any>(habit.id, dayKey, value),
            )
        } catch (e: Exception) {
            // Leave it; the app shows the real state.
        } finally {
            db.close()
        }
    }
}

/** "3", "2.5": amounts without a pointless ".0". */
fun formatAmount(v: Double): String =
    if (v == Math.floor(v)) v.toLong().toString() else "%.1f".format(v)
