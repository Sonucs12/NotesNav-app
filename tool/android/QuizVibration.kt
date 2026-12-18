package com.example.notesnav_app

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

object QuizVibration {
    @Suppress("DEPRECATION")
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "notesnav/quiz_vibration").setMethodCallHandler { call, result ->
            if (call.method != "correct" && call.method != "wrong") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                if (Settings.System.getInt(context.contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) == 0) {
                    result.success(null)
                    return@setMethodCallHandler
                }
                // Longer native pulses allow slower vibration motors to spin up.
                val correct = call.method == "correct"
                val fallback = if (correct) listOf(75L) else listOf(65L, 55L, 85L)
                val supplied = (call.arguments as? List<*>)?.mapNotNull { (it as? Number)?.toLong() }
                val pattern = supplied?.takeIf { it == fallback } ?: fallback
                // Android waveforms start with an off interval; web patterns start on.
                val waveform = longArrayOf(0L, *pattern.toLongArray())
                val vibrator = if (Build.VERSION.SDK_INT >= 31) {
                    context.getSystemService(VibratorManager::class.java)?.defaultVibrator
                } else {
                    context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }
                if (vibrator != null && vibrator.hasVibrator()) {
                    if (Build.VERSION.SDK_INT >= 26) {
                        val amplitudeControl = vibrator.hasAmplitudeControl()
                        val effect = if (correct) {
                            VibrationEffect.createOneShot(pattern[0],
                                if (amplitudeControl) 220 else VibrationEffect.DEFAULT_AMPLITUDE)
                        } else if (amplitudeControl) {
                            VibrationEffect.createWaveform(waveform, intArrayOf(0, 230, 0, 255), -1)
                        } else {
                            VibrationEffect.createWaveform(waveform, -1)
                        }
                        vibrator.vibrate(effect)
                    } else if (call.method == "correct") {
                        vibrator.vibrate(pattern[0])
                    } else {
                        vibrator.vibrate(waveform, -1)
                    }
                }
                result.success(null)
            } catch (_: Exception) {
                result.success(null)
            }
        }
    }
}
