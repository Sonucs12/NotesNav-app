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
        val source = data["source"] ?: return
        if (source !in BeuNotices.sources || message.from != "/topics/${source}_notices") return
        BeuNotices.publish(this, source, data["version"]?.toLongOrNull() ?: return, data["title"] ?: return)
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
    private const val NOTES_CHANNEL = "notesnav_notes"
    private const val FEED = "https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/beu/notices.json"
    private fun prefs(c: Context) = c.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)
    private fun manager(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun allowed(c: Context, channel: String = CHANNEL): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED) return false
        if (Build.VERSION.SDK_INT >= 24 && !manager(c).areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 ||
            manager(c).getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    val sources = listOf("beu", "sbte", "gate", "isro", "bhel", "drdo", "barc", "scholarships", "resources", "notesnav")
    // New NotesNav notes arrive only as a topic push from the web app. They are on for everyone (mute the
    // "New notes" channel in Android settings) and need no two-hourly background check.
    private val pushOnly = setOf("notesnav")
    private fun polled(c: Context) = sources.any { it !in pushOnly && enabled(c, it) }
    private fun key(source: String, field: String) = if (source == "beu") field else "$source.$field"
    private fun enabled(c: Context, source: String) = prefs(c).getBoolean(key(source, "enabled"), source in pushOnly)
    private fun notificationId(source: String) = ID + sources.indexOf(source)
    private fun configure(c: Context) {
        val active = polled(c)
        val jobs = c.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        if (active) {
            if (jobs.allPendingJobs.none { it.id == ID }) {
                jobs.schedule(JobInfo.Builder(ID, ComponentName(c, BeuNoticeJob::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true).setPeriodic(2 * 60 * 60 * 1000L).build())
            }
        } else {
            jobs.cancel(ID)
        }
        for (source in sources) subscribe(c, source, enabled(c, source))
    }

    private fun subscribe(c: Context, source: String, enabled: Boolean) {
        val subscribed = key(source, "subscribed")
        val pending = key(source, "pending")
        val store = prefs(c)
        if (store.getBoolean(subscribed, false) == enabled && !store.contains(pending)) return
        store.edit().putBoolean(pending, true).apply()
        runCatching {
            val messaging = FirebaseMessaging.getInstance()
            val task = if (enabled) messaging.subscribeToTopic("${source}_notices")
                       else messaging.unsubscribeFromTopic("${source}_notices")
            task.addOnSuccessListener {
                if (store.getBoolean(key(source, "enabled"), false) == enabled) {
                    store.edit().putBoolean(subscribed, enabled).remove(pending).apply()
                }
            }
        }
    }

    fun bind(activity: Activity, messenger: BinaryMessenger) {
        val store = prefs(activity)
        configure(activity)   // joins the new-notes topic on first start
        MethodChannel(messenger, "notesnav/beu").setMethodCallHandler { call, result ->
            try {
                val source = call.argument<String>("source") ?: "beu"
                require(source in sources)
                val field = key(source, "version")
                val version = call.argument<Number>("version")?.toLong() ?: 0L
                when (call.method) {
                    "read" -> {
                        if (version >= store.getLong(field, 0L)) {
                            store.edit().putLong(field, version).apply()
                            manager(activity).cancel(notificationId(source))
                        }
                    }
                    "set" -> {
                        val on = call.argument<Boolean>("enabled") == true
                        store.edit().putBoolean(key(source, "enabled"), on)
                            .putLong(field, maxOf(store.getLong(field, 0L), version))
                            .remove("etag").apply()
                        if (on) FocusNotification.requestPermission(activity)
                        else manager(activity).cancel(notificationId(source))
                        configure(activity)
                    }
                    "status" -> if (sources.any { enabled(activity, it) || store.contains(key(it, "pending")) }) {
                        configure(activity)
                    }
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
                result.success(sources.associateWith { enabled(activity, it) } + ("allowed" to allowed(activity)))
            } catch (_: Exception) {
                result.error("notices", "Could not change BEU alerts.", null)
            }
        }
    }

    fun checkFeed(context: Context) {
        val store = prefs(context)
        if (!polled(context) || !allowed(context)) return
        if (enabled(context, "resources")) checkResources(context)
        if (sources.none { it != "resources" && it !in pushOnly && enabled(context, it) }) return
        val request = URL(FEED).openConnection() as HttpURLConnection
        try {
            request.connectTimeout = 12000
            request.readTimeout = 12000
            store.getString("etag", null)?.let { request.setRequestProperty("If-None-Match", it) }
            if (request.responseCode == 304) return
            require(request.responseCode == 200)
            val data = JSONObject(request.inputStream.bufferedReader().use { it.readText() })
            for (source in sources) {
                if (source == "resources" || source in pushOnly || !enabled(context, source)) continue
                val feed = if (source == "beu") data else data.optJSONObject("sources")?.optJSONObject(source) ?: continue
                val version = feed.getLong("version")
                val rows = feed.getJSONArray("items")
                val changed = (0 until rows.length()).map { rows.getJSONObject(it) }
                    .firstOrNull { it.getLong("version") == version } ?: continue
                publish(context, source, version, changed.getString("title"))
            }
            store.edit().putString("etag", request.getHeaderField("ETag")).apply()
        } finally {
            request.disconnect()
        }
    }

    private fun checkResources(c: Context) {
        val request = URL("https://raw.githubusercontent.com/Sonucs12/NotesNav-app/main/assets/education_search/alerts.json").openConnection() as HttpURLConnection
        try {
            request.connectTimeout = 12000
            request.readTimeout = 12000
            require(request.responseCode == 200)
            val data = JSONObject(request.inputStream.bufferedReader().use { it.readText() })
            val version = data.getLong("version")
            val store = prefs(c)
            if (!store.contains("resources.baseline")) {
                store.edit().putBoolean("resources.baseline", true).putLong(key("resources", "version"), maxOf(version, store.getLong(key("resources", "version"), 0L))).apply()
            } else publish(c, "resources", version, data.getString("title"))
        } finally { request.disconnect() }
    }

    @Synchronized
    @Suppress("DEPRECATION")
    fun publish(c: Context, source: String, version: Long, title: String) {
        val store = prefs(c)
        val field = key(source, "version")
        val channel = if (source == "notesnav") NOTES_CHANNEL else CHANNEL
        if (!enabled(c, source) || !allowed(c, channel) || version <= store.getLong(field, 0L)) return
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager(c).createNotificationChannel(NotificationChannel(channel,
                if (source == "notesnav") "New notes" else "Official notices", NotificationManager.IMPORTANCE_DEFAULT))
            Notification.Builder(c, channel)
        } else Notification.Builder(c)
        // "notes" opens the app on its normal start screen.
        val intent = Intent(c, MainActivity::class.java)
            .setAction("com.example.notesnav_app.REMINDER." + when (source) { "resources" -> "resources"; "notesnav" -> "notes"; else -> "beu" })
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = PendingIntent.getActivity(c, notificationId(source), intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val body = title.take(220)
        builder.setSmallIcon(NotificationLogo.small(c)).setLargeIcon(NotificationLogo.large(c)).setContentTitle(when (source) {
                "resources" -> "New study resources"
                "notesnav" -> "New notes on NotesNav"
                else -> "${source.uppercase()} · New notice"
            })
            .setContentText(body).setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true).setContentIntent(tap)
        manager(c).notify(notificationId(source), builder.build())
        store.edit().putLong(field, version).apply()
    }
}
