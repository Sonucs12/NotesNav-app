package com.example.notesnav_app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.UUID

class LibraryShareImport(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "notesnav/library_share")
    private val resolver get() = activity.contentResolver
    private val root get() = File(activity.filesDir, "library_imports")
    private val authority get() = activity.packageName + ".share"
    private data class Batch(val id: String, val uris: List<Uri>, val created: MutableList<File> = mutableListOf(), var prepared: Boolean = false)
    private val queue = ArrayDeque<Batch>()
    private var current: Batch? = null
    private var busy = false
    @Volatile private var disposed = false
    private val maxBytes = 512L * 1024 * 1024

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "take" -> {
                        check(!busy)
                        if (current != null || queue.isEmpty()) {
                            result.success(null)
                        } else {
                            val batch = queue.removeFirst()
                            current = batch
                            work(result) {
                                val rows = batch.uris.mapNotNull { uri ->
                                    try { metadata(uri) } catch (_: Exception) { null }
                                }
                                mapOf("id" to batch.id, "files" to rows,
                                    "skipped" to batch.uris.size - rows.size)
                            }
                        }
                    }
                    "prepare" -> {
                        val batch = requireBatch(call.argument<String>("id"))
                        val scope = scope(call.argument<String>("scope"))
                        check(!batch.prepared)
                        work(result) {
                            try {
                                val rows = mutableListOf<Map<String, Any>>()
                                var skipped = 0
                                var total = 0L
                                for (uri in batch.uris) {
                                    try {
                                        val info = metadata(uri)
                                        val size = info["size"] as Long
                                        require(size <= maxBytes - total)
                                        val row = prepare(uri, info, scope, batch, maxBytes - total)
                                        rows.add(row)
                                        total += row["size"] as Long
                                    } catch (_: Exception) { skipped++ }
                                }
                                check(rows.isNotEmpty()) { "No readable PDFs. Share the files again." }
                                batch.prepared = true
                                mapOf("files" to rows, "skipped" to skipped)
                            } catch (e: Exception) {
                                rollback(batch)
                                throw e
                            }
                        }
                    }
                    "finish" -> {
                        val batch = requireBatch(call.argument<String>("id"))
                        check(!busy)
                        val saved = call.argument<Boolean>("saved") == true
                        if (!saved) rollback(batch)
                        current = null
                        result.success(null)
                        if (queue.isNotEmpty()) channel.invokeMethod("available", null)
                    }
                    "removeOwned" -> {
                        val scope = scope(call.argument<String>("scope"))
                        val values = call.argument<List<String>>("uris") ?: emptyList()
                        // Deletion is restricted to our own imported files for this account.
                        for (value in values) removeOwned(scope, Uri.parse(value))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("library_share", e.message, null)
            }
        }
    }

    @Suppress("DEPRECATION")
    fun capture(intent: Intent?) {
        if (intent == null || intent.action !in listOf(Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE)) return
        val uris = linkedSetOf<Uri>()
        try {
            if (intent.action == Intent.ACTION_SEND) {
                intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.add(it) }
            } else {
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.addAll(it.take(100)) }
            }
            intent.clipData?.let { clip ->
                for (i in 0 until minOf(clip.itemCount, 100)) {
                    clip.getItemAt(i).uri?.let { uris.add(it) }
                }
            }
        } catch (_: Exception) { /* Malformed external intent. */ }
        // Prevent replay after activity recreation. Keep temporary URI grants
        // alive on this activity until the user confirms or dismisses.
        intent.action = Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_STREAM)
        intent.clipData = null
        val safe = uris.filter { it.scheme == "content" &&
            it.authority?.startsWith(activity.packageName + ".") != true }.take(100)
        if (safe.isEmpty()) return
        if (queue.size >= 8) return
        queue.addLast(Batch(UUID.randomUUID().toString(), safe))
        channel.invokeMethod("available", null)
    }

    private fun requireBatch(id: String?): Batch =
        current?.takeIf { it.id == id } ?: error("Share request expired.")

    private fun scope(value: String?): String {
        require(value != null && Regex("guest|uid-[a-f0-9]{64}").matches(value)) { "Invalid account." }
        return value
    }

    private fun metadata(uri: Uri): Map<String, Any> {
        require(uri.scheme == "content")
        var name = "Shared PDF.pdf"
        var size = 0L
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
            if (it.moveToFirst()) {
                if (!it.isNull(0)) name = it.getString(0)
                if (!it.isNull(1)) size = it.getLong(1).coerceAtLeast(0)
            }
        }
        require(resolver.getType(uri) == "application/pdf" || name.endsWith(".pdf", true)) { "PDF files only." }
        name = name.substringAfterLast('/').substringAfterLast('\\')
            .replace(Regex("[\\p{Cntrl}]"), "").take(180).trim()
        if (name.isEmpty() || name == "." || name == "..") name = "Shared PDF.pdf"
        if (!name.endsWith(".pdf", true)) name += ".pdf"
        return mapOf("uri" to uri.toString(), "name" to name, "size" to size)
    }

    private fun validate(uri: Uri) {
        resolver.openInputStream(uri)?.use { input ->
            val head = ByteArray(5)
            var read = 0
            while (read < head.size) {
                val n = input.read(head, read, head.size - read)
                if (n <= 0) break
                read += n
            }
            require(read == 5 && String(head, Charsets.US_ASCII) == "%PDF-") { "Invalid PDF." }
        } ?: error("File unavailable.")
    }

    private fun prepare(uri: Uri, info: Map<String, Any>, scope: String, batch: Batch, limit: Long): Map<String, Any> {
        require(limit > 0)
        validate(uri)
        // Existing persistent access needs no copy.
        if (resolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission }) return info
        // Temporary shares are copied. New persistent grants are deliberately
        // not retained until an explicit document-picker action.
        val account = File(root, scope)
        check(account.isDirectory || account.mkdirs())
        val temp = File(account, UUID.randomUUID().toString() + ".tmp")
        val digest = MessageDigest.getInstance("SHA-256")
        try {
            var bytes = 0L
            resolver.openInputStream(uri)?.use { input ->
                temp.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        if (n == 0) continue
                        bytes += n
                        require(bytes <= limit) { "Shared PDFs exceed the storage limit." }
                        digest.update(buffer, 0, n)
                        output.write(buffer, 0, n)
                    }
                }
            } ?: error("Could not read PDF.")
            require(bytes > 0)
            val hash = digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
            val dir = File(account, hash)
            check(dir.isDirectory || dir.mkdirs())
            val file = File(dir, info["name"] as String)
            if (!file.exists()) {
                check(temp.renameTo(file)) { "Could not save PDF." }
                batch.created.add(file)
            }
            val localUri = FileProvider.getUriForFile(activity, authority, file)
            return info + mapOf("uri" to localUri.toString(), "size" to bytes)
        } finally { temp.delete() }
    }

    private fun removeOwned(scope: String, uri: Uri) {
        if (uri.authority != authority) return
        val parts = uri.pathSegments
        if (parts.size != 4 || parts[0] != "library_imports" || parts[1] != scope ||
            !Regex("[a-f0-9]{64}").matches(parts[2])) return
        val dir = File(File(root, scope), parts[2]).canonicalFile
        val file = File(dir, parts[3]).canonicalFile
        if (file.parentFile != dir || !file.extension.equals("pdf", true)) return
        file.delete()
        if (dir.list()?.isEmpty() == true) dir.delete()
    }

    private fun rollback(batch: Batch) {
        for (file in batch.created) {
            file.delete()
            val dir = file.parentFile
            if (dir?.list()?.isEmpty() == true) dir.delete()
        }
        batch.created.clear()
    }

    private fun work(result: MethodChannel.Result, task: () -> Any) {
        check(!busy)
        busy = true
        Thread {
            try {
                val value = task()
                activity.runOnUiThread {
                    busy = false
                    if (!disposed) result.success(value)
                }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    busy = false
                    if (!disposed) result.error("library_share", e.message, null)
                }
            }
        }.start()
    }

    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        queue.clear()
        // Do not delete confirmed copies if the engine shuts down mid-commit.
        current = null
    }
}
