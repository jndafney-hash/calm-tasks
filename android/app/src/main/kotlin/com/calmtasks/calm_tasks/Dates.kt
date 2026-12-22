package com.calmtasks.calm_tasks

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/** Plain-day helpers on java.util.Calendar (minSdk 24 has no java.time). */
object Dates {
    private fun keyFormat() = SimpleDateFormat("yyyy-MM-dd", Locale.US)

    fun key(c: Calendar): String = keyFormat().format(c.time)

    /** Midnight of the day [key] names, or today if it can't be read. */
    fun parse(key: String?): Calendar {
        val c = Calendar.getInstance()
        if (key != null) {
            try {
                keyFormat().parse(key)?.let { c.time = it }
            } catch (_: Exception) {
            }
        }
        return midnight(c)
    }

    fun today(): Calendar = midnight(Calendar.getInstance())

    fun midnight(c: Calendar): Calendar = (c.clone() as Calendar).apply {
        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }

    fun addDays(c: Calendar, days: Int): Calendar =
        (c.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, days) }

    /** First day of [c]'s week, by the phone's locale. */
    fun weekStart(c: Calendar): Calendar {
        val first = Calendar.getInstance().firstDayOfWeek
        val back = (c.get(Calendar.DAY_OF_WEEK) - first + 7) % 7
        return addDays(c, -back)
    }

    fun monthStart(c: Calendar): Calendar =
        (c.clone() as Calendar).apply { set(Calendar.DAY_OF_MONTH, 1) }

    /** When a reminder fires: due day + (time or 9:00) - minutes before. */
    fun reminderAt(dueKey: String, dueMinutes: Int?, before: Int): Long {
        val c = parse(dueKey)
        c.add(Calendar.MINUTE, (dueMinutes ?: DEFAULT_REMINDER_MINUTES) - before)
        return c.timeInMillis
    }

    fun format(pattern: String, c: Calendar): String =
        SimpleDateFormat(pattern, Locale.getDefault()).format(c.time)

    const val DEFAULT_REMINDER_MINUTES = 9 * 60
}
