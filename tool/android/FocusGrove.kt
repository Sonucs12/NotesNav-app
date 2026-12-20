package com.example.notesnav_app

import android.content.SharedPreferences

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
        if (trees == 0) return
        edit.putInt("strength", maxOf(0, strength - 18))
            .putInt("soilWater", maxOf(0, water - 12))
            .putInt("soilFood", maxOf(0, nutrients - 8))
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

    fun snapshot() = mapOf(
        "trees" to trees, "water" to water, "nutrients" to nutrients,
        "drops" to drops, "feed" to feed, "unfinished" to unfinished,
        "health" to (strength * 2 + water + nutrients) / 4
    )
}
