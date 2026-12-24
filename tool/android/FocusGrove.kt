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

    val points get() = (2 * times.sum() - times[3] + 59999L) / 60000L
    fun totals() = times.toList()
}

// Grove updates share the timer's editor, so rewards and the checkpoint move together.
internal class FocusGrove(private val prefs: SharedPreferences) {
    private val trees get() = prefs.getInt("trees", 0)
    private val water get() = prefs.getInt("soilWater", 85)
    private val nutrients get() = prefs.getInt("soilFood", 90)
    private val strength get() = prefs.getInt("strength", 100)
    private val drops get() = prefs.getInt("drops", if (trees > 0) 1 else 0)
    private val feed get() = prefs.getInt("feed", if (trees > 0) 1 else 0)
    private val unfinished get() = prefs.getInt("unfinished", 0)

    fun complete(edit: SharedPreferences.Editor, count: Int) {
        if (count <= 0) return
        edit.putInt("trees", trees + count)
            .putInt("drops", drops + count)
            .putInt("feed", feed + count)
            .putInt("strength", minOf(100, strength + 12 * count))
            .putInt("soilWater", maxOf(0, water - 5 * count))
            .putInt("soilFood", maxOf(0, nutrients - 3 * count))
    }

    fun interrupt(edit: SharedPreferences.Editor) {
        edit.putInt("unfinished", unfinished + 1)
        edit.putInt("strength", maxOf(0, strength - 18))
            .putInt("soilWater", maxOf(0, water - 12))
            .putInt("soilFood", maxOf(0, nutrients - 8))
    }

    // Individual breaks cost less than releasing an app for the rest of the timer.
    // Apply even before the first tree, so an interrupted first session has an effect.
    fun appBreak(edit: SharedPreferences.Editor, minutes: Int) {
        edit.putInt("strength", maxOf(0, strength - 2 * minutes))
            .putInt("soilWater", maxOf(0, water - minutes))
    }

    fun appExit(edit: SharedPreferences.Editor) {
        edit.putInt("strength", maxOf(0, strength - 18))
            .putInt("soilWater", maxOf(0, water - 8))
            .putInt("soilFood", maxOf(0, nutrients - 5))
    }

    fun care(watering: Boolean) {
        if (trees == 0) return
        val edit = prefs.edit()
        if (watering) {
            if (drops <= 0 || water >= 100) return
            edit.putInt("drops", drops - 1).putInt("soilWater", minOf(100, water + 25))
        } else {
            if (feed <= 0 || nutrients >= 100) return
            edit.putInt("feed", feed - 1).putInt("soilFood", minOf(100, nutrients + 25))
        }
        edit.putInt("strength", minOf(100, strength + 8)).apply()
    }

    private val bonus get() = prefs.getInt("greenDays", 0)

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
            if (!closed && score.points <= 120L) continue
            val edit = prefs.edit().putInt("socialSettled", key)
            if (closed && score.points <= 60L) {
                edit.putInt("trees", trees + 1).putInt("greenDays", bonus + 1)
                    .putInt("soilWater", minOf(100, water + 10))
                    .putInt("soilFood", minOf(100, nutrients + 8))
                    .putInt("strength", minOf(100, strength + 12))
                    .putInt("drops", drops + 1).putInt("feed", feed + 1)
            } else if (score.points > 120L && trees > 0) {
                edit.putInt("soilWater", maxOf(0, water - 18))
                    .putInt("soilFood", maxOf(0, nutrients - 12))
                    .putInt("strength", maxOf(0, strength - 24))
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
        "trees" to trees, "water" to water, "nutrients" to nutrients,
        "drops" to drops, "feed" to feed, "unfinished" to unfinished,
        "health" to (strength * 2 + water + nutrients) / 4
    )
}
