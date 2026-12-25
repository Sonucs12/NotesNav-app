package com.example.notesnav_app

import android.app.Activity
import android.app.Dialog
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.json.JSONTokener
import java.io.ByteArrayOutputStream

/** Public share preview only. No native JS interface is exposed to the web origin. */
class ChatCapture(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "notesnav/chat_capture")
    private val handler = Handler(Looper.getMainLooper())
    private var dialog: Dialog? = null
    private var web: WebView? = null
    private var pending: MethodChannel.Result? = null
    private var epoch = 0
    private var shots = 0
    private var lastShot = 0
    private var started = 0L
    private var poll: Runnable? = null
    private var sharedLink: String? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "takeLink") { val link = sharedLink; sharedLink = null; result.success(link); return@setMethodCallHandler }
            if (call.method != "preview") { result.notImplemented(); return@setMethodCallHandler }
            if (pending != null) { result.error("capture", "A preview is already open.", null); return@setMethodCallHandler }
            try {
                val url = call.argument<String>("url") ?: error("Missing link.")
                require(allowed(Uri.parse(url))) { "Use a public ChatGPT shared link." }
                val settings = JSONObject()
                val values = call.argument<Map<String, Boolean>>("settings").orEmpty()
                for (key in listOf("hideInChat", "labels", "actions", "users", "removeActivity"))
                    settings.put(key, values[key] ?: (key in listOf("labels", "actions", "removeActivity")))
                val script = activity.assets.open("flutter_assets/assets/chat_capture/capture.js")
                    .bufferedReader().use { it.readText() }
                pending = result
                open(url, settings, script)
            } catch (e: Exception) {
                if (pending != null) finish(error = e.message ?: "Could not open chat.")
                else result.error("capture", e.message, null)
            }
        }
    }

    fun captureShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND) return
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty().take(16384)
        val link = Regex("https://chatgpt[.]com/share/[A-Za-z0-9-]{8,128}(?![A-Za-z0-9-])/?").find(text)?.value
        intent.action = Intent.ACTION_MAIN
        intent.removeExtra(Intent.EXTRA_TEXT)
        if (link == null || !allowed(Uri.parse(link))) {
            channel.invokeMethod("invalidLink", null)
            return
        }
        sharedLink = link
        channel.invokeMethod("linkAvailable", null)
    }

    private fun allowed(uri: Uri): Boolean =
        uri.scheme == "https" && uri.host == "chatgpt.com" &&
            uri.userInfo == null && (uri.port == -1 || uri.port == 443) &&
            Regex("^/share/[A-Za-z0-9-]{8,128}/?$").matches(uri.path.orEmpty())

    private fun open(url: String, settings: JSONObject, script: String) {
        val id = ++epoch
        val d = Dialog(activity, android.R.style.Theme_Material_Light_NoActionBar)
        dialog = d
        val layout = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL }
        val status = TextView(activity).apply { text = "Loading shared conversation…"; setPadding(16, 12, 16, 12) }
        val row = LinearLayout(activity)
        val close = Button(activity).apply { text = "Cancel"; setOnClickListener { finish() } }
        val capture = Button(activity).apply { text = "Import chat"; isEnabled = false }
        row.addView(close, LinearLayout.LayoutParams(0, -2, 1f))
        row.addView(capture, LinearLayout.LayoutParams(0, -2, 1f))
        val view = WebView(activity)
        web = view
        view.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            mixedContentMode = android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW
        }
        view.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(v: WebView, req: WebResourceRequest): Boolean =
                req.isForMainFrame && !allowed(req.url)
            override fun onPageStarted(v: WebView, url: String, favicon: Bitmap?) {
                capture.isEnabled = false
                if (!allowed(Uri.parse(url))) { v.stopLoading(); status.text = "This shared link is unavailable." }
            }
            override fun onPageFinished(v: WebView, url: String) {
                if (epoch != id || !allowed(Uri.parse(url))) return
                v.evaluateJavascript(script + "\n;Boolean(globalThis.__notesnavAndroid?.settings(" + settings + "))") { answer ->
                    if (epoch != id) return@evaluateJavascript
                    capture.isEnabled = answer == "true"
                    status.text = if (capture.isEnabled) "Check the conversation, then import." else "Capture could not initialize. Try reopening the link."
                }
            }
        }
        capture.setOnClickListener {
            if (!allowed(Uri.parse(view.url.orEmpty()))) return@setOnClickListener
            capture.isEnabled = false
            status.text = "Collecting text and graphics…"
            shots = 0; lastShot = 0; started = android.os.SystemClock.elapsedRealtime()
            view.evaluateJavascript("Boolean(globalThis.__notesnavAndroid?.start())") { answer ->
                if (epoch != id) return@evaluateJavascript
                if (answer != "true") { capture.isEnabled = true; status.text = "Unable to start capture."; return@evaluateJavascript }
                tick(id, view, status, capture)
            }
        }
        layout.addView(status)
        layout.addView(row)
        layout.addView(view, LinearLayout.LayoutParams(-1, 0, 1f))
        d.setContentView(layout)
        d.setOnCancelListener { finish() }
        d.show()
        d.window?.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        view.loadUrl(url)
    }

    private fun tick(id: Int, view: WebView, status: TextView, button: Button) {
        if (epoch != id) return
        if (!allowed(Uri.parse(view.url.orEmpty()))) { finish(error = "The conversation changed."); return }
        if (android.os.SystemClock.elapsedRealtime() - started > 180000L) {
            finish(error = "Capture timed out. Try a shorter conversation."); return
        }
        view.evaluateJavascript("JSON.stringify({status:globalThis.__notesnavAndroid?.state?.status,shot:globalThis.__notesnavAndroid?.shot})") { raw ->
            if (epoch != id) return@evaluateJavascript
            try {
                val state = JSONObject(JSONTokener(raw).nextValue() as String)
                when (state.optString("status")) {
                    "done", "error" -> {
                        view.evaluateJavascript("JSON.stringify(globalThis.__notesnavAndroid.state)") { value ->
                            if (epoch != id) return@evaluateJavascript
                            try {
                                val json = JSONTokener(value).nextValue() as String
                                require(json.length <= 8500000) { "Capture is too large." }
                                val result = JSONObject(json)
                                if (result.optString("status") == "error") {
                                    status.text = result.optString("error").take(500)
                                    button.isEnabled = true
                                } else finish(value = result.getJSONObject("result").toString())
                            } catch (e: Exception) { finish(error = e.message ?: "Invalid capture.") }
                        }
                        return@evaluateJavascript
                    }
                    "running" -> {
                        val shot = state.optInt("shot", 0)
                        if (shot > 0 && shot != lastShot) {
                            lastShot = shot
                            val reply = JSONObject()
                            try {
                                require(++shots <= 40 && view.width > 0 && view.height > 0 &&
                                    view.width.toLong() * view.height <= 12000000L) { "Graphic capture limit reached." }
                                val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                                try {
                                    view.draw(Canvas(image))
                                    val bytes = ByteArrayOutputStream()
                                    image.compress(Bitmap.CompressFormat.PNG, 100, bytes)
                                    reply.put("ok", true).put("data", "data:image/png;base64," +
                                        Base64.encodeToString(bytes.toByteArray(), Base64.NO_WRAP))
                                } finally { image.recycle() }
                            } catch (e: Exception) { reply.put("ok", false).put("error", e.message ?: "Screenshot unavailable.") }
                            view.evaluateJavascript("globalThis.__notesnavAndroid?.deliver(" + shot + "," + reply + ")", null)
                        }
                    }
                    else -> { finish(error = "Capture stopped. Reopen the link."); return@evaluateJavascript }
                }
                val next = Runnable { tick(id, view, status, button) }
                poll = next
                handler.postDelayed(next, 250)
            } catch (e: Exception) { finish(error = e.message ?: "Could not capture chat.") }
        }
    }

    private fun finish(value: String? = null, error: String? = null) {
        ++epoch
        poll?.let { handler.removeCallbacks(it) }; poll = null
        val result = pending; pending = null
        val d = dialog; dialog = null
        val v = web; web = null
        d?.setOnCancelListener(null); d?.dismiss()
        v?.stopLoading()
        (v?.parent as? ViewGroup)?.removeView(v)
        v?.destroy()
        if (error != null) result?.error("capture", error, null) else result?.success(value)
    }

    fun dispose() { finish(); sharedLink = null; channel.setMethodCallHandler(null) }
}
