package com.example.notesnav_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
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
                if (context.checkSelfPermission(Manifest.permission.VIBRATE) != PackageManager.PERMISSION_GRANTED) {
                    result.success("unavailable")
                    return@setMethodCallHandler
                }
                val vibrator = if (Build.VERSION.SDK_INT >= 31) {
                    context.getSystemService(VibratorManager::class.java)?.defaultVibrator
                } else {
                    context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }
                if (vibrator == null || !vibrator.hasVibrator()) {
                    result.success("unavailable")
                    return@setMethodCallHandler
                }
                val correct = call.method == "correct"
                val pulse = 110L
                val waveform = longArrayOf(0L, 100L, 70L, 140L)
                val audio = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                // Quiz outcome feedback is interactive media.
                // Android still controls vibration intensity and policy.
                if (Build.VERSION.SDK_INT >= 26) {
                    val effect = if (correct) VibrationEffect.createOneShot(pulse, VibrationEffect.DEFAULT_AMPLITUDE)
                        else VibrationEffect.createWaveform(waveform, -1)
                    if (Build.VERSION.SDK_INT >= 33) {
                        vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA))
                    } else {
                        vibrator.vibrate(effect, audio)
                    }
                } else if (correct) {
                    vibrator.vibrate(pulse, audio)
                } else {
                    vibrator.vibrate(waveform, -1, audio)
                }
                result.success("requested")
            } catch (e: Exception) {
                Log.w("QuizVibration", "Could not request quiz vibration", e)
                result.success("failed")
            }
        }
    }
}
