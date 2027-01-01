package com.example.notesnav_app

import android.content.Context
import java.util.Calendar

internal fun groveRegression(now: Long) {
    val minute = GroveRules.MINUTE
    val instagram = "com.instagram.android"
    val youtube = "com.google.android.youtube"

    // Existing installations retain all earned trees, prior health, and supplies.
    val upgraded = Context()
    val prefs = upgraded.getSharedPreferences("study_focus", Context.MODE_PRIVATE)
    prefs.edit().putInt("trees", 7).putInt("greenDays", 3)
        .putInt("strength", 80).putInt("soilWater", 60).putInt("soilFood", 80)
        .putInt("drops", 4).putInt("feed", 2).apply()
    val legacy = FocusSession(upgraded)
    val old = legacy.grove.snapshot()
    check(old["trees"] == 7 && old["legacyTrees"] == 7)
    check(old["focusCompletions"] == 4 && old["growthMs"] == 0L)
    check(old["health"] == 75 && old["drops"] == 4 && old["feed"] == 2)
    check(FocusSession(upgraded).grove.snapshot() == old)

    // Growth is cumulative, milestone based, and never re-awarded on restart.
    val context = Context()
    val session = FocusSession(context)
    session.configure(setOf(instagram, youtube), 300, -1, true, now)
    val end = session.deadline(now)
    session.accountUntil(now + 29 * minute)
    check(session.grove.snapshot()["drops"] == 0)
    session.accountUntil(now + 30 * minute)
    check(session.grove.snapshot()["drops"] == 1)
    val restarted = FocusSession(context)
    restarted.accountUntil(end)
    val mature = restarted.grove.snapshot()
    check(mature["trees"] == 1 && mature["growthMs"] == 300 * minute)
    check(mature["drops"] == 10 && mature["feed"] == 10)
    check(mature["focusCompletions"] == 1)
    restarted.accountUntil(end)
    check(FocusSession(context).grove.snapshot() == mature)

    // Leaving early keeps credited minutes and the mature tree, but dries
    // the current tree a little. Care restores a bounded amount of health.
    val next = end + minute
    restarted.configure(setOf(instagram, youtube), 25, -1, true, next)
    restarted.stop(next + 12 * minute)
    val early = restarted.grove.snapshot()
    check(early["growthMs"] == 312 * minute && early["trees"] == 1)
    check(early["health"] == 92 && early["unfinished"] == 1)
    restarted.grove.care(true)
    val watered = restarted.grove.snapshot()
    check(watered["health"] == 98 && watered["drops"] == 9)
    restarted.grove.care(false)
    check(restarted.grove.snapshot()["health"] == 100)
    check(restarted.grove.snapshot()["feed"] == 9)
    restarted.grove.care(false)
    check(restarted.grove.snapshot()["feed"] == 9)

    // Health loss never destroys old trees, and remains recoverable.
    repeat(30) {
        val edit = prefs.edit()
        legacy.grove.interrupt(edit)
        edit.apply()
    }
    check(legacy.grove.snapshot()["health"] == 10)
    check(legacy.grove.snapshot()["trees"] == 7)
    check(GroveRules.damage(3, 8) == 3)
    check(GroveRules.breakLoss(1) == 1 && GroveRules.breakLoss(2) == 1 && GroveRules.breakLoss(10) == 5)

    // Overlapping breaks pause the growth clock once, including clipped ranges.
    check(GroveRules.eligibleMillis(0, 10 * minute, listOf(
        FocusAppBreak(5 * minute, 5 * minute),
        FocusAppBreak(7 * minute, 4 * minute))) == 3 * minute)
    check(GroveRules.eligibleMillis(4 * minute, 6 * minute, listOf(
        FocusAppBreak(5 * minute, 5 * minute))) == minute)

    val socialContext = Context()
    val social = FocusSession(socialContext).grove
    val today = Calendar.getInstance().apply {
        timeInMillis = now
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis
    val yesterday = Calendar.getInstance().apply {
        timeInMillis = today
        add(Calendar.DATE, -1)
    }.timeInMillis
    val low = SocialDay().apply { add(instagram, 45 * minute) }
    val high = SocialDay().apply { add(instagram, 121 * minute) }
    social.updateDays(listOf(yesterday, today), listOf(low, high))
    val reward = social.snapshot()
    check(reward["trees"] == 0 && reward["drops"] == 1 && reward["greenDays"] == 1)
    check(reward["growthMs"] == 15 * minute && reward["socialGrowthMs"] == 15 * minute)
    check(reward["health"] == 95)
    social.updateDays(listOf(yesterday, today), listOf(low, high))
    check(social.snapshot() == reward)
    val excessive = SocialDay().apply { add(instagram, 181 * minute) }
    social.updateDays(listOf(today), listOf(excessive))
    check(social.snapshot()["health"] == 90)
    social.updateDays(listOf(today), listOf(excessive))
    check(social.snapshot()["health"] == 90)
    val zero = SocialDay().apply { add(youtube, 20 * minute) }
    check(zero.observed && zero.socialMs == 0L)
    check(GroveRules.socialRewardMinutes(29 * minute) == 30)
    check(GroveRules.socialRewardMinutes(30 * minute) == 15)
    check(GroveRules.socialRewardMinutes(60 * minute) == 15)
    check(GroveRules.socialRewardMinutes(61 * minute) == 0)
    check(GroveRules.socialHealthLoss(120 * minute) == 0)
    check(GroveRules.socialHealthLoss(180 * minute) == 5)
    check(GroveRules.socialHealthLoss(181 * minute) == 10)
    val bonusContext = Context()
    val bonusSession = FocusSession(bonusContext)
    bonusSession.grove.updateDays(listOf(yesterday, today), listOf(zero, SocialDay()))
    val daily = bonusSession.grove.snapshot()
    check(daily["growthMs"] == 30 * minute && daily["socialGrowthMs"] == 30 * minute)
    check(daily["drops"] == 1)
    bonusSession.grove.updateDays(listOf(yesterday, today), listOf(zero, SocialDay()))
    check(bonusSession.grove.snapshot() == daily)
    bonusSession.configure(setOf(instagram), 30, -1, true, now)
    bonusSession.accountUntil(now + 30 * minute)
    check(bonusSession.grove.snapshot()["growthMs"] == 60 * minute)
    check(bonusSession.grove.snapshot()["drops"] == 2)
}
