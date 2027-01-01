package com.example.notesnav_app

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.provider.DocumentsContract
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
        val images: Boolean = false, val multiple: Boolean = false, val pdf: File? = null,
        val offline: List<Pair<File, String>> = emptyList())
    private var pending: Request? = null
    private var disposed = false
    private val libraryCache = File(activity.cacheDir, "library_preview")
    private val imports = File(activity.cacheDir, "studio_imports")
    private val shared = File(activity.cacheDir, "studio_shared")

    init {
        Thread { libraryCache.listFiles()?.filter { it.lastModified() < System.currentTimeMillis() - 24L * 60 * 60 * 1000 }?.forEach { it.deleteRecursively() } }.start()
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
                                else arrayOf("application/json", "text/json", "text/markdown", "text/x-markdown", "application/markdown", "text/plain", "application/octet-stream"))
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        launch(Request(PICK, result, images, multiple), intent)
                    }
                    "linkPdfs", "linkFolder" -> {
                        val folder = call.method == "linkFolder"
                        val intent = Intent(if (folder) Intent.ACTION_OPEN_DOCUMENT_TREE else Intent.ACTION_OPEN_DOCUMENT).apply {
                            if (!folder) {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/pdf"
                                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, call.argument<Boolean>("multiple") != false)
                            }
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                        }
                        launch(Request(if (folder) LINK_FOLDER else LINK_PDF, result), intent)
                    }
                    "openLinkedPdf" -> {
                        val uri = linkedUri(call.argument<String>("uri"))
                        Thread {
                            try {
                                libraryCache.mkdirs()
                                val dir = File(libraryCache, UUID.randomUUID().toString())
                                check(dir.mkdirs())
                                val file = File(dir, "preview.pdf")
                                try {
                                    activity.contentResolver.openInputStream(uri)?.use { input ->
                                        file.outputStream().use { out -> copyLimited(input, out, 512L * MB) }
                                    } ?: error("File is unavailable. Locate the PDF again.")
                                    val head = ByteArray(5)
                                    file.inputStream().use { require(it.read(head) == 5 && String(head, Charsets.US_ASCII) == "%PDF-") { "Invalid PDF." } }
                                    activity.runOnUiThread { result.success(file.path) }
                                } catch (e: Exception) { dir.deleteRecursively(); throw e }
                            } catch (e: Exception) { activity.runOnUiThread { result.error("library_file", e.message, null) } }
                        }.start()
                    }
                    "releaseLinkedPdf" -> {
                        val file = File(call.argument<String>("path") ?: error("Missing path")).canonicalFile
                        val root = libraryCache.canonicalFile
                        if (file.name == "preview.pdf" && file.parentFile?.parentFile == root) file.parentFile?.deleteRecursively()
                        result.success(null)
                    }
                    "shareLinkedPdfs" -> {
                        val values = call.argument<List<String>>("uris") ?: emptyList()
                        require(values.isNotEmpty() && values.size <= 500) { "Select up to 500 PDFs." }
                        val uris = ArrayList(values.map { linkedUri(it) }.distinct())
                        val intent = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                            type = "application/pdf"
                            putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                            clipData = ClipData.newRawUri("PDF", uris.first()).apply {
                                for (uri in uris.drop(1)) addItem(ClipData.Item(uri))
                            }
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        activity.startActivity(Intent.createChooser(intent, "Share PDFs"))
                        result.success(null)
                    }
                    "shareLinkedPdf" -> {
                        val uri = linkedUri(call.argument<String>("uri"))
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "application/pdf"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            clipData = ClipData.newRawUri("PDF", uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        activity.startActivity(Intent.createChooser(intent, "Share PDF"))
                        result.success(null)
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
                    "sharePublicPdfLink" -> {
                        val url = Uri.parse(call.argument<String>("url") ?: error("Missing URL"))
                        require(url.scheme == "https" && !url.host.isNullOrBlank() && url.userInfo == null)
                        val title = call.argument<String>("title").orEmpty().take(300)
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, title + "\n" + url.toString())
                        }
                        activity.startActivity(Intent.createChooser(intent, "Share PDF link"))
                        result.success(null)
                    }
                    "shareOfflineWebPdf" -> {
                        val scope = call.argument<String>("scope") ?: error("Missing account")
                        require(Regex("guest|uid-[a-f0-9]{64}").matches(scope))
                        val root = File(activity.getDir("flutter", Context.MODE_PRIVATE), "offline_notes/$scope").canonicalFile
                        val file = File(call.argument<String>("path") ?: error("Missing PDF")).canonicalFile
                        require(file.parentFile == root && Regex("[a-f0-9]{64}\\.pdf").matches(file.name) &&
                            file.isFile && file.length() > 5) { "Not a saved public PDF." }
                        val index = org.json.JSONArray(File(root, "index.json").readText())
                        val entry = (0 until index.length()).map { index.getJSONObject(it) }.firstOrNull {
                            it.optString("id").startsWith("web-") && !it.optBoolean("isPremium", true) &&
                                File(it.optString("filePath")).canonicalFile == file
                        } ?: error("Public PDF not found in this account.")
                        val name = entry.optString("title", "PDF").replace(Regex("[^\\p{L}\\p{N} ._-]"), "_").take(100).trim().ifBlank { "PDF" }
                        share(listOf(file), result, if (name.endsWith(".pdf", true)) name else "$name.pdf")
                    }
                    "shareOfflinePdfs" -> {
                        val files = offlinePdfs(call)
                        share(files.map { it.first }, result, titles = files.map { it.second })
                    }
                    "saveOfflinePdfs" -> {
                        val files = offlinePdfs(call)
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        launch(Request(SAVE_OFFLINE, result, offline = files), intent)
                    }
                    "sharePdf" -> share(listOf(generatedPdf(call.argument<String>("path"))), result)
                    "sharePdfs" -> {
                        val paths = call.argument<List<String>>("paths") ?: emptyList()
                        require(paths.isNotEmpty() && paths.size <= 30) { "Select up to 30 PDFs to share." }
                        share(paths.distinct().map { generatedPdf(it) }, result)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("studio_files", e.message, null)
            }
        }
    }

    /** Saved free PDFs of this account that the app itself downloaded, with a clean file name each. */
    private fun offlinePdfs(call: io.flutter.plugin.common.MethodCall): List<Pair<File, String>> {
        val scope = call.argument<String>("scope") ?: error("Missing account")
        require(Regex("guest|uid-[a-f0-9]{64}").matches(scope))
        val paths = call.argument<List<String>>("paths") ?: emptyList()
        require(paths.isNotEmpty() && paths.size <= 100) { "Select up to 100 PDFs." }
        val root = File(activity.getDir("flutter", Context.MODE_PRIVATE), "offline_notes/$scope").canonicalFile
        val index = org.json.JSONArray(File(root, "index.json").readText())
        val entries = (0 until index.length()).map { index.getJSONObject(it) }
        return paths.distinct().map { path ->
            val file = File(path).canonicalFile
            require(file.parentFile == root && Regex("[a-f0-9]{64}\\.pdf").matches(file.name) &&
                file.isFile && file.length() > 5) { "Not a saved PDF." }
            val entry = entries.firstOrNull {
                !it.optBoolean("isPremium", true) && File(it.optString("filePath")).canonicalFile == file
            } ?: error("Saved PDF not found in this account.")
            val title = entry.optString("title", "PDF").replace(Regex("[^\\p{L}\\p{N} ._-]"), "_").take(100).trim().ifBlank { "PDF" }
            Pair(file, if (title.endsWith(".pdf", true)) title else "$title.pdf")
        }
    }

    private fun saveOffline(request: Request, data: Intent): Int {
        val tree = data.data ?: error("No folder selected.")
        require(tree.scheme == "content")
        val resolver = activity.contentResolver
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        for ((file, name) in request.offline) {
            val target = DocumentsContract.createDocument(resolver, parent, "application/pdf", name)
                ?: error("Could not create $name.")
            resolver.openOutputStream(target, "wt")?.use { output ->
                file.inputStream().use { input -> copyLimited(input, output, MAX_PDF) }
            } ?: error("Could not write $name.")
        }
        return request.offline.size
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
            request.result.success(if (code == PICK || code == LINK_PDF || code == LINK_FOLDER) emptyList<Any>() else false)
            return
        }
        Thread {
            try {
                val value: Any = if (code == PICK) importFiles(request, data) else if (code == SAVE_OFFLINE) saveOffline(request, data) else if (code == LINK_PDF || code == LINK_FOLDER) linkFiles(data, code == LINK_FOLDER) else {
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

    private fun linkedUri(value: String?): Uri {
        val uri = Uri.parse(value ?: error("Missing document reference"))
        require(uri.scheme == "content") { "Invalid document reference." }
        return uri
    }

    private fun linkFiles(intent: Intent, folder: Boolean): List<Map<String, Any>> {
        val resolver = activity.contentResolver
        val grants = linkedSetOf<Uri>()
        val rows = mutableListOf<Map<String, Any>>()
        val existing = resolver.persistedUriPermissions.filter { it.isReadPermission }.map { it.uri }.toSet()
        fun grant(uri: Uri) {
            require(uri.scheme == "content")
            resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (uri !in existing) grants.add(uri)
        }
        fun add(uri: Uri, parents: List<String>) {
            require(rows.size < 500) { "Select up to 500 PDFs at a time." }
            val name = displayName(uri)
            require(name.endsWith(".pdf", true) || resolver.getType(uri) == "application/pdf") { "Select PDF files only." }
            val size = resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
                if (it.moveToFirst() && !it.isNull(0)) it.getLong(0) else 0L
            } ?: 0L
            rows.add(mapOf("uri" to uri.toString(), "name" to name, "size" to size, "parents" to parents))
        }
        try {
            if (folder) {
                val tree = intent.data ?: return emptyList()
                grant(tree)
                val rootId = DocumentsContract.getTreeDocumentId(tree)
                val rootDoc = DocumentsContract.buildDocumentUriUsingTree(tree, rootId)
                val visited = mutableSetOf<String>()
                fun walk(id: String, parents: List<String>, depth: Int) {
                    require(depth <= 24 && visited.size < 2000) { "Folder is too large or deeply nested." }
                    if (!visited.add(id)) return
                    val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id)
                    val columns = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                        DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE)
                    resolver.query(children, columns, null, null, null)?.use { cursor ->
                        while (cursor.moveToNext()) {
                            val childId = cursor.getString(0)
                            val name = cursor.getString(1) ?: "Folder"
                            val mime = cursor.getString(2)
                            if (mime == DocumentsContract.Document.MIME_TYPE_DIR) walk(childId, parents + name, depth + 1)
                            else if (mime == "application/pdf" || name.endsWith(".pdf", true))
                                add(DocumentsContract.buildDocumentUriUsingTree(tree, childId), parents)
                        }
                    }
                }
                walk(rootId, listOf(displayName(rootDoc)), 0)
            } else {
                val uris = linkedSetOf<Uri>()
                intent.data?.let { uris.add(it) }
                intent.clipData?.let { clip ->
                    require(clip.itemCount <= 100) { "Select up to 100 PDFs at a time." }
                    for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris.add(it) }
                }
                for (uri in uris) { grant(uri); add(uri, emptyList()) }
            }
            if (rows.isEmpty()) for (uri in grants) resolver.releasePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            return rows
        } catch (e: Exception) {
            for (uri in grants) try { resolver.releasePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) } catch (_: Exception) {}
            throw e
        }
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
                require(extension in if (request.images) listOf("png", "jpg", "jpeg", "svg") else listOf("json", "txt", "md", "markdown")) {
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

    private fun share(pdfs: List<File>, result: MethodChannel.Result, nameOverride: String? = null,
                      titles: List<String>? = null) {
        Thread {
            try {
                require(pdfs.sumOf { it.length() } <= 512L * MB) { "Selected PDFs exceed 512 MB." }
                val dir = File(shared, UUID.randomUUID().toString())
                check(dir.mkdirs()) { "Could not prepare share." }
                try {
                    val uris = ArrayList<Uri>()
                    val names = mutableSetOf<String>()
                    for ((position, pdf) in pdfs.withIndex()) {
                        var name = titles?.get(position) ?: nameOverride ?: pdf.name
                        var index = 2
                        val base = name.removeSuffix(".pdf")
                        while (!names.add(name)) { name = "$base (${index++}).pdf" }
                        val copy = File(dir, name)
                        pdf.inputStream().use { input -> copy.outputStream().use { out -> copyLimited(input, out, MAX_PDF) } }
                        uris.add(FileProvider.getUriForFile(activity, "${activity.packageName}.share", copy))
                    }
                    val cutoff = System.currentTimeMillis() - 7L * 24 * 60 * 60 * 1000
                    shared.listFiles()?.filter { it != dir && it.lastModified() < cutoff }?.forEach { it.deleteRecursively() }
                    activity.runOnUiThread {
                        try {
                            check(!disposed && !activity.isFinishing) { "Studio closed." }
                            val intent = Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
                                type = "application/pdf"
                                if (uris.size == 1) putExtra(Intent.EXTRA_STREAM, uris.first())
                                else putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                                clipData = ClipData.newRawUri("PDF", uris.first()).apply {
                                    for (uri in uris.drop(1)) addItem(ClipData.Item(uri))
                                }
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            activity.startActivity(Intent.createChooser(intent, "Share PDFs")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                            result.success(null)
                        } catch (e: Exception) { dir.deleteRecursively(); result.error("studio_files", e.message, null) }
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
        private const val LINK_PDF = 49303
        private const val LINK_FOLDER = 49304
        private const val SAVE_OFFLINE = 49305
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
