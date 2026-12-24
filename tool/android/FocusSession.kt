package com.example.notesnav_app

import android.content.Context
import java.util.Calendar

internal class FocusSession(context: Context) {
    companion object {
        const val MINUTE = 60000L
        const val BREAK_MINUTES = 2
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
    private val pause get() = prefs.getLong("pause", 0)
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

    private fun restrictionsFor(end: Long, now: Long): FocusAppRestrictions {
        if (end <= 0L) return FocusAppRestrictions(selected)
        if (prefs.getLong("overrideEnd", 0) != end) {
            // Preserve an in-progress break from the previous app version.
            val legacy = pause.coerceAtMost(end)
            return FocusAppRestrictions(selected, breaks = if (legacy > now)
                selected.associateWith { FocusAppBreak(legacy, 5 * MINUTE) } else emptyMap())
        }
        val exited = prefs.getStringSet("exitedApps", emptySet()).orEmpty().intersect(selected)
        val breaks = prefs.getStringSet("appBreaks", emptySet()).orEmpty().mapNotNull { entry ->
            val parts = entry.split('|')
            if (parts.size != 3) return@mapNotNull null
            val until = parts[1].toLongOrNull() ?: return@mapNotNull null
            val duration = parts[2].toLongOrNull() ?: return@mapNotNull null
            if (parts[0] !in selected || until > end || duration <= 0L) return@mapNotNull null
            parts[0] to FocusAppBreak(until, duration)
        }.toMap()
        return FocusAppRestrictions(selected, exited, breaks)
    }

    fun isBlocked(id: String, now: Long): Boolean {
        val end = deadline(now)
        return end > now && restrictionsFor(end, now).isBlocked(id, now)
    }

    /** A live per-app deadline, or zero when no break is active. */
    fun breakDeadline(id: String, now: Long): Long {
        val end = deadline(now)
        return if (end > now) restrictionsFor(end, now).liveBreaks(now)[id]?.until ?: 0L
            else 0L
    }

    private fun saveRestrictions(edit: android.content.SharedPreferences.Editor,
        end: Long, state: FocusAppRestrictions) {
        edit.putLong("overrideEnd", end).putStringSet("exitedApps", state.exited)
            .putStringSet("appBreaks", state.breaks.map { (id, rest) ->
                "$id|${rest.until}|${rest.duration}"
            }.toSet()).putLong("pause", 0)
    }

    private fun clearRestrictions(edit: android.content.SharedPreferences.Editor) {
        edit.remove("overrideEnd").remove("exitedApps").remove("appBreaks").putLong("pause", 0)
    }

    fun configure(ids: Set<String>, minutes: Int, daily: Int, start: Boolean, now: Long) {
        require(ids.isNotEmpty() && apps.keys.containsAll(ids))
        require(minutes in 1..300 && daily in -1..1439)
        require(deadline(now) == 0L)
        accountUntil(now)
        val edit = prefs.edit().putStringSet("apps", ids).putInt("duration", minutes)
            .putLong("pause", 0)
        clearRestrictions(edit)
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
        accountUntil(now)
        val edit = prefs.edit().putLong("end", 0).putLong("pause", 0)
            .putLong("skipThrough", now).putLong("growing", 0).putBoolean("locked", false)
        clearRestrictions(edit)
        if (!cancelDaily && deadline(now) > now) grove.interrupt(edit)
        if (cancelDaily) edit.putInt("schedule", -1)
        edit.apply()
    }

    fun changeApp(now: Long, expectedEnd: Long, id: String, action: String, minutes: Int = 0,
        verifiedExit: Boolean = false) {
        val end = deadline(now)
        require(end > now && end == expectedEnd)
        val old = restrictionsFor(end, now)
        // Validate first. Settle elapsed time with the old restrictions before mutating them.
        val next = when (action) {
            "appBreak" -> {
                require(!locked(now))
                old.takeBreak(id, minutes, now, end)
            }
            "appResume" -> {
                require(!locked(now))
                old.resume(id, now)
            }
            "appExit" -> {
                require(!locked(now) || verifiedExit)
                old.exit(id, now)
            }
            else -> error("Unknown app action")
        }
        if (next.activeApps.isEmpty()) {
            stop(now)
            return
        }
        accountUntil(now)
        val edit = prefs.edit()
        when (action) {
            "appBreak" -> grove.appBreak(edit, minutes)
            "appExit" -> grove.appExit(edit)
        }
        saveRestrictions(edit, end, next)
        edit.apply()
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

    // Settle daily timer totals and lifetime grove growth in the same persisted edit.
    fun accountUntil(now: Long) {
        if (prefs.getLong("checkpoint", -1) == now &&
            prefs.getLong("groveCheckpoint", -1) == now) return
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
        val growthFrom = prefs.getLong("groveCheckpoint", now)
        var growthElapsed = 0L
        fun accrueGrowth(start: Long, finish: Long) {
            if (finish <= 0L || finish <= growthFrom || now <= growthFrom) return
            val fromTime = maxOf(start, growthFrom)
            val until = minOf(now, finish)
            val restrictions = restrictionsFor(finish, fromTime)
            growthElapsed += GroveRules.eligibleMillis(fromTime, until, restrictions.breaks.values)
        }
        var completed = 0
        var completedEnd = 0L
        val growing = prefs.getLong("growing", 0)
        if (growing in 1L..now) {
            completed++
            completedEnd = growing
            edit.putLong("growing", 0)
        }
        var total = if (last >= midnight && last <= now) prefs.getLong("studyMs", 0) else 0L
        fun elapsed(start: Long, end: Long): Long =
            (minOf(now, end) - maxOf(from, start)).coerceAtLeast(0L)
        total += elapsed(manualEnd - duration * MINUTE, manualEnd)
        accrueGrowth(manualEnd - duration * MINUTE, manualEnd)
        if (schedule >= 0) {
            // Include elapsed scheduled timers even if the notification was disabled.
            val saved = prefs.getLong("scheduleSaved", Long.MAX_VALUE)
            val since = maxOf(minOf(last, growthFrom), saved, prefs.getLong("skipThrough", 0))
            val days = ((now - since).coerceAtLeast(0L) / 86400000L + 2).coerceAtMost(36525L)
            for (offset in -days.toInt()..0) {
                val start = scheduledStart(now, offset)
                if (start > prefs.getLong("skipThrough", 0)) {
                    val finish = start + dailyMinutes * MINUTE
                    total += elapsed(start, finish)
                    if (finish > saved) accrueGrowth(maxOf(start, saved), finish)
                    if (finish > saved && finish > maxOf(last, prefs.getLong("groveCheckpoint", last)) && finish <= now) {
                        completed++
                        completedEnd = maxOf(completedEnd, finish)
                    }
                }
            }
        }
        val mature = grove.advance(edit, growthElapsed, completed)
        if (completed > 0) {
            edit.putLong("completionId", now)
                .putString("completionApps", restrictionsFor(completedEnd, now).activeApps.joinToString(","))
                .putInt("completionTrees", mature)
        }
        edit.putLong("groveCheckpoint", maxOf(growthFrom, now))
            .putLong("checkpoint", now).putLong("studyMs", total).apply()
    }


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
        val restrictions = restrictionsFor(end, now)
        val breaks = restrictions.liveBreaks(now)
        return grove.snapshot() + mapOf(
            "completionId" to prefs.getLong("completionId", 0),
            "completionApps" to prefs.getString("completionApps", "").orEmpty()
                .split(",").filter { it.isNotEmpty() },
            "completionTrees" to prefs.getInt("completionTrees", 0),
            "notifications" to notifications, "commitment" to commitment,
            "locked" to locked(now),
            "enabled" to enabled, "apps" to apps, "selected" to selected.toList(),
            "snapshotAt" to now,
            "dailyMinutes" to dailyMinutes, "duration" to duration, "schedule" to schedule, "end" to end,
            "pause" to 0L, "next" to next,
            "activeApps" to restrictions.activeApps.toList(),
            "appBreaks" to breaks.mapValues { (_, rest) ->
                mapOf("until" to rest.until, "duration" to rest.duration)
            },
            "studyMs" to prefs.getLong("studyMs", 0),
            "sessionMs" to (if (manualEnd > now) duration else dailyMinutes) * MINUTE,
            "attempts" to attempts(now), "blockedApps" to blockedToday(now).toList()
        )
    }
}
