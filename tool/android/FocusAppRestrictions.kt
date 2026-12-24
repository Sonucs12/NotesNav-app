package com.example.notesnav_app

/** Overrides are scoped to one occurrence, never the saved daily app selection. */
internal data class FocusAppBreak(val until: Long, val duration: Long)

internal data class FocusAppRestrictions(
    val selected: Set<String>,
    val exited: Set<String> = emptySet(),
    val breaks: Map<String, FocusAppBreak> = emptyMap()
) {
    val activeApps get() = selected - exited

    fun isBlocked(id: String, now: Long) =
        id in activeApps && (breaks[id]?.until ?: 0L) <= now

    fun liveBreaks(now: Long) =
        breaks.filter { (id, rest) -> id in activeApps && rest.until > now }

    fun takeBreak(id: String, minutes: Int, now: Long, end: Long): FocusAppRestrictions {
        require(id in activeApps && minutes == FocusSession.BREAK_MINUTES)
        require(isBlocked(id, now) && end - now > minutes * FocusSession.MINUTE)
        val duration = minutes * FocusSession.MINUTE
        return copy(breaks = liveBreaks(now) + (id to FocusAppBreak(now + duration, duration)))
    }

    fun resume(id: String, now: Long): FocusAppRestrictions {
        require(id in activeApps && !isBlocked(id, now))
        return copy(breaks = liveBreaks(now) - id)
    }

    fun exit(id: String, now: Long): FocusAppRestrictions {
        require(id in activeApps)
        return copy(exited = exited + id, breaks = liveBreaks(now) - id)
    }
}

/** Tracks only the most recent supported foreground app, without storing activity history. */
internal class FocusForegroundGuard {
    private var foreground: String? = null

    fun observe(packageName: String?) {
        foreground = packageName?.takeIf { it in FocusSession.apps }
    }

    fun clear() { foreground = null }

    // A future deadline schedules one wake-up; zero signals redirect; null means no action.
    data class Check(val appId: String, val resumeAt: Long)

    fun check(session: FocusSession, now: Long): Check? {
        val id = foreground ?: return null
        if (session.isBlocked(id, now)) return Check(id, 0)
        val deadline = session.breakDeadline(id, now)
        return if (deadline > now) Check(id, deadline) else null
    }
}
