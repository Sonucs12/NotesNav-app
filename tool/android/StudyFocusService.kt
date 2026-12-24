package com.example.notesnav_app

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.app.Activity
import android.content.Intent
import android.os.SystemClock
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityManager
import android.widget.Toast
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class StudyFocusService : AccessibilityService() {
    private val session by lazy { FocusSession(this) }
    private var lastRedirect = -1000L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val id = event.packageName?.toString() ?: return
        if (id !in FocusSession.apps) return
        val now = System.currentTimeMillis()
        val end = session.deadline(now)
        if (!session.isBlocked(id, now)) return
        val tick = SystemClock.elapsedRealtime()
        if (tick - lastRedirect < 500) return
        if (performGlobalAction(GLOBAL_ACTION_HOME)) {
            lastRedirect = tick
            session.record(now, id)
            val minutes = (end - now + FocusSession.MINUTE - 1) / FocusSession.MINUTE
            val left = when {
                minutes < 60 -> "$minutes min"
                minutes % 60 == 0L -> "${minutes / 60}h"
                else -> "${minutes / 60}h ${minutes % 60}min"
            }
            Toast.makeText(this, "Keep growing your tree · $left left\nBack to your study goal",
                Toast.LENGTH_SHORT).show()
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        FocusNotification.refresh(this)
    }

    override fun onInterrupt() = Unit
}

internal object FocusBridge {
    private fun enabled(activity: Activity): Boolean {
        val manager = activity.getSystemService(Activity.ACCESSIBILITY_SERVICE) as? AccessibilityManager
        return manager?.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            ?.any { info ->
                val service = info.resolveInfo.serviceInfo
                service.packageName == activity.packageName &&
                    service.name == StudyFocusService::class.java.name
            } == true
    }

    fun register(activity: Activity, messenger: BinaryMessenger, auth: FocusCommitment) {
        FocusIcons.register(activity, messenger)
        FocusUsage.register(activity, messenger)
        val session = FocusSession(activity)
        MethodChannel(messenger, "notesnav/focus").setMethodCallHandler { call, result ->
            val initial = System.currentTimeMillis()
            val originalEnd = session.deadline(initial)
            val verifyStart = call.method == "start" && session.commitment
            val verifyExit = call.method in listOf("exit", "appExit") && session.locked(initial)

            fun perform(confirmed: Boolean) {
                try {
                    val now = System.currentTimeMillis()
                    val access = enabled(activity)
                    session.accountUntil(now)
                    if (confirmed) when (call.method) {
                        "status" -> Unit
                        "ackCompletion" -> session.acknowledgeCompletion()
                        "water", "feed" -> session.grove.care(call.method == "water")
                        "settings" -> activity.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        "notifications" -> session.notifications = call.argument<Boolean>("on") == true
                        "commitment" -> {
                            check(session.deadline(now) == 0L)
                            session.commitment = call.argument<Boolean>("on") == true && auth.supported
                        }
                        "start", "schedule" -> {
                            check(access)
                            if (call.method == "start" && session.commitment) check(verifyStart)
                            session.configure(
                                call.argument<List<String>>("selected").orEmpty().toSet(),
                                call.argument<Int>("duration") ?: 25,
                                call.argument<Int>("schedule") ?: -1,
                                call.method == "start", now
                            )
                        }
                        "cancelSchedule", "end" -> {
                            check(!session.locked(now))
                            session.stop(now, call.method == "cancelSchedule")
                        }
                        "exit" -> {
                            if (verifyExit && session.locked(now) && session.deadline(now) == originalEnd) {
                                session.stop(now)
                            }
                        }
                        "appBreak", "appResume", "appExit" -> session.changeApp(
                            now, call.argument<Long>("expectedEnd") ?: 0L,
                            call.argument<String>("appId").orEmpty(), call.method,
                            call.argument<Int>("breakMinutes") ?: 0, verifyExit
                        )
                        else -> return result.notImplemented()
                    }
                    if (confirmed &&
                        call.method in listOf("start", "schedule", "notifications")) {
                        FocusNotification.requestPermission(activity)
                    }
                    val snapshot = session.snapshot(now, access) + mapOf("secure" to auth.supported)
                    FocusNotification.sync(activity, snapshot)
                    result.success(snapshot)
                } catch (_: Exception) {
                    result.error("focus", "Check Focus Mode access and try again.", null)
                }
            }
            when {
                verifyStart -> auth.verify("Start strict focus", ::perform)
                verifyExit -> auth.verify(if (call.method == "appExit") "Release this app early"
                    else "Leave your focus session early", ::perform)
                else -> perform(true)
            }
        }
    }
}
