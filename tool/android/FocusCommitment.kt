package com.example.notesnav_app

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal

internal class FocusCommitment(private val activity: Activity) {
    private val lock = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
    private var pending: ((Boolean) -> Unit)? = null
    private var signal: CancellationSignal? = null
    val supported get() = lock.isDeviceSecure

    @Suppress("DEPRECATION")
    fun verify(title: String, done: (Boolean) -> Unit) {
        if (!supported || pending != null) return done(false)
        pending = done
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                val cancel = CancellationSignal()
                signal = cancel
                BiometricPrompt.Builder(activity)
                    .setTitle(title)
                    .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG or
                        BiometricManager.Authenticators.DEVICE_CREDENTIAL)
                    .build().authenticate(cancel, activity.mainExecutor,
                        object : BiometricPrompt.AuthenticationCallback() {
                            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                                complete(true)
                            }
                            override fun onAuthenticationError(code: Int, message: CharSequence) {
                                complete(false)
                            }
                        })
            } else {
                val intent = lock.createConfirmDeviceCredentialIntent(title, "Confirm your screen lock")
                if (intent == null) complete(false) else activity.startActivityForResult(intent, 5842)
            }
        } catch (_: Exception) {
            complete(false)
        }
    }

    fun onResult(request: Int, code: Int) {
        if (request == 5842) complete(code == Activity.RESULT_OK)
    }

    private fun complete(ok: Boolean) {
        val done = pending
        pending = null
        signal = null
        done?.invoke(ok)
    }

    fun dispose() {
        signal?.cancel()
        complete(false)
    }
}
