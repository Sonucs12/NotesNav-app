package com.example.notesnav_app

/** Persisted growth uses milliseconds; rounding is presentation-only. */
internal object GroveRules {
    const val MINUTE = 60_000L
    const val TREE_MS = 300 * MINUTE
    const val SUPPLY_MS = 30 * MINUTE
    const val WATER_RECOVERY = 6
    const val FEED_RECOVERY = 10
    const val APP_EXIT_LOSS = 5
    const val SESSION_EXIT_LOSS = 8
    const val MIN_HEALTH = 10

    fun breakLoss(minutes: Int) = ((minutes + 1) / 2).coerceIn(1, 5)
    fun damage(health: Int, loss: Int) = (health - loss).coerceAtLeast(minOf(health, MIN_HEALTH))
    fun recover(health: Int, amount: Int) = (health + amount).coerceAtMost(100)

    fun socialRewardMinutes(ms: Long): Int = when {
        ms < 30 * MINUTE -> 30
        ms <= 60 * MINUTE -> 15
        else -> 0
    }

    fun socialHealthLoss(ms: Long): Int = when {
        ms > 180 * MINUTE -> 10
        ms > 120 * MINUTE -> 5
        else -> 0
    }

    data class Growth(val total: Long, val mature: Int, val supplies: Int)

    fun advance(previous: Long, elapsed: Long): Growth {
        val total = previous + elapsed.coerceIn(0, Long.MAX_VALUE - previous)
        return Growth(total,
            (total / TREE_MS - previous / TREE_MS).coerceAtMost(Int.MAX_VALUE.toLong()).toInt(),
            (total / SUPPLY_MS - previous / SUPPLY_MS).coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
    }

    /** A break on any app pauses growth; overlapping breaks are counted only once. */
    fun eligibleMillis(from: Long, to: Long, breaks: Collection<FocusAppBreak>): Long {
        if (to <= from) return 0
        var cursor = from
        var excluded = 0L
        for (rest in breaks.sortedBy { it.until - it.duration }) {
            val start = maxOf(from, rest.until - rest.duration, cursor)
            val end = minOf(to, rest.until)
            if (end > start) {
                excluded += end - start
                cursor = end
            }
        }
        return (to - from - excluded).coerceAtLeast(0)
    }
}
