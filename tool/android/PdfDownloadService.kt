package com.example.notesnav_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import java.util.Locale

/** Shared native notification for the existing Flutter PDF transfers. */
class PdfDownloadService : Service() {
    private data class Transfer(
        val id: String, val title: String, val received: Long, val total: Long?, val phase: String
    ) {
        val percent: Int? get() = total?.takeIf { it > 0 }?.let {
            (received.toDouble() / it * 100).toInt().coerceIn(0, 100)
        }
        val state: String get() = when (phase) {
            "paused" -> "Paused"
            "waiting" -> "Waiting for network"
            "retrying" -> "Retrying"
            "finishing" -> "Saving"
            else -> "Downloading"
        }
    }

    companion object {
        private const val CHANNEL = "notesnav_pdf_downloads"
        private const val GROUP = "notesnav_pdf_transfer_group"
        private const val SUMMARY_ID = 49520
        private const val CHILD_ID = 49521
        private var snapshot = emptyList<Transfer>()
        private var running: PdfDownloadService? = null
        private var starting = false
        private var startFailed = false

        // Called on the main thread by the shared method channel.
        fun update(context: Context, raw: List<*>) {
            val next = raw.mapNotNull { value ->
                val row = value as? Map<*, *> ?: return@mapNotNull null
                val id = row["id"] as? String ?: return@mapNotNull null
                Transfer(id, (row["title"] as? String ?: "PDF").take(160),
                    (row["received"] as? Number)?.toLong()?.coerceAtLeast(0) ?: 0,
                    (row["total"] as? Number)?.toLong()?.takeIf { it > 0 },
                    row["phase"] as? String ?: "downloading")
            }
            if (next == snapshot && (running != null || starting || next.isEmpty())) return
            snapshot = next
            val service = running
            if (next.isEmpty()) startFailed = false
            if (service != null) {
                service.render(next)
            } else if (next.isNotEmpty() && !starting && !startFailed) {
                starting = true
                try {
                    val intent = Intent(context, PdfDownloadService::class.java)
                    if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                    else context.startService(intent)
                } catch (_: Exception) {
                    starting = false
                    startFailed = true
                }
            }
        }
    }

    private var foreground = false
    private val children = mutableMapOf<String, Transfer>()
    private val manager get() = getSystemService(NotificationManager::class.java)
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        starting = false
        running = this
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "PDF downloads", NotificationManager.IMPORTANCE_LOW))
        }
        render(snapshot)
        return START_NOT_STICKY
    }

    @Suppress("DEPRECATION")
    private fun builder(): Notification.Builder {
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        return (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
            else Notification.Builder(this))
            .setSmallIcon(NotificationLogo.small(this)).setLargeIcon(NotificationLogo.large(this))
            .setContentIntent(open)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion((if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
                else Notification.Builder(this))
                .setSmallIcon(NotificationLogo.small(this)).setLargeIcon(NotificationLogo.large(this))
                .setContentTitle("NotesNav PDF downloads").build())
            .setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false)
    }

    private fun size(bytes: Long): String = when {
        bytes < 1024 -> "$bytes B"
        bytes < 1024 * 1024 -> String.format(Locale.US, "%.1f KB", bytes / 1024.0)
        else -> String.format(Locale.US, "%.1f MB", bytes / 1048576.0)
    }

    private fun notification(row: Transfer, grouped: Boolean): Notification {
        val amount = if (row.total != null) "${size(row.received)} / ${size(row.total)}"
            else size(row.received)
        val percent = row.percent
        // Short text stays on one line; the size goes in the header line.
        val text = listOfNotNull(row.state, percent?.let { "$it%" }).joinToString(" · ")
        val result = builder().setContentTitle(row.title).setContentText(text).setSubText(amount)
            .setProgress(100, percent ?: 0, percent == null && row.phase == "downloading")
        if (grouped) result.setGroup(GROUP)
        return result.build()
    }

    private fun summary(rows: List<Transfer>): Notification {
        if (rows.size == 1) return notification(rows.first(), false)
        val known = rows.isNotEmpty() && rows.all { it.total != null }
        val received = rows.sumOf { it.received.toDouble() }
        val total = rows.sumOf { it.total?.toDouble() ?: 0.0 }
        val percent = if (known && total > 0) (received / total * 100).toInt().coerceIn(0, 100) else 0
        val text = if (rows.isEmpty()) "Finishing" else "${rows.size} active PDF transfers"
        val result = builder().setContentTitle("NotesNav downloads").setContentText(text)
            .setProgress(100, percent, !known && rows.any { it.phase == "downloading" })
        if (rows.size > 1) result.setGroup(GROUP).setGroupSummary(true)
        return result.build()
    }

    private fun render(rows: List<Transfer>) {
        // Even if a tiny transfer finishes before startup, fulfill the
        // foreground-service contract before stopping.
        if (!foreground) {
            val notification = summary(rows)
            if (Build.VERSION.SDK_INT >= 29) startForeground(SUMMARY_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            else startForeground(SUMMARY_ID, notification)
            foreground = true
        } else if (rows.isNotEmpty()) {
            manager.notify(SUMMARY_ID, summary(rows))
        }
        val wanted = if (rows.size > 1) rows.map { it.id }.toSet() else emptySet()
        for (id in children.keys.toSet() - wanted) {
            manager.cancel(id, CHILD_ID)
            children.remove(id)
        }
        if (rows.size > 1) {
            for (row in rows) {
                if (children[row.id] != row) {
                    manager.notify(row.id, CHILD_ID, notification(row, true))
                    children[row.id] = row
                }
            }
        }
        if (rows.isEmpty()) {
            removeForeground()
            foreground = false
            if (running === this) running = null
            stopSelf()
        }
    }

    @Suppress("DEPRECATION")
    private fun removeForeground() {
        if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE)
        else stopForeground(true)
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        startFailed = true
        if (running === this) running = null
        removeForeground()
        foreground = false
        stopSelf()
    }

    override fun onDestroy() {
        for (id in children.keys) manager.cancel(id, CHILD_ID)
        children.clear()
        if (running === this) running = null
        super.onDestroy()
    }
}
