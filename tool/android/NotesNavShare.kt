package com.example.notesnav_app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

class NotesNavShareProvider : FileProvider()

/** Exports only our installed APK, never arbitrary files or user data. */
object NotesNavShare {
    private const val APK_TYPE = "application/vnd.android.package-archive"

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "notesnav/share").setMethodCallHandler { call, result ->
            when (call.method) {
                "shareLink" -> {
                    try {
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT,
                                "Get NotesNav — engineering notes, PYQs, quizzes and offline PDFs:\n" +
                                "https://notesnav.vercel.app/download-app?auto=1")
                        }
                        activity.startActivity(Intent.createChooser(intent, "Share NotesNav"))
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("share", "Could not open the share picker.", null)
                    }
                }
                "shareApk" -> {
                    // Copy the installed package off the UI thread. Reuse one
                    // private cached copy for this installation, not a download.
                    Thread {
                        try {
                            val info = activity.applicationInfo
                            if (!info.splitSourceDirs.isNullOrEmpty()) {
                                activity.runOnUiThread {
                                    result.error("split_apk", "This installation uses split APKs.", null)
                                }
                                return@Thread
                            }
                            val source = File(info.sourceDir)
                            require(source.isFile && source.length() > 0)
                            @Suppress("DEPRECATION")
                            val packageInfo = activity.packageManager.getPackageInfo(activity.packageName, 0)
                            val root = File(activity.cacheDir, "share_apk")
                            val dir = File(root, packageInfo.lastUpdateTime.toString())
                            if (!dir.isDirectory && !dir.mkdirs()) error("Share cache unavailable")
                            val apk = File(dir, "NotesNav.apk")
                            if (!apk.isFile || apk.length() != source.length()) {
                                val temp = File(dir, "NotesNav.tmp")
                                try {
                                    source.copyTo(temp, overwrite = true)
                                    check(temp.length() == source.length())
                                    if (apk.exists() && !apk.delete()) error("Could not replace cached APK")
                                    check(temp.renameTo(apk))
                                } finally {
                                    temp.delete()
                                }
                            }
                            // Leave recently shared files available to receiving apps.
                            val cutoff = System.currentTimeMillis() - 7L * 24 * 60 * 60 * 1000
                            root.listFiles()?.filter {
                                it != dir && it.isDirectory && it.lastModified() < cutoff
                            }?.forEach { it.deleteRecursively() }
                            val uri = FileProvider.getUriForFile(
                                activity, "${activity.packageName}.share", apk
                            )
                            activity.runOnUiThread {
                                try {
                                    if (activity.isFinishing || activity.isDestroyed) {
                                        result.error("share", "Share screen closed.", null)
                                    } else {
                                        val intent = Intent(Intent.ACTION_SEND).apply {
                                            type = APK_TYPE
                                            putExtra(Intent.EXTRA_STREAM, uri)
                                            clipData = ClipData.newRawUri("NotesNav.apk", uri)
                                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        }
                                        val chooser = Intent.createChooser(intent, "Share NotesNav APK")
                                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        activity.startActivity(chooser)
                                        result.success(null)
                                    }
                                } catch (e: Exception) {
                                    result.error("share", "Could not open the share picker.", null)
                                }
                            }
                        } catch (e: Exception) {
                            activity.runOnUiThread {
                                result.error("share", "Could not prepare the installed APK.", null)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }
}
