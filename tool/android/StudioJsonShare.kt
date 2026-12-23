package com.example.notesnav_app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction

/** Receives a JSON file shared from another app and hands its text to PDF Studio. */
class StudioJsonShare(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "notesnav/studio_share")
    private val queue = ArrayDeque<Map<String, String>>()
    private var reading = 0
    @Volatile private var disposed = false
    private val maxBytes = 32L * 1024 * 1024

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "take") result.success(queue.removeFirstOrNull())
            else result.notImplemented()
        }
    }

    /** Returns true when the intent was a shared JSON file, so no other importer should read it. */
    @Suppress("DEPRECATION")
    fun capture(intent: Intent?, forced: Boolean = false): Boolean {
        if (intent == null || intent.action != Intent.ACTION_SEND) return false
        val type = intent.type?.lowercase()
        if (!forced && type != "application/json" && type != "text/json") return false
        val uri = try {
            intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
        } catch (_: Exception) { null }
        // Some apps share the JSON as plain text instead of a file.
        val sharedText = if (uri == null) intent.getStringExtra(Intent.EXTRA_TEXT)?.trim() else null
        // Prevent replay after activity recreation.
        intent.action = Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_STREAM)
        intent.clipData = null
        if (uri == null && sharedText != null && sharedText.length <= maxBytes &&
            (sharedText.startsWith("{") || sharedText.startsWith("["))) {
            if (queue.size + reading < 4) {
                queue.addLast(mapOf("name" to "Shared JSON", "text" to sharedText))
                channel.invokeMethod("available", null)
            }
            return true
        }
        if (uri == null || uri.scheme != "content" ||
            uri.authority?.startsWith(activity.packageName + ".") == true) {
            channel.invokeMethod("failed", "Could not read the shared file.")
            return true
        }
        if (queue.size + reading >= 4) return true
        reading++
        Thread {
            val row = try { read(uri) } catch (_: Exception) { null }
            activity.runOnUiThread {
                reading--
                if (disposed) return@runOnUiThread
                if (row == null) {
                    channel.invokeMethod("failed", "Could not read the shared JSON. Use a UTF-8 file under 32 MB.")
                } else {
                    queue.addLast(row)
                    channel.invokeMethod("available", null)
                }
            }
        }.start()
        return true
    }

    private fun read(uri: Uri): Map<String, String> {
        val resolver = activity.contentResolver
        var name = "Shared JSON"
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0)?.let { name = it }
        }
        name = name.substringAfterLast('/').trim().take(80).ifEmpty { "Shared JSON" }
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val out = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            var total = 0L
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                total += count
                require(total <= maxBytes) { "Too large" }
                out.write(buffer, 0, count)
            }
            out.toByteArray()
        } ?: error("Unreadable")
        val text = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.REPORT)
            .onUnmappableCharacter(CodingErrorAction.REPORT)
            .decode(ByteBuffer.wrap(bytes)).toString().removePrefix("\uFEFF")
        require(text.isNotBlank())
        return mapOf("name" to name, "text" to text)
    }

    fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        queue.clear()
    }
}
