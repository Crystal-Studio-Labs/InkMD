package com.crystal.studio.labs.inkmd

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

/**
 * Play Store flavor stub: intentionally excludes REQUEST_INSTALL_PACKAGES,
 * FileProvider, and PackageInstaller APK sideloading code so the .aab remains
 * fully compliant with Google Play policy.
 *
 * Play In-App Updates API (AppUpdateManager) attaches here when Play Console
 * credentials are provisioned.
 */
object DirectUpdaterPlugin {
    const val FLAVOR_NAME: String = "play"

    @Volatile
    internal var statusCallback: ((status: String, message: String?) -> Unit)? = null

    private fun getInstalledSigningCertSha256(context: Context): String? {
        return try {
            val pm = context.packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pm.getPackageInfo(
                    context.packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES,
                )
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(context.packageName, PackageManager.GET_SIGNATURES)
            }
            val certBytes = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val signingInfo = info.signingInfo ?: return null
                val signers = if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo.signingCertificateHistory
                }
                signers.firstOrNull()?.toByteArray()
            } else {
                @Suppress("DEPRECATION")
                info.signatures?.firstOrNull()?.toByteArray()
            } ?: return null
            MessageDigest.getInstance("SHA-256").digest(certBytes)
                .joinToString("") { "%02x".format(it) }
        } catch (_: Exception) {
            null
        }
    }

    fun handleCall(
        context: Context,
        method: String,
        @Suppress("UNUSED_PARAMETER") pathArg: String?,
        result: MethodChannel.Result,
    ): Boolean {
        return when (method) {
            "getDistributionFlavor" -> {
                result.success(FLAVOR_NAME)
                true
            }
            "getSigningCertSha256" -> {
                result.success(getInstalledSigningCertSha256(context))
                true
            }
            "canRequestPackageInstalls" -> {
                result.success(false)
                true
            }
            "openUnknownAppSourcesSettings", "installApk" -> {
                result.error(
                    "UNSUPPORTED_FLAVOR",
                    "Direct APK installation is disabled in Play Store builds. Updates arrive via Google Play.",
                    null,
                )
                true
            }
            else -> false
        }
    }
}
