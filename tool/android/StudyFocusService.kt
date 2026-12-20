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
        if (id !in FocusSession.apps || id !in session.selected) return
        val now = System.currentTimeMillis()
        val end = session.deadline(now)
        if (end <= now || session.pause > now) return
        val tick = SystemClock.elapsedRealtime()
        if (tick - lastRedirect < 500) return
        if (performGlobalAction(GLOBAL_ACTION_HOME)) {
            lastRedirect = tick
            session.record(now)
            val minutes = (end - now + FocusSession.MINUTE - 1) / FocusSession.MINUTE
            Toast.makeText(this, "Focus Mode · $minutes min left\nManage in NotesNav → Tools",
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

    fun register(activity: Activity, messenger: BinaryMessenger) {
        FocusIcons.register(activity, messenger)
        FocusUsage.register(activity, messenger)
        val session = FocusSession(activity)
        MethodChannel(messenger, "notesnav/focus").setMethodCallHandler { call, result ->
            try {
                val now = System.currentTimeMillis()
                val access = enabled(activity)
                session.accountUntil(now)
                when (call.method) {
                    "status" -> Unit
                    "settings" -> activity.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    "start", "schedule" -> {
                        check(access)
                        session.configure(
                            call.argument<List<String>>("selected").orEmpty().toSet(),
                            call.argument<Int>("duration") ?: 25,
                            call.argument<Int>("schedule") ?: -1,
                            call.method == "start", now
                        )
                    }
                    "cancelSchedule" -> session.stop(now, true)
                    "end" -> session.stop(now)
                    "break", "resume" -> session.takeBreak(now, call.method == "resume")
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                if (call.method == "start" || call.method == "schedule") {
                    FocusNotification.requestPermission(activity)
                }
                val snapshot = session.snapshot(now, access)
                FocusNotification.sync(activity, snapshot)
                result.success(snapshot)
            } catch (_: Exception) {
                result.error("focus", "Check Focus Mode access and try again.", null)
            }
        }
    }
}
