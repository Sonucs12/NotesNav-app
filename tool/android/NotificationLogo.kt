package com.example.notesnav_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas

/** NotesNav logo for notifications: one-color status bar icon plus the full-color logo shown in the shade. */
internal object NotificationLogo {
    fun small(c: Context): Int = c.resources.getIdentifier("ic_stat_notesnav", "drawable", c.packageName)

    fun large(c: Context): Bitmap? = try {
        val id = c.resources.getIdentifier("ic_launcher_foreground", "drawable", c.packageName)
        val d = c.getDrawable(id)?.mutate()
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
