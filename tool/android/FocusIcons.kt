package com.example.notesnav_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

internal object FocusIcons {
    private val worker = Executors.newSingleThreadExecutor()

    fun register(context: Context, messenger: BinaryMessenger) {
        val pm = context.applicationContext.packageManager
        MethodChannel(messenger, "notesnav/focus_icons").setMethodCallHandler { call, result ->
            val id = call.arguments as? String
            if (call.method != "icon" || id == null) {
                result.notImplemented()
            } else {
                worker.execute {
                    val bytes = runCatching {
                        val icon = pm.getApplicationIcon(id)
                        val bitmap = Bitmap.createBitmap(144, 144, Bitmap.Config.ARGB_8888)
                        icon.setBounds(0, 0, bitmap.width, bitmap.height)
                        icon.draw(Canvas(bitmap))
                        val buffer = ByteArrayOutputStream()
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, buffer)
                        bitmap.recycle()
                        buffer.toByteArray()
                    }.getOrNull()
                    result.success(bytes)
                }
            }
        }
    }
}
