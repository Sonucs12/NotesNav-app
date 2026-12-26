package com.example.notesnav_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas

/** NotesNav logo for notifications: one-color status bar icon plus the full-color logo shown in the shade. */
internal object NotificationLogo {
    // Direct references keep both drawables from being stripped in release builds.
    fun small(@Suppress("UNUSED_PARAMETER") c: Context): Int = R.drawable.ic_stat_notesnav

    fun large(c: Context): Bitmap? = try {
        val d = c.getDrawable(R.drawable.ic_launcher_foreground)?.mutate()
        if (d == null) null else {
            val px = (48 * c.resources.displayMetrics.density).toInt()
            val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            // The launcher vector keeps the logo in its middle safe zone; enlarge it to fill the icon.
            val size = (px * 2.2f).toInt()
            val left = (-size * 32f / 108f + px * 0.05f).toInt()
            val top = (-size * 38f / 108f + px * 0.05f).toInt()
            d.setBounds(left, top, left + size, top + size)
            d.draw(canvas)
            bitmap
        }
    } catch (_: Exception) {
        null
    }
}
