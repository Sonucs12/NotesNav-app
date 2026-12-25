package com.example.notesnav_app

import android.Manifest
import android.app.DownloadManager
import android.content.pm.PackageManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class NotesNavUpdateProvider : FileProvider()

class MainActivity : FlutterActivity() {
    private val focusAuth by lazy { FocusCommitment(this) }
    private val reminders by lazy { StudyReminders(applicationContext) }
    private var reminderChannel: MethodChannel? = null
    private var focusChannel: MethodChannel? = null

    private fun consumeFocusIntent(): Boolean {
        if (intent?.action != FocusNotification.OPEN) return false
        intent?.action = null
        val now = System.currentTimeMillis()
        return FocusSession(this).deadline(now) > now
    }

    private var networkMonitor: NetworkMonitor? = null
    private var pdfEngine: PdfStudioEngine? = null
    private var chatCapture: ChatCapture? = null
    private var studioFiles: StudioFiles? = null
    private var libraryShare: LibraryShareImport? = null
    private var studioShare: StudioJsonShare? = null
    private var verificationChannel: MethodChannel? = null
    private val verificationLinks = ArrayDeque<String>()

    private fun captureVerificationLink(incoming: Intent?) {
        val uri = incoming?.data ?: return
        if (incoming.action != Intent.ACTION_VIEW || uri.scheme != "https" ||
            uri.path != "/__/auth/links" || uri.host?.endsWith(".firebaseapp.com") != true) return
        val link = uri.toString()
        if (link.length > 16384) return
        if (!verificationLinks.contains(link)) {
            if (verificationLinks.size >= 4) verificationLinks.removeFirst()
            verificationLinks.addLast(link)
        }
        // Remove the one-use credential from the retained activity intent.
        incoming.data = null
        verificationChannel?.invokeMethod("linkAvailable", null)
    }

    /** The share-sheet entry that was tapped decides the target: PDF Studio or the Space. */
    private fun routeShare(intent: Intent?) {
        val entry = intent?.component?.className.orEmpty()
        when {
            entry.endsWith(".ShareToChatPdf") -> chatCapture?.captureShare(intent)
            entry.endsWith(".ShareToStudio") -> studioShare?.capture(intent, true)
            entry.endsWith(".ShareToSpace") -> libraryShare?.capture(intent)
            else -> if (studioShare?.capture(intent, false) != true) libraryShare?.capture(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        reminders.notifyTap(intent, reminderChannel)
        if (intent.action == FocusNotification.OPEN) focusChannel?.invokeMethod("open", null)
        captureVerificationLink(intent)
        routeShare(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BeuNotices.bind(this, flutterEngine.dartExecutor.binaryMessenger)
        reminderChannel = reminders.bind(this, flutterEngine.dartExecutor.binaryMessenger)
        FocusBridge.register(this, flutterEngine.dartExecutor.binaryMessenger, focusAuth)
        focusChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/focus_open")
        focusChannel?.setMethodCallHandler { call, result ->
            if (call.method == "consume") result.success(consumeFocusIntent())
            else result.notImplemented()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/task")
            .setMethodCallHandler { call, result ->
                if (call.method == "background") {
                    result.success(moveTaskToBack(true))
                } else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/integrity")
            .setMethodCallHandler { call, result ->
                if (call.method == "isTrustedInstallation") {
                    result.success(ReleaseIntegrity.isTrusted(this))
                } else result.notImplemented()
            }
        verificationChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/verification_links")
        verificationChannel?.setMethodCallHandler { call, result ->
            if (call.method == "takeLinks") {
                val pending = verificationLinks.toList()
                verificationLinks.clear()
                result.success(pending)
            } else result.notImplemented()
        }
        captureVerificationLink(intent)
        networkMonitor?.dispose()
        networkMonitor = NetworkMonitor(this, flutterEngine.dartExecutor.binaryMessenger)
        pdfEngine?.dispose()
        pdfEngine = PdfStudioEngine(this, flutterEngine.dartExecutor.binaryMessenger)
        chatCapture?.dispose()
        chatCapture = ChatCapture(this, flutterEngine.dartExecutor.binaryMessenger)
        studioFiles?.dispose()
        studioFiles = StudioFiles(this, flutterEngine.dartExecutor.binaryMessenger)
        QuizVibration.register(this, flutterEngine.dartExecutor.binaryMessenger)
        NotesNavShare.register(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/pdf_downloads")
            .setMethodCallHandler { call, result ->
                if (call.method != "setDownloads") { result.notImplemented(); return@setMethodCallHandler }
                try {
                    val rows = call.arguments as? List<*> ?: emptyList<Any>()
                    PdfDownloadService.update(this, rows)
                    if (rows.isNotEmpty()) requestDownloadNotificationPermission()
                    result.success(null)
                } catch (e: Exception) { result.error("pdf_downloads", "Foreground download unavailable", null) }
            }
        libraryShare?.dispose()
        libraryShare = LibraryShareImport(this, flutterEngine.dartExecutor.binaryMessenger)
        studioShare?.dispose()
        studioShare = StudioJsonShare(this, flutterEngine.dartExecutor.binaryMessenger)
        routeShare(intent)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/update")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "startDownload" -> result.success(startDownload(
                            call.argument<String>("url") ?: error("Missing URL")
                        ))
                        "existingDownload" -> result.success(existingDownload(call.arguments as String))
                        "downloadState" -> result.success(downloadState((call.arguments as Number).toLong()))
                        "cancelDownload" -> {
                            downloads().remove((call.arguments as Number).toLong())
                            result.success(null)
                        }
                        "installApk" -> result.success(installApk(call.arguments as String))
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("update", e.message, null)
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/task").setMethodCallHandler(null)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "notesnav/pdf_downloads").setMethodCallHandler(null)
        PdfDownloadService.update(this, emptyList<Any>())
        reminderChannel?.setMethodCallHandler(null)
        reminderChannel = null
        focusAuth.dispose()
        focusChannel?.setMethodCallHandler(null)
        focusChannel = null
        verificationChannel?.setMethodCallHandler(null)
        verificationChannel = null
        verificationLinks.clear()
        networkMonitor?.dispose()
        networkMonitor = null
        pdfEngine?.dispose()
        pdfEngine = null
        chatCapture?.dispose()
        chatCapture = null
        studioFiles?.dispose()
        studioFiles = null
        libraryShare?.dispose()
        libraryShare = null
        studioShare?.dispose()
        studioShare = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Deprecated("Android activity result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        focusAuth.onResult(requestCode, resultCode)
        studioFiles?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>,
        grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == FocusNotification.REQUEST_CODE &&
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            FocusNotification.refresh(this)
        }
    }

    private fun requestDownloadNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33 || !hasWindowFocus() ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        val preferences = getSharedPreferences("notesnav_notification_settings", Context.MODE_PRIVATE)
        if (preferences.getBoolean("download_permission_requested", false)) return
        preferences.edit().putBoolean("download_permission_requested", true).apply()
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4952)
    }

    private fun downloads() = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager

    private fun updateFile(): File {
        val root = getExternalFilesDir(null) ?: error("Update storage unavailable")
        val dir = File(root, "updates")
        if (!dir.exists() && !dir.mkdirs()) error("Could not create update folder")
        return File(dir, "NotesNav.apk")
    }

    // DownloadManager owns the request even if Flutter is closed. Match the
    // exact release URL so reopening the app never restarts that transfer.
    private fun existingDownload(url: String): Long? {
        downloads().query(DownloadManager.Query())?.use { cursor ->
            val id = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_ID)
            val title = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TITLE)
            val uri = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_URI)
            val status = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS)
            while (cursor.moveToNext()) {
                if (cursor.getString(title) == "NotesNav update" &&
                    cursor.getString(uri) == url &&
                    cursor.getInt(status) != DownloadManager.STATUS_FAILED) {
                    if (cursor.getInt(status) == DownloadManager.STATUS_SUCCESSFUL &&
                        !updateFile().isFile) continue
                    return cursor.getLong(id)
                }
            }
        }
        return null
    }

    private fun startDownload(url: String): Long {
        val uri = Uri.parse(url)
        require(uri.scheme == "https" && uri.host == "github.com") { "Invalid update URL" }
        existingDownload(url)?.let { return it }
        val manager = downloads()
        // Only remove prior update requests created by this app, not other downloads.
        manager.query(DownloadManager.Query())?.use { cursor ->
            val id = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_ID)
            val title = cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TITLE)
            while (cursor.moveToNext()) {
                if (cursor.getString(title) == "NotesNav update") {
                    manager.remove(cursor.getLong(id))
                }
            }
        }
        val file = updateFile()
        if (file.exists() && !file.delete()) error("Could not replace the old update")
        val request = DownloadManager.Request(uri)
            .setTitle("NotesNav update")
            .setDescription("Downloading the new version")
            .setMimeType("application/vnd.android.package-archive")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            .setDestinationInExternalFilesDir(this, null, "updates/NotesNav.apk")
        request.setAllowedOverMetered(true)
        return manager.enqueue(request)
    }

    private fun downloadState(id: Long): Map<String, Any?> {
        downloads().query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
            if (cursor.moveToFirst()) {
                fun number(column: String) = cursor.getLong(cursor.getColumnIndexOrThrow(column))
                val state = when (number(DownloadManager.COLUMN_STATUS).toInt()) {
                    DownloadManager.STATUS_SUCCESSFUL -> "done"
                    DownloadManager.STATUS_FAILED -> "failed"
                    DownloadManager.STATUS_PAUSED -> "paused"
                    DownloadManager.STATUS_PENDING -> "pending"
                    else -> "running"
                }
                return mapOf(
                    "state" to state,
                    "received" to number(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR),
                    "total" to number(DownloadManager.COLUMN_TOTAL_SIZE_BYTES),
                    "reason" to number(DownloadManager.COLUMN_REASON)
                )
            }
        }
        return mapOf("state" to "missing")
    }

    private fun installApk(path: String): Boolean {
        val file = File(path).canonicalFile
        require(file == updateFile().canonicalFile && file.isFile) { "Update file missing" }
        @Suppress("DEPRECATION")
        val archive = packageManager.getPackageArchiveInfo(file.path, 0)
        require(archive?.packageName == packageName) { "APK is not a NotesNav update" }
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")))
            return false
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(intent)
        return true
    }
}
