package com.example.notesnav_app

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.Future

class BeuPushService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        if (data["source"] != "beu" || message.from != "/topics/beu_notices") return
        BeuNotices.publish(this, data["version"]?.toLongOrNull() ?: return, data["title"] ?: return)
    }
}

class BeuNoticeJob : JobService() {
    private val executor = Executors.newSingleThreadExecutor()
    private var work: Future<*>? = null

    override fun onStartJob(params: JobParameters): Boolean {
        work = executor.submit {
            val retry = runCatching { BeuNotices.checkFeed(this) }.isFailure
            if (!Thread.currentThread().isInterrupted) jobFinished(params, retry)
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        work?.cancel(true)
        return true
    }

    override fun onDestroy() {
        executor.shutdownNow()
        super.onDestroy()
    }
}

internal object BeuNotices {
    const val ID = 5860
    private const val CHANNEL = "beu_notices"
    private const val FEED = "https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/beu/notices.json"
    private fun prefs(c: Context) = c.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)
    private fun manager(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun allowed(c: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED) return false
        if (Build.VERSION.SDK_INT >= 24 && !manager(c).areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 ||
            manager(c).getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    private fun configure(c: Context, enabled: Boolean) {
        val jobs = c.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        if (enabled) {
            if (jobs.allPendingJobs.none { it.id == ID }) {
                jobs.schedule(JobInfo.Builder(ID, ComponentName(c, BeuNoticeJob::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true).setPeriodic(2 * 60 * 60 * 1000L).build())
            }
        } else {
            jobs.cancel(ID)
            manager(c).cancel(ID)
        }
        val store = prefs(c)
        if (store.getBoolean("subscribed", false) == enabled && !store.contains("pending")) return
        store.edit().putBoolean("pending", true).apply()
        runCatching {
            val messaging = FirebaseMessaging.getInstance()
            val task = if (enabled) messaging.subscribeToTopic(CHANNEL)
                       else messaging.unsubscribeFromTopic(CHANNEL)
            task.addOnSuccessListener {
                if (store.getBoolean("enabled", false) == enabled) {
                    store.edit().putBoolean("subscribed", enabled).remove("pending").apply()
                }
            }
        }
    }

    fun bind(activity: Activity, messenger: BinaryMessenger) {
        val store = prefs(activity)
        MethodChannel(messenger, "notesnav/beu").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "read" -> {
                        val version = call.argument<Number>("version")?.toLong() ?: 0L
                        if (version >= store.getLong("version", 0)) {
                            store.edit().putLong("version", version).apply()
                            manager(activity).cancel(ID)
                        }
                    }
                    "set" -> {
                        val enabled = call.argument<Boolean>("enabled") == true
                        val version = call.argument<Number>("version")?.toLong() ?: 0L
                        store.edit().putBoolean("enabled", enabled)
                            .putLong("version", maxOf(store.getLong("version", 0), version))
                            .remove("etag").apply()
                        if (enabled) FocusNotification.requestPermission(activity)
                        configure(activity, enabled)
                    }
                    "status" -> if (store.getBoolean("enabled", false)) configure(activity, true)
                    "settings" -> {
                        val intent = if (Build.VERSION.SDK_INT >= 26 && manager(activity).areNotificationsEnabled() &&
                            manager(activity).getNotificationChannel(CHANNEL) != null) {
                            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                                .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL)
                        } else if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                        } else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:" + activity.packageName))
                        activity.startActivity(intent)
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(mapOf("enabled" to store.getBoolean("enabled", false),
                    "allowed" to allowed(activity)))
            } catch (_: Exception) {
                result.error("notices", "Could not change BEU alerts.", null)
            }
        }
    }

    fun checkFeed(context: Context) {
        val store = prefs(context)
        if (!store.getBoolean("enabled", false) || !allowed(context)) return
        val request = URL(FEED).openConnection() as HttpURLConnection
        try {
            request.connectTimeout = 12000
            request.readTimeout = 12000
            store.getString("etag", null)?.let { request.setRequestProperty("If-None-Match", it) }
            if (request.responseCode == 304) return
            require(request.responseCode == 200)
            val data = JSONObject(request.inputStream.bufferedReader().use { it.readText() })
            val version = data.getLong("version")
            val rows = data.getJSONArray("items")
            val changed = (0 until rows.length()).map { rows.getJSONObject(it) }
                .firstOrNull { it.getLong("version") == version } ?: return
            publish(context, version, changed.getString("title"))
            store.edit().putString("etag", request.getHeaderField("ETag")).apply()
        } finally {
            request.disconnect()
        }
    }

    @Synchronized
    @Suppress("DEPRECATION")
    fun publish(c: Context, version: Long, title: String) {
        val store = prefs(c)
        if (!store.getBoolean("enabled", false) || !allowed(c) || version <= store.getLong("version", 0)) return
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager(c).createNotificationChannel(NotificationChannel(CHANNEL,
                "BEU university notices", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(c, CHANNEL)
        } else Notification.Builder(c)
        val intent = Intent(c, MainActivity::class.java)
            .setAction("com.example.notesnav_app.REMINDER.beu")
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(c, ID, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val body = title.take(220)
        builder.setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle("BEU · Notice board updated")
            .setContentText(body).setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true).setContentIntent(tap)
        manager(c).notify(ID, builder.build())
        store.edit().putLong("version", version).apply()
    }
}
