package com.example.notesnav_app

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

/** Local-only browser runtime; never loads external web pages or requests. */
class PdfStudioEngine(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "notesnav/pdf_studio")
    private val handler = Handler(Looper.getMainLooper())
    private val root = File(activity.cacheDir, "pdf_studio_engine").canonicalFile
    private val origin = "https://notesnav-engine.invalid"
    private val assets = mapOf("/index.html" to "text/html", "/engine.js" to "application/javascript",
        "/worker.js" to "application/javascript", "/app-logo.png" to "image/png")
    private var web: WebView? = null
    private var ready = false
    @Volatile private var request: File? = null
    private var pending: MethodChannel.Result? = null
    private var output: FileOutputStream? = null
    private var written = 0L
    private var timeout: Runnable? = null
    @Volatile private var armedAt = 0L

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "run" -> run(call.arguments as String, result)
                    "close" -> { close(); result.success(null) }
                    "pasteImage" -> pasteImage(result)
                    else -> result.notImplemented()
                }
            } catch (e: Exception) { result.error("pdf_studio", e.message, null) }
        }
    }

    private fun run(path: String, result: MethodChannel.Result) {
        check(pending == null) { "PDF engine is busy." }
        handler.removeCallbacks(idleStop)
        val file = File(path).canonicalFile
        require(file.parentFile?.parentFile == root && file.name == "request.json" &&
            file.isFile && file.length() <= 64L * 1024 * 1024) { "Invalid or oversized engine request." }
        request = file
        synchronized(this) {
            output = null
            written = 0L
        }
        pending = result
        armTimeout()
        try {
            if (web == null) {
                activity.assets.open("flutter_assets/assets/pdf_engine/index.html").close()
                val view = WebView(activity)
                web = view
                view.settings.javaScriptEnabled = true
                view.settings.allowFileAccess = false
                view.settings.allowContentAccess = false
                view.settings.javaScriptCanOpenWindowsAutomatically = false
                view.settings.setSupportMultipleWindows(false)
                view.addJavascriptInterface(Bridge(), "NotesNavNative")
                view.webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(view: WebView, req: WebResourceRequest): Boolean = true
                    override fun shouldInterceptRequest(view: WebView, req: WebResourceRequest): WebResourceResponse {
                        val uri = req.url
                        if (uri.scheme != "https" || uri.host != "notesnav-engine.invalid" ||
                            req.method != "GET") return denied()
                        val name = uri.path ?: return denied()
                        if (name == "/request.json") {
                            val input = request ?: return denied()
                            return WebResourceResponse("application/json", "UTF-8", 200, "OK",
                                mapOf("Cache-Control" to "no-store"), FileInputStream(input))
                        }
                        val mime = assets[name] ?: return denied()
                        return try {
                            WebResourceResponse(mime, if (mime == "image/png") null else "UTF-8",
                                activity.assets.open("flutter_assets/assets/pdf_engine" + name))
                        } catch (_: Exception) { denied() }
                    }
                    override fun onPageFinished(view: WebView, url: String) {
                        if (web !== view || url != "$origin/index.html") return
                        ready = true
                        dispatch()
                    }
                    override fun onRenderProcessGone(view: WebView, detail: android.webkit.RenderProcessGoneDetail): Boolean {
                        fail("PDF engine ran out of browser resources. Try a smaller document.")
                        return true
                    }
                }
                view.loadUrl("$origin/index.html")
            } else if (ready) dispatch()
        } catch (e: Exception) {
            fail(e.message ?: "Offline PDF engine is unavailable.")
        }
    }

    /**
     * Only a stuck engine is stopped: there is no fixed time limit, so long notes
     * can take as long as they need while the engine keeps working.
     */
    private fun armTimeout() {
        timeout?.let { handler.removeCallbacks(it) }
        val expiry = Runnable { fail("The PDF engine stopped responding. Please try again.") }
        timeout = expiry
        armedAt = System.currentTimeMillis()
        handler.postDelayed(expiry, 300000L)
    }

    // Progress and saved pieces show the engine is alive; push the check back.
    private fun alive() {
        if (System.currentTimeMillis() - armedAt < 5000L) return
        handler.post { if (pending != null) armTimeout() }
    }

    private fun denied() = WebResourceResponse("text/plain", "UTF-8", 403, "Forbidden",
        emptyMap(), ByteArrayInputStream(ByteArray(0)))

    private fun dispatch() {
        if (pending == null) return
        web?.evaluateJavascript("if(window.NotesNavEngine){window.NotesNavEngine.run()}else{NotesNavNative.fail('PDF engine failed to initialize')}", null)
    }

    private inner class Bridge {
        @JavascriptInterface fun progress(step: String, percent: Double) {
            alive()
            handler.post { if (pending != null) channel.invokeMethod("progress",
                mapOf("step" to step.take(200), "percent" to percent.coerceIn(0.0, 100.0))) }
        }
        @JavascriptInterface fun writePdf(chunk: String) {
            alive()
            synchronized(this@PdfStudioEngine) {
                val file = request ?: error("No active PDF request")
                require(chunk.length <= 70000) { "Invalid PDF chunk" }
                val bytes = Base64.decode(chunk, Base64.DEFAULT)
                written += bytes.size
                require(written <= 100L * 1024 * 1024) { "PDF exceeds size limit" }
                if (output == null) output = FileOutputStream(File(file.parentFile, "output.pdf"))
                output!!.write(bytes)
            }
        }
        @JavascriptInterface fun complete(json: String) {
            handler.post {
                if (pending == null) return@post
                if (json.length > 8 * 1024 * 1024) { fail("Engine result too large."); return@post }
                val result = pending
                try {
                    finishJob()
                    result?.success(json)
                } catch (e: Exception) { fail(e.message ?: "Could not save PDF.") }
            }
        }
        @JavascriptInterface fun fail(message: String) {
            handler.post { this@PdfStudioEngine.fail(message.take(500)) }
        }
    }

    private fun finishJob() {
        timeout?.let { handler.removeCallbacks(it) }
        timeout = null
        synchronized(this) {
            output?.close()
            output = null
            request = null
        }
        pending = null
    }

    private fun fail(message: String) {
        val result = pending
        try { finishJob() } catch (_: Exception) { pending = null; request = null }
        destroyWeb()
        result?.error("pdf_studio", message, null)
    }

    private fun destroyWeb() {
        val view = web
        web = null
        ready = false
        view?.stopLoading()
        view?.removeJavascriptInterface("NotesNavNative")
        view?.destroy()
    }

    // Leaving PDF Studio keeps the engine page for a while, like a web tab that
    // stays open. Its prepared figures and formulas make the next PDF much faster.
    private fun close() {
        if (pending != null) {
            fail("PDF Studio closed.")
            return
        }
        handler.removeCallbacks(idleStop)
        handler.postDelayed(idleStop, 600000L)
    }
    private val idleStop = Runnable { if (pending == null) destroyWeb() }
    fun dispose() {
        handler.removeCallbacks(idleStop)
        if (pending != null) fail("PDF Studio closed.") else destroyWeb()
        channel.setMethodCallHandler(null)
    }

    private fun pasteImage(result: MethodChannel.Result) {
        val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = clipboard.primaryClip
        val uris = if (clip == null) emptyList() else
            (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
                .filter { it.scheme == "content" }.distinct()
        if (uris.isEmpty()) { result.success(null); return }
        Thread {
            var lastError: Exception? = null
            for (uri in uris) {
                try {
                    val path = readClipboardUri(uri)
                    if (path != null) {
                        handler.post { result.success(path) }
                        return@Thread
                    }
                } catch (e: Exception) { lastError = e }
            }
            handler.post {
                if (lastError != null) result.error("clipboard", lastError?.message, null)
                else result.success(null)
            }
        }.start()
    }

    private fun readClipboardUri(uri: Uri): String? {
        val resolver = activity.contentResolver
        val mime = resolver.getType(uri)?.substringBefore(';')?.lowercase()
        val dir = File(root, "clipboard").apply { mkdirs() }
        val raw = File.createTempFile("pasted-", ".tmp", dir)
        var outputFile: File? = null
        try {
            resolver.openInputStream(uri)?.use { input ->
                raw.outputStream().use { out ->
                    val bytes = ByteArray(65536)
                    var total = 0L
                    while (true) {
                        val n = input.read(bytes)
                        if (n < 0) break
                        total += n
                        require(total <= 12L * 1024 * 1024) { "Clipboard image exceeds 12 MB" }
                        out.write(bytes, 0, n)
                    }
                }
            } ?: return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(raw.path, bounds)
            val actual = bounds.outMimeType
            val extension = when {
                actual == "image/png" -> ".png"
                actual == "image/jpeg" -> ".jpg"
                bounds.outWidth > 0 && bounds.outHeight > 0 -> ".png"
                mime == "image/svg+xml" -> ".svg"
                else -> return null
            }
            val target = File.createTempFile("pasted-", extension, dir)
            outputFile = target
            if (actual == "image/png" || actual == "image/jpeg" || extension == ".svg") {
                raw.copyTo(target, overwrite = true)
            } else {
                // WebP, GIF and other Android-decodable raster formats are
                // normalized to a still PNG accepted by the PDF renderer.
                var sample = 1
                while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 4096) sample *= 2
                val options = BitmapFactory.Options().apply { inSampleSize = sample }
                val bitmap = BitmapFactory.decodeFile(raw.path, options) ?: return null
                try {
                    target.outputStream().use { out ->
                        check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) { "Could not convert clipboard image" }
                    }
                } finally { bitmap.recycle() }
            }
            require(target.length() in 1L..(12L * 1024 * 1024)) { "Clipboard image exceeds 12 MB" }
            outputFile = null
            return target.path
        } finally {
            raw.delete()
            outputFile?.delete()
        }
    }
}
