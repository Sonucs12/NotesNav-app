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
        require(id in activeApps && minutes in listOf(1, 3, 5, 10))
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
