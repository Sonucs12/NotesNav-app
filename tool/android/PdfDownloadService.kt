package com.example.notesnav_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/** Keeps the running Flutter download process foreground while transfers are active. */
class PdfDownloadService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val count = intent?.getIntExtra("count", 0) ?: 0
        if (count <= 0) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        val channel = "notesnav_pdf_downloads"
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(channel, "PDF downloads", NotificationManager.IMPORTANCE_LOW))
        }
        val open = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channel)
            else Notification.Builder(this)
        val notification = builder.setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("NotesNav downloads")
            .setContentText(if (count == 1) "1 active PDF transfer" else "$count active PDF transfers")
            .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true)
            .setProgress(0, 0, true).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(49520, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(49520, notification)
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf()
    }
}
