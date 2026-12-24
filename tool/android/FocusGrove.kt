package com.example.notesnav_app

import android.content.SharedPreferences
import java.util.Calendar

internal class SocialDay {
    private val times = LongArray(4)
    var observed = false
        private set

    fun add(id: String, ms: Long) {
        if (ms <= 0) return
        observed = true
        val group = when (id) {
            "com.instagram.android", "com.instagram.lite" -> 0
            "com.snapchat.android" -> 1
            "com.facebook.katana", "com.facebook.lite" -> 2
            "com.zhiliaoapp.musically", "com.ss.android.ugc.trill",
            "com.twitter.android", "com.reddit.frontpage" -> 3
            else -> return
        }
        times[group] += ms
    }

    val socialMs get() = times.sum()
    fun totals() = times.toList()
}

// Grove updates share the timer's editor, so rewards and the checkpoint move together.
internal class FocusGrove(private val prefs: SharedPreferences) {
    private val trees get() = prefs.getInt("trees", 0).coerceAtLeast(0)
    private val health get() = prefs.getInt("groveHealth", 100).coerceIn(0, 100)
    private val growthMs get() = prefs.getLong("groveGrowthMs", 0).coerceAtLeast(0)
    private val completions get() = prefs.getInt("focusCompletions", 0).coerceAtLeast(0)
    private val drops get() = prefs.getInt("drops", if (trees > 0) 1 else 0).coerceAtLeast(0)
    private val feed get() = prefs.getInt("feed", if (trees > 0) 1 else 0).coerceAtLeast(0)
    private val unfinished get() = prefs.getInt("unfinished", 0)
    private val bonus get() = prefs.getInt("greenDays", 0)

    init {
        if (prefs.getInt("groveVersion", 0) < 2) {
            val legacyHealth = (prefs.getInt("strength", 100) * 2 +
                prefs.getInt("soilWater", 85) + prefs.getInt("soilFood", 90)) / 4
            // Keep every earned tree and supply. Old timers did not retain duration history;
            // do not invent focus minutes, or award them again on the first new checkpoint.
            val legacyCount = trees
            val initialHealth = if (legacyCount == 0 && legacyHealth >= 93) 100
                else legacyHealth.coerceIn(0, 100)
            prefs.edit().putInt("groveVersion", 2)
                .putInt("groveHealth", initialHealth)
                .putInt("legacyTrees", legacyCount)
                .putLong("groveGrowthMs", 0)
                .putInt("focusCompletions", (legacyCount - bonus).coerceAtLeast(0))
                .putInt("drops", drops).putInt("feed", feed).apply()
        }
    }

    private fun plus(value: Int, amount: Int) =
        (value.toLong() + amount).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()

    // Growth, rewards and session accounting share one edit, including on restart.
    fun advance(edit: SharedPreferences.Editor, elapsed: Long, completed: Int): Int {
        val growth = GroveRules.advance(growthMs, elapsed)
        val mature = plus(trees, growth.mature)
        if (elapsed > 0) {
            edit.putLong("groveGrowthMs", growth.total).putInt("trees", mature)
                .putInt("drops", plus(drops, growth.supplies))
                .putInt("feed", plus(feed, growth.supplies))
                .putInt("groveHealth", GroveRules.recover(health, minOf(growth.supplies, 50) * 2))
        }
        if (completed > 0) edit.putInt("focusCompletions", plus(completions, completed))
        return mature
    }

    fun interrupt(edit: SharedPreferences.Editor) {
        edit.putInt("unfinished", plus(unfinished, 1))
            .putInt("groveHealth", GroveRules.damage(health, GroveRules.SESSION_EXIT_LOSS))
    }

    fun appBreak(edit: SharedPreferences.Editor, minutes: Int) {
        edit.putInt("groveHealth", GroveRules.damage(health, GroveRules.breakLoss(minutes)))
    }

    fun appExit(edit: SharedPreferences.Editor) {
        edit.putInt("groveHealth", GroveRules.damage(health, GroveRules.APP_EXIT_LOSS))
    }

    fun care(watering: Boolean) {
        if (health >= 100) return
        val edit = prefs.edit()
        if (watering) {
            if (drops <= 0) return
            edit.putInt("drops", drops - 1)
        } else {
            if (feed <= 0) return
            edit.putInt("feed", feed - 1)
        }
        edit.putInt("groveHealth", GroveRules.recover(health,
            if (watering) GroveRules.WATER_RECOVERY else GroveRules.FEED_RECOVERY)).apply()
    }

    // Catch up when Focus Mode opens. Local calendar boundaries handle clock changes.
    fun historyDays(now: Long): List<Long> {
        val date = Calendar.getInstance().apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val first = prefs.getLong("socialSince", date.timeInMillis)
        val days = mutableListOf(date.timeInMillis)
        while (days.size < 8 && date.timeInMillis > first) {
            date.add(Calendar.DATE, -1)
            if (date.timeInMillis >= first) days.add(date.timeInMillis)
        }
        return days.reversed()
    }

    private fun dayKey(time: Long): Int {
        val day = Calendar.getInstance().apply { timeInMillis = time }
        return day.get(Calendar.YEAR) * 1000 + day.get(Calendar.DAY_OF_YEAR)
    }

    // Called on the main thread alongside care and timer updates. Never award
    // the current day early or count an empty history as a low-use day.
    fun updateDays(days: List<Long>, scores: List<SocialDay>?) {
        val today = days.last()
        if (today < prefs.getLong("socialSince", 0)) return
        if (scores == null) {
            prefs.edit().remove("socialSince").remove("socialTotals").apply()
            return
        }
        for ((i, score) in scores.withIndex()) {
            val key = dayKey(days[i])
            if (!score.observed || key <= prefs.getInt("socialSettled", 0)) continue
            val closed = i < days.lastIndex
            if (!closed && score.socialMs <= 120 * GroveRules.MINUTE) continue
            val edit = prefs.edit().putInt("socialSettled", key)
            if (closed && score.socialMs <= 60 * GroveRules.MINUTE) {
                // Daily low-use rewards support care, never conjure a mature tree.
                edit.putInt("greenDays", plus(bonus, 1))
                    .putInt("groveHealth", GroveRules.recover(health, 2))
                    .putInt("drops", plus(drops, 1)).putInt("feed", plus(feed, 1))
            } else if (score.socialMs > 120 * GroveRules.MINUTE) {
                edit.putInt("groveHealth", GroveRules.damage(health, 4))
            }
            edit.apply()
        }
        prefs.edit().putLong("socialSince", today)
            .putString("socialTotals", scores.last().totals().joinToString(",")).apply()
    }

    fun snapshot() = mapOf<String, Any>(
        "greenDays" to bonus,
        "social" to (prefs.getString("socialTotals", null)?.split(",")
            ?.mapNotNull { it.toLongOrNull() } ?: emptyList<Long>()),
        "groveVersion" to 2,
        "trees" to trees, "legacyTrees" to prefs.getInt("legacyTrees", 0),
        "growthMs" to growthMs, "focusCompletions" to completions,
        "drops" to drops, "feed" to feed, "unfinished" to unfinished,
        "health" to health
    )
}
