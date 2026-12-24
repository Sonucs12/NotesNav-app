package com.example.notesnav_app

import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.os.Process
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

internal object FocusUsage {
    private val worker = java.util.concurrent.Executors.newSingleThreadExecutor()

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "notesnav/usage").setMethodCallHandler { call, result ->
            when (call.method) {
                "settings" -> try {
                    activity.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(null)
                } catch (_: Exception) {
                    result.error("settings", "Usage access settings unavailable", null)
                }
                "today", "report" -> {
                    val context = activity.applicationContext
                    val focus = FocusSession(context)
                    val grove = focus.grove
                    val now = System.currentTimeMillis()
                    val days = grove.historyDays(now)
                    worker.execute {
                        try {
                            val report = report(context, days, now)
                            Handler(Looper.getMainLooper()).post {
                                if (call.method == "report") {
                                    focus.accountUntil(System.currentTimeMillis())
                                    grove.updateDays(days, report?.scores)
                                    result.success(mapOf("rows" to report?.rows, "grove" to grove.snapshot()))
                                } else result.success(report?.rows)
                            }
                        } catch (_: Exception) {
                            result.error("usage", "Could not read today's usage", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private data class Report(val rows: List<Map<String, Any>>, val scores: List<SocialDay>)

    // Clip foreground intervals at local midnight. Keep just one foreground app
    // at a time so app switches and split screen cannot inflate the total.
    @Suppress("DEPRECATION")
    private fun report(context: Context, days: List<Long>, now: Long): Report? {
        val ops = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        if (ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(),
                context.packageName) != AppOpsManager.MODE_ALLOWED) return null
        val manager = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val midnight = days.last()
        val day = Calendar.getInstance().apply { timeInMillis = days.first() }
        val scores = days.map { SocialDay() }
        var index = 0
        day.add(Calendar.DATE, -1)
        val events = manager.queryEvents(day.timeInMillis, now) ?: error("Unavailable")
        val totals = mutableMapOf<String, Long>()
        var current: String? = null
        var since = days.first()
        var screenOn = true
        var unlocked = true
        fun finish(at: Long) {
            val id = current
            if (id != null && at > since && screenOn && unlocked &&
                id != "android" && id != "com.android.systemui") {
                var cursor = since
                while (cursor < at) {
                    while (index < days.lastIndex && cursor >= days[index + 1]) index++
                    val until = if (index == days.lastIndex) at else minOf(at, days[index + 1])
                    scores[index].add(id, until - cursor)
                    if (cursor >= midnight) totals[id] = (totals[id] ?: 0L) + (until - cursor)
                    cursor = until
                }
            }
            since = maxOf(since, at)
        }
        val event = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val id = event.packageName
            when (event.eventType) {
                UsageEvents.Event.MOVE_TO_FOREGROUND -> {
                    finish(event.timeStamp)
                    current = id
                }
                UsageEvents.Event.MOVE_TO_BACKGROUND -> if (current == id) {
                    finish(event.timeStamp)
                    current = null
                }
                UsageEvents.Event.SCREEN_NON_INTERACTIVE, UsageEvents.Event.SCREEN_INTERACTIVE,
                UsageEvents.Event.KEYGUARD_SHOWN, UsageEvents.Event.KEYGUARD_HIDDEN,
                UsageEvents.Event.DEVICE_SHUTDOWN, UsageEvents.Event.DEVICE_STARTUP -> {
                    finish(event.timeStamp)
                    when (event.eventType) {
                        UsageEvents.Event.SCREEN_NON_INTERACTIVE -> screenOn = false
                        UsageEvents.Event.SCREEN_INTERACTIVE -> screenOn = true
                        UsageEvents.Event.KEYGUARD_SHOWN -> unlocked = false
                        UsageEvents.Event.KEYGUARD_HIDDEN -> unlocked = true
                        else -> {
                            current = null
                            screenOn = true
                            unlocked = true
                        }
                    }
                }
            }
        }
        finish(now)
        val pm = context.packageManager
        val rows = totals.entries.sortedByDescending { it.value }.map { (id, ms) ->
            val label = runCatching {
                pm.getApplicationLabel(pm.getApplicationInfo(id, 0)).toString()
            }.getOrNull() ?: FocusSession.apps[id] ?: id
            mapOf("id" to id, "name" to label, "ms" to ms)
        }
        return Report(rows, scores)
    }
}
