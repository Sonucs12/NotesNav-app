package com.example.notesnav_app

import android.content.Context
import java.util.Calendar

internal class FocusSession(context: Context) {
    companion object {
        const val MINUTE = 60000L
        val apps = linkedMapOf(
            "com.instagram.android" to "Instagram",
            "com.facebook.katana" to "Facebook",
            "com.facebook.lite" to "Facebook Lite",
            "com.instagram.lite" to "Instagram Lite",
            "com.snapchat.android" to "Snapchat",
            "com.google.android.youtube" to "YouTube",
            "com.whatsapp" to "WhatsApp",
            "com.openai.chatgpt" to "ChatGPT",
            "com.twitter.android" to "X",
            "org.telegram.messenger" to "Telegram",
            "com.reddit.frontpage" to "Reddit",
            "com.zhiliaoapp.musically" to "TikTok"
        )
    }

    private val prefs = context.getSharedPreferences("study_focus", Context.MODE_PRIVATE)
    val grove = FocusGrove(prefs)
    val selected get() = prefs.getStringSet("apps", emptySet()).orEmpty()
    var notifications: Boolean
        get() = prefs.getBoolean("notifications", true)
        set(value) { prefs.edit().putBoolean("notifications", value).apply() }
    var commitment: Boolean
        get() = prefs.getBoolean("commitment", false)
        set(value) { prefs.edit().putBoolean("commitment", value).apply() }
    fun locked(now: Long) = manualEnd > now && prefs.getBoolean("locked", false)
    val duration get() = prefs.getInt("duration", 25)
    private val dailyMinutes get() = prefs.getInt("dailyMinutes", 25)
    val schedule get() = prefs.getInt("schedule", -1)
    val pause get() = prefs.getLong("pause", 0)
    private val manualEnd get() = prefs.getLong("end", 0)

    private fun scheduledStart(now: Long, offset: Int): Long {
        val day = Calendar.getInstance()
        day.timeInMillis = now
        day.add(Calendar.DATE, offset)
        day.set(Calendar.HOUR_OF_DAY, schedule / 60)
        day.set(Calendar.MINUTE, schedule % 60)
        day.set(Calendar.SECOND, 0)
        day.set(Calendar.MILLISECOND, 0)
        return day.timeInMillis
    }

    // Evaluate local time on demand, including sessions crossing midnight.
    fun deadline(now: Long): Long {
        if (manualEnd > now) return manualEnd
        if (schedule < 0) return 0
        val today = scheduledStart(now, 0)
        val start = if (today <= now) today else scheduledStart(now, -1)
        if (start <= prefs.getLong("skipThrough", 0)) return 0
        return (start + dailyMinutes * MINUTE).takeIf { it > now } ?: 0
    }

    fun configure(ids: Set<String>, minutes: Int, daily: Int, start: Boolean, now: Long) {
        require(ids.isNotEmpty() && apps.keys.containsAll(ids))
        require(minutes in 1..300 && daily in -1..1439)
        require(deadline(now) == 0L)
        val edit = prefs.edit().putStringSet("apps", ids).putInt("duration", minutes)
            .putLong("pause", 0)
        if (start) {
            val end = now + minutes * MINUTE
            edit.putLong("end", end).putLong("skipThrough", end - 1)
                .putBoolean("locked", commitment).putLong("growing", end)
        } else {
            edit.putLong("scheduleSaved", now).putInt("schedule", daily).putInt("dailyMinutes", minutes)
                .putLong("end", 0).putLong("skipThrough", 0)
        }
        edit.apply()
    }

    fun stop(now: Long, cancelDaily: Boolean = false) {
        val edit = prefs.edit().putLong("end", 0).putLong("pause", 0)
            .putLong("skipThrough", now).putLong("growing", 0).putBoolean("locked", false)
        if (!cancelDaily && deadline(now) > now) grove.interrupt(edit)
        if (cancelDaily) edit.putInt("schedule", -1)
        edit.apply()
    }

    fun takeBreak(now: Long, resume: Boolean) {
        val end = deadline(now)
        require(end > now && !locked(now))
        prefs.edit().putLong("pause", if (resume) 0L else minOf(end, now + 5 * MINUTE)).apply()
    }

    private fun dayKey(now: Long): Int {
        val date = Calendar.getInstance()
        date.timeInMillis = now
        return date.get(Calendar.YEAR) * 1000 + date.get(Calendar.DAY_OF_YEAR)
    }

    private fun attempts(now: Long): Int =
        if (prefs.getInt("day", 0) == dayKey(now)) prefs.getInt("count", 0) else 0

    private fun blockedToday(now: Long): Set<String> =
        if (prefs.getInt("day", 0) == dayKey(now))
            prefs.getStringSet("blockedApps", emptySet()).orEmpty()
        else emptySet()

    fun record(now: Long, id: String) {
        val blocked = blockedToday(now) + id
        prefs.edit().putInt("day", dayKey(now)).putInt("count", attempts(now) + 1)
            .putStringSet("blockedApps", blocked).apply()
    }

    // Settle the previous timer state before changing it. Only today's total is retained.
    fun accountUntil(now: Long) {
        val midnight = Calendar.getInstance().apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val last = prefs.getLong("checkpoint", now)
        val from = maxOf(last, midnight, pause)
        val edit = prefs.edit()
        var completed = 0
        val growing = prefs.getLong("growing", 0)
        if (growing in 1L..now) {
            completed++
            edit.putLong("growing", 0)
        }
        var total = if (last >= midnight && last <= now) prefs.getLong("studyMs", 0) else 0L
        fun elapsed(start: Long, end: Long): Long =
            (minOf(now, end) - maxOf(from, start)).coerceAtLeast(0L)
        total += elapsed(manualEnd - duration * MINUTE, manualEnd)
        if (schedule >= 0) {
            // Include elapsed scheduled timers even if the notification was disabled.
            val saved = prefs.getLong("scheduleSaved", Long.MAX_VALUE)
            val since = maxOf(last, saved, prefs.getLong("skipThrough", 0))
            val days = ((now - since).coerceAtLeast(0L) / 86400000L + 2).coerceAtMost(36525L)
            for (offset in -days.toInt()..0) {
                val start = scheduledStart(now, offset)
                if (start > prefs.getLong("skipThrough", 0)) {
                    val finish = start + dailyMinutes * MINUTE
                    total += elapsed(start, finish)
                    if (start >= saved && finish > last && finish <= now) completed++
                }
            }
        }
        if (completed > 0) {
            edit.putLong("completionId", now)
                .putString("completionApps", selected.joinToString(","))
                .putInt("completionTrees", treesAfterCompletion(completed))
        }
        grove.complete(edit, completed)
        edit.putLong("checkpoint", now).putLong("studyMs", total).apply()
    }

    private fun treesAfterCompletion(count: Int) =
        prefs.getInt("trees", 0) + count

    fun acknowledgeCompletion() {
        prefs.edit().remove("completionId").remove("completionApps")
            .remove("completionTrees").apply()
    }

    fun snapshot(now: Long, enabled: Boolean): Map<String, Any> {
        val end = deadline(now)
        val next = if (schedule < 0) 0L else {
            val today = scheduledStart(now, 0)
            if (today > now) today else scheduledStart(now, 1)
        }
        return grove.snapshot() + mapOf(
            "completionId" to prefs.getLong("completionId", 0),
            "completionApps" to prefs.getString("completionApps", "").orEmpty()
                .split(",").filter { it.isNotEmpty() },
            "completionTrees" to prefs.getInt("completionTrees", 0),
            "notifications" to notifications, "commitment" to commitment,
            "locked" to locked(now),
            "enabled" to enabled, "apps" to apps, "selected" to selected.toList(),
            "dailyMinutes" to dailyMinutes, "duration" to duration, "schedule" to schedule, "end" to end,
            "pause" to pause.coerceAtMost(end), "next" to next,
            "studyMs" to prefs.getLong("studyMs", 0),
            "sessionMs" to (if (manualEnd > now) duration else dailyMinutes) * MINUTE,
            "attempts" to attempts(now), "blockedApps" to blockedToday(now).toList()
        )
    }
}
