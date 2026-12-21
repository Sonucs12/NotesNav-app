package com.example.notesnav_app

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.text.format.DateFormat
import java.util.Date

class FocusAlarm : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        FocusNotification.refresh(context)
    }
}

internal object FocusNotification {
    const val OPEN = "com.example.notesnav_app.OPEN_FOCUS"
    private const val CHANNEL = "study_timer"
    private const val DONE_CHANNEL = "study_complete"
    const val REQUEST_CODE = 5841
    private const val DONE_ID = REQUEST_CODE + 1
    private const val ID = REQUEST_CODE
    private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

    fun requestPermission(activity: Activity) {
        if (Build.VERSION.SDK_INT < 33 ||
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED) return
        val prefs = activity.getSharedPreferences("study_focus", Context.MODE_PRIVATE)
        if (prefs.getBoolean("notificationAsked", false)) return
        prefs.edit().putBoolean("notificationAsked", true).apply()
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ID)
    }

    fun refresh(context: Context) {
        val session = FocusSession(context)
        val now = System.currentTimeMillis()
        session.accountUntil(now)
        sync(context, session.snapshot(now, true))
    }

    // Schedule just the next state change. Android renders the countdown.
    @Suppress("DEPRECATION")
    fun sync(context: Context, snapshot: Map<String, Any>) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val alarm = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val now = System.currentTimeMillis()
        val end = snapshot["end"] as Long
        val pause = snapshot["pause"] as Long
        val target = if (pause > now) pause else end
        val boundary = if (target > now) target else snapshot["next"] as Long
        val pending = PendingIntent.getBroadcast(context, ID,
            Intent(context, FocusAlarm::class.java), FLAGS)
        val completion = snapshot["completionId"] as Long
        if (completion > 0L && completion > context
                .getSharedPreferences("study_focus", Context.MODE_PRIVATE)
                .getLong("completionAlerted", 0L)) {
            context.getSharedPreferences("study_focus", Context.MODE_PRIVATE).edit()
                .putLong("completionAlerted", completion).apply()
            if (Build.VERSION.SDK_INT < 33 ||
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED) {
                if (Build.VERSION.SDK_INT >= 26) {
                    manager.createNotificationChannel(NotificationChannel(
                        DONE_CHANNEL, "Focus completed", NotificationManager.IMPORTANCE_DEFAULT))
                }
                val open = Intent(context, MainActivity::class.java).setAction(OPEN)
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                val builder = if (Build.VERSION.SDK_INT >= 26)
                    Notification.Builder(context, DONE_CHANNEL)
                else Notification.Builder(context).setPriority(Notification.PRIORITY_DEFAULT)
                builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                    .setContentTitle("Focus session complete")
                    .setContentText("Your tree grew. Tap to see your grove.")
                    .setContentIntent(PendingIntent.getActivity(context, DONE_ID, open, FLAGS))
                    .setAutoCancel(true)
                manager.notify(DONE_ID, builder.build())
            }
        }
        if (snapshot["notifications"] == false) {
            manager.cancel(ID)
            alarm.cancel(pending)
            return
        }
        if (boundary > now) {
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, boundary, pending)
        } else {
            alarm.cancel(pending)
        }
        if (target <= now) {
            manager.cancel(ID)
            return
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED) return
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(
                CHANNEL, "Focus Mode", NotificationManager.IMPORTANCE_LOW))
            Notification.Builder(context, CHANNEL).setTimeoutAfter(target - now)
        } else Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        val intent = Intent(context, MainActivity::class.java).setAction(OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val until = DateFormat.getTimeFormat(context).format(Date(target))
        builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(if (pause > now) "Focus break" else "Focus Mode active")
            .setContentText("Until $until · Tap to manage")
            .setContentIntent(PendingIntent.getActivity(context, ID, intent, FLAGS))
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setWhen(target)
        if (Build.VERSION.SDK_INT >= 24) {
            builder.setUsesChronometer(true).setChronometerCountDown(true)
        }
        manager.notify(ID, builder.build())
    }
}
