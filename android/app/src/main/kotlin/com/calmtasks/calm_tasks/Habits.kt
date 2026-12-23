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
    val color: Int = 0xFF5B8DB8.toInt(),
    /** How much one tap adds (amount habits). */
    val step: Double = 1.0,
    /** Shown as a glass (water). */
    val glass: Boolean = false,
    /** Index into the app's habitIcons (lib/ui/habits/habit_style.dart). */
    val icon: Int = 0,
    /** Has fields to fill in (distance, time…): logging opens the app. */
    val hasFields: Boolean = false,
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
    fun withReminders(context: Context, onlyId: Long? = null, sinceKey: String? = null): List<HabitRow> =
        query(
            context,
            if (onlyId != null) "id = $onlyId" else "reminder_minutes IS NOT NULL",
            sinceKey = sinceKey,
        )

    fun habit(context: Context, id: Long, sinceKey: String? = null): HabitRow? =
        withReminders(context, id, sinceKey).firstOrNull()

    /** Every active habit, with logs from [sinceKey] (yyyy-MM-dd) on. */
    fun all(context: Context, sinceKey: String? = null): List<HabitRow> =
        query(context, "1 = 1", sinceKey = sinceKey)

    /** The habit the water widget shows: the first glass habit. */
    fun glassHabit(context: Context, sinceKey: String? = null): HabitRow? =
        query(context, "glass = 1 AND kind = 1", "sort_order, id", limit = 1, sinceKey = sinceKey).firstOrNull()

    private fun query(
        context: Context,
        where: String,
        order: String = "sort_order, id",
        limit: Int? = null,
        sinceKey: String? = null,
    ): List<HabitRow> {
        val db = open(context, false) ?: return emptyList()
        val out = mutableListOf<HabitRow>()
        try {
            val fortyTwo = Dates.key(Dates.addDays(Dates.today(), -42))
            val since = if (sinceKey != null && sinceKey < fortyTwo) sinceKey else fortyTwo
            // step / glass / color arrive with schema v4; older files fail here.
            db.rawQuery(
                """
                SELECT id, name, kind, target, unit, repeat, weekdays, times,
                  reminder_minutes, created_at, color, step, glass, icon, measures
                FROM habits WHERE archived = 0 AND $where ORDER BY $order
                ${if (limit != null) "LIMIT $limit" else ""}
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
                        color = c.getInt(10),
                        step = if (c.isNull(11)) 1.0 else c.getDouble(11).takeIf { it > 0 } ?: 1.0,
                        glass = c.getInt(12) == 1,
                        icon = c.getInt(13),
                        hasFields = (c.getString(14) ?: "").let { it.length > 2 && it.contains("{") },
                    )
                }
            }
        } catch (e: Exception) {
            // Older database without habits: nothing to show.
        } finally {
            db.close()
        }
        return out
    }

    /** Adds [amount] to [dayKey]'s total, as a log entry (like the app's + Glass). */
    fun addAmount(context: Context, habit: HabitRow, dayKey: String, amount: Double) {
        val db = open(context, true) ?: return
        try {
            db.beginTransaction()
            val now = System.currentTimeMillis()
            try {
                db.execSQL(
                    "INSERT INTO habit_entries(habit_id, day, at, amount, data, note) VALUES(?, ?, ?, ?, '', '')",
                    arrayOf<Any>(habit.id, dayKey, now, amount),
                )
            } catch (_: Exception) {
                // No entries table yet: the total still counts.
            }
            setValue(db, habit.id, dayKey, habit.valueOn(dayKey) + amount)
            db.setTransactionSuccessful()
        } catch (e: Exception) {
            // Leave it; the app shows the real state.
        } finally {
            try { db.endTransaction() } catch (_: Exception) {}
            db.close()
        }
    }

    /** Takes off the newest added amount today (or one step). */
    fun undoAmount(context: Context, habit: HabitRow, dayKey: String) {
        val db = open(context, true) ?: return
        try {
            db.beginTransaction()
            var minus = habit.step
            try {
                db.rawQuery(
                    "SELECT id, amount FROM habit_entries WHERE habit_id = ? AND day = ? AND amount > 0 ORDER BY at DESC, id DESC LIMIT 1",
                    arrayOf(habit.id.toString(), dayKey),
                ).use { c ->
                    if (c.moveToFirst()) {
                        minus = c.getDouble(1)
                        db.execSQL("DELETE FROM habit_entries WHERE id = ?", arrayOf<Any>(c.getLong(0)))
                    }
                }
            } catch (_: Exception) {
            }
            setValue(db, habit.id, dayKey, maxOf(0.0, habit.valueOn(dayKey) - minus))
            db.setTransactionSuccessful()
        } catch (e: Exception) {
        } finally {
            try { db.endTransaction() } catch (_: Exception) {}
            db.close()
        }
    }

    private fun setValue(db: SQLiteDatabase, habitId: Long, dayKey: String, value: Double) {
        if (value <= 0) {
            db.execSQL(
                "DELETE FROM habit_logs WHERE habit_id = ? AND day = ?",
                arrayOf<Any>(habitId, dayKey),
            )
        } else {
            db.execSQL(
                "INSERT OR REPLACE INTO habit_logs(habit_id, day, value) VALUES(?, ?, ?)",
                arrayOf<Any>(habitId, dayKey, value),
            )
        }
    }

    /** Not done any more (a ticked yes/no habit tapped again). */
    fun clear(context: Context, habit: HabitRow, dayKey: String) {
        val db = open(context, true) ?: return
        try {
            setValue(db, habit.id, dayKey, 0.0)
        } catch (_: Exception) {
        } finally {
            db.close()
        }
    }

    /** Done: the goal (the rest of it, for an amount); plusOne adds one step. */
    fun log(context: Context, habit: HabitRow, dayKey: String, plusOne: Boolean) {
        if (habit.amount) {
            val add = if (plusOne) habit.step else habit.goal - habit.valueOn(dayKey)
            if (add > 0) addAmount(context, habit, dayKey, add)
            return
        }
        val value = habit.goal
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
