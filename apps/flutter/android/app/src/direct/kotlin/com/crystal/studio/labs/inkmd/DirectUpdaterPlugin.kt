package com.crystal.studio.labs.inkmd

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

object DirectUpdaterPlugin {
    const val FLAVOR_NAME: String = "direct"
    private const val ACTION_INSTALL_COMMIT = "com.crystal.studio.labs.inkmd.ACTION_INSTALL_COMMIT"
    private const val UPDATES_DIR_NAME = "inkmd_updates"
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    internal var statusCallback: ((status: String, message: String?) -> Unit)? = null

    fun canRequestPackageInstalls(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    fun openUnknownAppSourcesSettings(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }

    fun getInstalledSigningCertSha256(context: Context): String? {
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
            extractPrimaryCertSha256(info)
        } catch (_: Exception) {
            null
        }
    }

    private fun extractPrimaryCertSha256(info: PackageInfo?): String? {
        if (info == null) return null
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

        val digest = MessageDigest.getInstance("SHA-256").digest(certBytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    @Suppress("DEPRECATION")
    private fun getArchiveInfo(pm: PackageManager, path: String): PackageInfo? {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageArchiveInfo(path, PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            pm.getPackageArchiveInfo(path, flags)
        }
    }

    private fun getLongVersionCode(info: PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
    }

    fun handleCall(
        context: Context,
        method: String,
        pathArg: String?,
        result: MethodChannel.Result,
    ): Boolean {
        when (method) {
            "getDistributionFlavor" -> {
                result.success(FLAVOR_NAME)
                return true
            }
            "getSigningCertSha256" -> {
                result.success(getInstalledSigningCertSha256(context))
                return true
            }
            "canRequestPackageInstalls" -> {
                result.success(canRequestPackageInstalls(context))
                return true
            }
            "openUnknownAppSourcesSettings" -> {
                openUnknownAppSourcesSettings(context)
                result.success(null)
                return true
            }
            "installApk" -> {
                if (pathArg.isNullOrBlank()) {
                    result.error("INVALID_ARG", "Missing APK path.", null)
                    return true
                }
                if (!canRequestPackageInstalls(context)) {
                    result.error(
                        "PERMISSION_REQUIRED",
                        "Install unknown apps permission is not granted.",
                        null,
                    )
                    return true
                }
                ioExecutor.execute {
                    try {
                        commitPackageInstallerSession(context.applicationContext, pathArg)
                        mainHandler.post { result.success(true) }
                    } catch (e: Exception) {
                        val msg = e.message ?: "APK installation failed."
                        mainHandler.post { result.error("INSTALL_FAILED", msg, null) }
                    }
                }
                return true
            }
            else -> return false
        }
    }

    private fun commitPackageInstallerSession(context: Context, rawPath: String) {
        val updatesDir = File(context.cacheDir, UPDATES_DIR_NAME).canonicalFile
        val apkFile = File(rawPath).canonicalFile
        if (!apkFile.path.startsWith(updatesDir.path + File.separator)) {
            throw SecurityException("APK path must reside inside app-private updates cache.")
        }
        if (!apkFile.exists() || !apkFile.isFile || apkFile.length() <= 0L) {
            throw IllegalStateException("APK file missing or empty: ${apkFile.name}")
        }

        val pm = context.packageManager
        val archiveInfo = getArchiveInfo(pm, apkFile.path)
            ?: throw IllegalStateException("Unable to inspect APK archive.")
        if (archiveInfo.packageName != context.packageName) {
            throw SecurityException("APK package name mismatch: ${archiveInfo.packageName}")
        }

        val installedCert = getInstalledSigningCertSha256(context)
        val archiveCert = extractPrimaryCertSha256(archiveInfo)
        if (installedCert.isNullOrBlank() || archiveCert.isNullOrBlank() || installedCert != archiveCert) {
            throw SecurityException("APK signing certificate does not match installed InkMD signature.")
        }

        val installedInfo = pm.getPackageInfo(context.packageName, 0)
        if (getLongVersionCode(archiveInfo) < getLongVersionCode(installedInfo)) {
            throw IllegalStateException("Refusing APK downgrade below installed versionCode.")
        }

        val installer = pm.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(apkFile.length())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }

        val sessionId = installer.createSession(params)
        installer.openSession(sessionId).use { session ->
            apkFile.inputStream().use { input ->
                session.openWrite("inkmd_update.apk", 0, apkFile.length()).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                    }
                    session.fsync(output)
                }
            }

            val callbackIntent = Intent(context, DirectInstallReceiver::class.java).apply {
                action = ACTION_INSTALL_COMMIT
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    PendingIntent.FLAG_MUTABLE
                } else {
                    0
                }
            val pendingIntent = PendingIntent.getBroadcast(context, sessionId, callbackIntent, flags)
            session.commit(pendingIntent.intentSender)
        }
    }
}

class DirectInstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirmIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirmIntent != null) {
                    confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(confirmIntent)
                }
                DirectUpdaterPlugin.statusCallback?.invoke("pendingUserAction", message)
            }
            PackageInstaller.STATUS_SUCCESS -> {
                DirectUpdaterPlugin.statusCallback?.invoke("success", null)
            }
            else -> {
                DirectUpdaterPlugin.statusCallback?.invoke("error", message ?: "Install status $status")
            }
        }
    }
}
