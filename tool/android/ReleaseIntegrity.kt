package com.example.notesnav_app

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import java.security.MessageDigest

/** Verify the current installed signer, rather than trusting a historical
 * certificate or an installer identity (GitHub APKs may be sideloaded). */
internal object ReleaseIntegrity {
    @Suppress("DEPRECATION")
    fun isTrusted(context: Context): Boolean {
        return try {
            val expected = ReleaseIntegrityConfig.SHA256
            if (expected.length != 64 ||
                context.packageName != "com.example.notesnav_app" ||
                (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
                return false
            }
            val manager = context.packageManager
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                manager.getPackageInfo(
                    context.packageName, PackageManager.GET_SIGNING_CERTIFICATES
                ).signingInfo?.apkContentsSigners
            } else {
                manager.getPackageInfo(
                    context.packageName, PackageManager.GET_SIGNATURES
                ).signatures
            }
            if (signatures == null || signatures.size != 1) return false
            val digest = MessageDigest.getInstance("SHA-256")
                .digest(signatures[0].toByteArray())
                .joinToString("") { "%02x".format(it.toInt() and 0xff) }
            digest == expected
        } catch (_: Exception) {
            false
        }
    }
}
