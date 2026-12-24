package com.example.notesnav_app

import android.content.Context
import java.util.Calendar

private const val A = "com.instagram.android"
private const val B = "com.google.android.youtube"
private const val C = "com.whatsapp"
private const val MIN = 60_000L

private fun rejected(block: () -> Unit) {
    check(runCatching(block).isFailure) { "Expected a rejected action" }
}

fun main() {
    val now = Calendar.getInstance().apply {
        set(2026, Calendar.DECEMBER, 24, 12, 0, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis
    val context = Context()
    val session = FocusSession(context)
    session.accountUntil(now)
    session.configure(setOf(A, B, C), 25, -1, true, now)
    val end = session.deadline(now)
    val initialHealth = session.grove.snapshot()["health"] as Int
    session.changeApp(now, end, A, "appBreak", 5)
    check(!session.isBlocked(A, now) && session.isBlocked(B, now) && session.isBlocked(C, now))
    check(session.deadline(now) == end)
    check((session.grove.snapshot()["health"] as Int) < initialHealth)
    rejected { session.changeApp(now + MIN, end, A, "appBreak", 5) }
    session.changeApp(now + MIN, end, B, "appBreak", 3)
    val restored = FocusSession(context)
    check(!restored.isBlocked(A, now + MIN) && !restored.isBlocked(B, now + MIN))
    check(restored.isBlocked(C, now + MIN))
    check(restored.isBlocked(B, now + 4 * MIN) && !restored.isBlocked(A, now + 4 * MIN))
    check(restored.isBlocked(A, now + 5 * MIN))
    rejected { restored.changeApp(end - 5 * MIN, end, A, "appBreak", 5) }
    rejected { restored.changeApp(now + MIN, end + MIN, C, "appExit") }
    restored.changeApp(now + 2 * MIN, end, B, "appResume")
    check(restored.isBlocked(B, now + 2 * MIN) && !restored.isBlocked(A, now + 2 * MIN))
    val healthBeforeExit = restored.grove.snapshot()["health"] as Int
    restored.changeApp(now + 2 * MIN, end, C, "appExit")
    check(!restored.isBlocked(C, now + 3 * MIN))
    check(restored.isBlocked(B, now + 3 * MIN))
    check(restored.deadline(now + 3 * MIN) == end)
    check(restored.selected == setOf(A, B, C))
    check((restored.snapshot(now + 3 * MIN, true)["activeApps"] as List<*>).toSet() == setOf(A, B))
    check((restored.grove.snapshot()["health"] as Int) < healthBeforeExit)
    restored.accountUntil(end)
    check((restored.snapshot(end, true)["completionApps"] as List<*>).toSet() == setOf(A, B))
    check(restored.grove.snapshot()["trees"] == 0)
    check(restored.grove.snapshot()["growthMs"] == 20 * MIN)
    check(restored.grove.snapshot()["focusCompletions"] == 1)
    restored.accountUntil(end + MIN)
    restored.configure(setOf(A, B, C), 25, -1, true, end + MIN)
    check(restored.isBlocked(C, end + MIN))

    val strict = FocusSession(Context())
    strict.commitment = true
    strict.accountUntil(now)
    strict.configure(setOf(A, B), 25, -1, true, now)
    val strictEnd = strict.deadline(now)
    rejected { strict.changeApp(now, strictEnd, A, "appBreak", 1) }
    rejected { strict.changeApp(now, strictEnd, A, "appExit") }
    strict.changeApp(now, strictEnd, A, "appExit", verifiedExit = true)
    check(!strict.isBlocked(A, now) && strict.isBlocked(B, now))
    strict.changeApp(now + MIN, strictEnd, B, "appExit", verifiedExit = true)
    check(strict.deadline(now + MIN) == 0L)
    strict.accountUntil(strictEnd)
    check(strict.grove.snapshot()["trees"] == 0)
    check(strict.grove.snapshot()["unfinished"] == 1)

    val daily = FocusSession(Context())
    daily.accountUntil(now)
    daily.configure(setOf(A, B), 25, 12 * 60 + 1, false, now)
    val scheduled = now + MIN
    val scheduledEnd = daily.deadline(scheduled)
    daily.changeApp(scheduled, scheduledEnd, A, "appExit")
    check(!daily.isBlocked(A, scheduled) && daily.isBlocked(B, scheduled))
    val tomorrow = Calendar.getInstance().apply {
        timeInMillis = scheduled
        add(Calendar.DATE, 1)
    }.timeInMillis
    check(daily.isBlocked(A, tomorrow) && daily.isBlocked(B, tomorrow))
    groveRegression(now)
    println("Focus native session and grove regression checks passed")
}
