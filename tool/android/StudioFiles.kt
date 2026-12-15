package com.example.notesnav_app

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.util.UUID

/** Android document access and streaming exports for Studio-generated files. */
class StudioFiles(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "notesnav/studio_files")
    private data class Request(val code: Int, val result: MethodChannel.Result,
        val images: Boolean = false, val multiple: Boolean = false, val pdf: File? = null)
    private var pending: Request? = null
    private var disposed = false
    private val imports = File(activity.cacheDir, "studio_imports")
    private val shared = File(activity.cacheDir, "studio_shared")

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                check(!disposed && pending == null) { "Another file action is running." }
                when (call.method) {
                    "pick" -> {
                        val kind = call.argument<String>("kind")
                        require(kind == "images" || kind == "json") { "Unsupported file type." }
                        val images = kind == "images"
                        val multiple = images && call.argument<Boolean>("multiple") == true
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = if (images) "image/*" else "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, if (images)
                                arrayOf("image/png", "image/jpeg", "image/svg+xml")
                                else arrayOf("application/json", "text/plain", "application/octet-stream"))
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        launch(Request(PICK, result, images, multiple), intent)
                    }
                    "exportPdf" -> {
                        val file = generatedPdf(call.argument<String>("path"))
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/pdf"
                            putExtra(Intent.EXTRA_TITLE, file.name)
                            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                        }
                        launch(Request(EXPORT, result, pdf = file), intent)
                    }
                    "sharePdf" -> share(generatedPdf(call.argument<String>("path")), result)
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("studio_files", e.message, null)
            }
        }
    }

    private fun generatedPdf(path: String?): File {
        val root = File(activity.getDir("flutter", Context.MODE_PRIVATE), "pdf_studio_v1").canonicalFile
        val file = File(path ?: error("Missing PDF path")).canonicalFile
        require(file.path.startsWith(root.path + File.separator)) { "Not a Studio PDF." }
        val parts = file.relativeTo(root).invariantSeparatorsPath.split("/")
        require(parts.size == 4 && parts[1] == "saved" && file.extension.equals("pdf", true) &&
            file.isFile && file.length() in 1L..MAX_PDF) { "Invalid Studio PDF." }
        return file
    }

    @Suppress("DEPRECATION")
    private fun launch(request: Request, intent: Intent) {
        pending = request
        try { activity.startActivityForResult(intent, request.code) }
        catch (e: Exception) { pending = null; throw e }
    }

    fun onActivityResult(code: Int, status: Int, data: Intent?) {
        val request = pending ?: return
        if (request.code != code) return
        if (status != Activity.RESULT_OK || data == null) {
            pending = null
            request.result.success(if (code == PICK) emptyList<Any>() else false)
            return
        }
        Thread {
            try {
                val value: Any = if (code == PICK) importFiles(request, data) else {
                    val uri = data.data ?: error("No output location selected.")
                    require(uri.scheme == "content")
                    val source = request.pdf ?: error("Missing source PDF.")
                    activity.contentResolver.openOutputStream(uri, "wt")?.use { output ->
                        source.inputStream().use { input -> copyLimited(input, output, MAX_PDF) }
                    } ?: error("Could not open output file.")
                    true
                }
                activity.runOnUiThread {
                    if (pending === request) { pending = null; request.result.success(value) }
                }
            } catch (e: Exception) {
                activity.runOnUiThread {
                    if (pending === request) { pending = null; request.result.error("studio_files", e.message, null) }
                }
            }
        }.start()
    }

    private fun importFiles(request: Request, intent: Intent): List<Map<String, String>> {
        val uris = linkedSetOf<Uri>()
        intent.data?.let { uris.add(it) }
        intent.clipData?.let { clip ->
            require(clip.itemCount <= 100) { "Select at most 100 files." }
            for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris.add(it) }
        }
        if (uris.isEmpty()) return emptyList()
        require(request.multiple || uris.size == 1) { "Select one file." }
        val created = mutableListOf<File>()
        try {
            var total = 0L
            return uris.map { uri ->
                require(uri.scheme == "content") { "Unsupported file location." }
                val name = displayName(uri)
                val extension = name.substringAfterLast('.', "").lowercase()
                require(extension in if (request.images) listOf("png", "jpg", "jpeg", "svg") else listOf("json", "txt")) {
                    "Unsupported file: $name"
                }
                val dir = File(imports, UUID.randomUUID().toString())
                check(dir.mkdirs()) { "Cannot create import folder." }
                created.add(dir)
                val file = File(dir, "import.$extension")
                val limit = if (request.images) minOf(12L * MB, 40L * MB - total) else 6L * MB
                require(limit > 0) { "Images exceed 40 MB." }
                val count = activity.contentResolver.openInputStream(uri)?.use { input ->
                    file.outputStream().use { output -> copyLimited(input, output, limit) }
                } ?: error("Could not read $name.")
                total += count
                mapOf("name" to name, "path" to file.path)
            }
        } catch (e: Exception) {
            created.forEach { it.deleteRecursively() }
            throw e
        }
    }

    private fun displayName(uri: Uri): String {
        val raw = activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
            ?: error("File name unavailable.")
        return raw.substringAfterLast('/').substringAfterLast('\\').take(240)
    }

    private fun share(pdf: File, result: MethodChannel.Result) {
        Thread {
            try {
                val dir = File(shared, UUID.randomUUID().toString())
                check(dir.mkdirs()) { "Could not prepare share." }
                val copy = File(dir, pdf.name)
                try {
                    pdf.inputStream().use { input -> copy.outputStream().use { out -> copyLimited(input, out, MAX_PDF) } }
                    val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.share", copy)
                    val cutoff = System.currentTimeMillis() - 7L * 24 * 60 * 60 * 1000
                    shared.listFiles()?.filter { it != dir && it.lastModified() < cutoff }?.forEach { it.deleteRecursively() }
                    activity.runOnUiThread {
                        try {
                            check(!disposed && !activity.isFinishing) { "Studio closed." }
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = "application/pdf"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                clipData = ClipData.newRawUri(pdf.name, uri)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            activity.startActivity(Intent.createChooser(intent, "Share PDF")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                            result.success(null)
                        } catch (e: Exception) { result.error("studio_files", e.message, null) }
                    }
                } catch (e: Exception) { dir.deleteRecursively(); throw e }
            } catch (e: Exception) { activity.runOnUiThread { result.error("studio_files", e.message, null) } }
        }.start()
    }

    fun dispose() {
        disposed = true
        pending?.result?.error("studio_files", "Studio closed.", null)
        pending = null
        channel.setMethodCallHandler(null)
    }

    companion object {
        private const val PICK = 49301
        private const val EXPORT = 49302
        private const val MB = 1024L * 1024
        private const val MAX_PDF = 100L * MB

        private fun copyLimited(input: InputStream, output: OutputStream, limit: Long): Long {
            val buffer = ByteArray(64 * 1024)
            var count = 0L
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                count += n
                require(count <= limit) { "File exceeds allowed size." }
                output.write(buffer, 0, n)
            }
            return count
        }
    }
}
