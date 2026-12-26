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
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import kotlin.random.Random

class StudyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val service = StudyReminders(context)
        if (intent.action == StudyReminders.DELIVER) service.deliver()
        else service.schedule()
    }
}

internal class StudyReminders(private val context: Context) {
    companion object {
        const val DELIVER = "com.example.notesnav_app.STUDY_REMINDER"
        private const val OPEN = "com.example.notesnav_app.REMINDER."
        private const val CHANNEL = "study_reminders"
        private const val ID = 5850
        private const val MINUTE = 60000L
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        private val prompts = listOf(
            Prompt("focus", "Getting distracted?", "Choose a study timer and pause distracting apps.", "Open Focus Mode"),
            Prompt("quick", "Ready to revise?", "Find notes for your semester in Quick Search.", "Search notes"),
            Prompt("global", "Looking for PYQs or books?", "Try Global Search for your next study resource.", "Search here")
        )
    }

    private data class Prompt(val route: String, val title: String, val body: String, val button: String)

    private val prefs = context.getSharedPreferences("study_reminders", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    private val enabled get() = prefs.getBoolean("enabled", false)
    private val pending get() = PendingIntent.getBroadcast(context, ID,
        Intent(context, StudyReminderReceiver::class.java).setAction(DELIVER), FLAGS)

    private fun allowed(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(
                Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 ||
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun day(date: Calendar) = date.get(Calendar.YEAR) * 1000 + date.get(Calendar.DAY_OF_YEAR)
    private fun sent(date: Calendar) = if (prefs.getInt("day", 0) == day(date))
        prefs.getInt("sent", 0) else 0

    private fun nextTime(now: Long): Long {
        val date = Calendar.getInstance().apply {
            timeInMillis = now + Random.nextInt(240, 481) * MINUTE
        }
        if (date.get(Calendar.HOUR_OF_DAY) >= 21 || sent(date) >= 2) {
            date.add(Calendar.DATE, 1)
            date.set(Calendar.HOUR_OF_DAY, 0)
        }
        if (date.get(Calendar.HOUR_OF_DAY) < 8) {
            date.set(Calendar.HOUR_OF_DAY, 8)
            date.set(Calendar.MINUTE, 0)
            date.add(Calendar.MINUTE, Random.nextInt(0, 181))
        }
        return date.timeInMillis
    }

    // Keep one future alarm. Opening NotesNav never postpones an existing reminder.
    fun schedule() {
        if (!prefs.getBoolean("ready", false)) return
        if (!enabled) {
            alarms.cancel(pending)
            manager.cancel(ID)
            prefs.edit().remove("next").apply()
            return
        }
        val now = System.currentTimeMillis()
        val stored = prefs.getLong("next", 0)
        val next = if (stored > now && stored - now < 24 * 60 * MINUTE) stored else nextTime(now)
        prefs.edit().putLong("next", next).apply()
        alarms.setWindow(AlarmManager.RTC, next, 30 * MINUTE, pending)
    }

    fun deliver() {
        val date = Calendar.getInstance()
        val now = date.timeInMillis
        val due = prefs.getLong("next", 0)
        if (!enabled || due == 0L || now < due) return
        prefs.edit().remove("next").apply()
        try {
            if (date.get(Calendar.HOUR_OF_DAY) !in 8..20 || sent(date) >= 2 ||
                now - prefs.getLong("last", 0) < 240 * MINUTE ||
                FocusSession(context).deadline(now) > now || !allowed()) return
            val index = prefs.getInt("index", 0) % prompts.size
            post(prompts[index])
            prefs.edit().putLong("last", now).putInt("index", (index + 1) % prompts.size)
                .putInt("sent", sent(date) + 1).putInt("day", day(date)).apply()
        } catch (_: SecurityException) {
            // Notification access may change between checking and posting.
        } finally {
            schedule()
        }
    }

    @Suppress("DEPRECATION")
    private fun post(prompt: Prompt) {
        val intent = Intent(context, MainActivity::class.java).setAction(OPEN + prompt.route)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(context, ID, intent, FLAGS)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL,
                "Study reminders", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(context, CHANNEL).setTimeoutAfter(180 * MINUTE)
        } else Notification.Builder(context)
        manager.notify(ID, builder.setSmallIcon(context.resources.getIdentifier("ic_stat_notesnav", "drawable", context.packageName))
            .setContentTitle(prompt.title).setContentText(prompt.body)
            .setStyle(Notification.BigTextStyle().bigText(prompt.body))
            .setCategory(Notification.CATEGORY_REMINDER).setAutoCancel(true)
            .setContentIntent(tap).addAction(android.R.drawable.ic_menu_view, prompt.button, tap)
            .build())
    }

    fun notifyTap(intent: Intent, channel: MethodChannel?) {
        if (intent.action?.startsWith(OPEN) == true) channel?.invokeMethod("available", null)
    }

    private fun consume(activity: Activity): String? {
        val intent = activity.intent ?: return null
        if (intent.action == OPEN + "resources") {
            intent.action = null
            return "resources"
        }
        if (intent.action == OPEN + "beu") {
            intent.action = null
            return "beu"
        }
        val prompt = prompts.find { intent.action == OPEN + it.route } ?: return null
        intent.action = null
        manager.cancel(ID)
        return prompt.route
    }

    fun bind(activity: Activity, messenger: BinaryMessenger): MethodChannel {
        val channel = MethodChannel(messenger, "notesnav/study_reminders")
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> {
                        prefs.edit().putBoolean("ready", true).apply()
                        schedule()
                        result.success(consume(activity))
                    }
                    "consume" -> result.success(consume(activity))
                    "status" -> result.success(mapOf("enabled" to enabled, "allowed" to allowed()))
                    "set" -> {
                        prefs.edit().putBoolean("enabled", call.arguments == true).apply()
                        schedule()
                        if (enabled && !allowed()) FocusNotification.requestPermission(activity)
                        result.success(enabled)
                    }
                    "permission" -> {
                        val intent = if (Build.VERSION.SDK_INT >= 26) {
                            if (manager.areNotificationsEnabled() && manager.getNotificationChannel(CHANNEL) != null)
                                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL)
                            else Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        } else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:" + context.packageName))
                        activity.startActivity(intent.putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("reminders", "Could not manage notifications.", null)
            }
        }
        return channel
    }
}
