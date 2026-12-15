package com.example.notesnav_app

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Bitmap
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
        val file = File(path).canonicalFile
        require(file.parentFile?.parentFile == root && file.name == "request.json" &&
            file.isFile && file.length() <= 64L * 1024 * 1024) { "Invalid or oversized engine request." }
        request = file
        synchronized(this) {
            output = null
            written = 0L
        }
        pending = result
        val expiry = Runnable { fail("PDF generation timed out. Try a smaller document.") }
        timeout = expiry
        handler.postDelayed(expiry, 180000L)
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

    private fun denied() = WebResourceResponse("text/plain", "UTF-8", 403, "Forbidden",
        emptyMap(), ByteArrayInputStream(ByteArray(0)))

    private fun dispatch() {
        if (pending == null) return
        web?.evaluateJavascript("if(window.NotesNavEngine){window.NotesNavEngine.run()}else{NotesNavNative.fail('PDF engine failed to initialize')}", null)
    }

    private inner class Bridge {
        @JavascriptInterface fun progress(step: String, percent: Double) {
            handler.post { if (pending != null) channel.invokeMethod("progress",
                mapOf("step" to step.take(200), "percent" to percent.coerceIn(0.0, 100.0))) }
        }
        @JavascriptInterface fun writePdf(chunk: String) {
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

    private fun close() = fail("PDF Studio closed.")
    fun dispose() {
        close()
        channel.setMethodCallHandler(null)
    }

    private fun pasteImage(result: MethodChannel.Result) {
        val clipboard = activity.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = clipboard.primaryClip
        val uri = clip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
        if (uri == null || uri.scheme != "content") { result.success(null); return }
        val mime = activity.contentResolver.getType(uri)
        val extension = when (mime) {
            "image/png" -> "png"
            "image/jpeg" -> "jpg"
            "image/svg+xml" -> "svg"
            else -> { result.success(null); return }
        }
        Thread {
            try {
                val dir = File(root, "clipboard")
                dir.mkdirs()
                val file = File(dir, "pasted-" + System.currentTimeMillis() + "." + extension)
                try {
                    activity.contentResolver.openInputStream(uri)?.use { input ->
                        file.outputStream().use { out ->
                            val bytes = ByteArray(65536)
                            var total = 0L
                            while (true) {
                                val n = input.read(bytes)
                                if (n < 0) break
                                total += n
                                require(total <= 12L * 1024 * 1024) { "Image exceeds 12 MB" }
                                out.write(bytes, 0, n)
                            }
                        }
                    } ?: error("Cannot read clipboard image")
                    handler.post { result.success(file.path) }
                } catch (e: Exception) { file.delete(); throw e }
            } catch (e: Exception) {
                handler.post { result.error("clipboard", e.message, null) }
            }
        }.start()
    }
}
