package com.crystal.studio.labs.inkmd

import android.Manifest
import android.app.NotificationManager
import android.app.job.JobScheduler
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.nio.charset.StandardCharsets
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.crystal.studio.labs.inkmd/updater"
        private const val INTENT_CHANNEL = "com.crystal.studio.labs.inkmd/intent"
        private const val PERMISSIONS_CHANNEL = "com.crystal.studio.labs.inkmd/permissions"
        private const val BACKGROUND_SYNC_CHANNEL = "com.crystal.studio.labs.inkmd/background_sync"
        private const val BG_SYNC_PREFS = "inkmd_bg_sync_prefs"
        private const val BG_SYNC_JOB_ID = 4105
        private const val REQ_STORAGE_PERMISSION = 2001
        private const val REQ_NOTIFICATION_PERMISSION = 2002
        private const val MAX_OPEN_FILE_BYTES = 5 * 1024 * 1024 // 5 MB safety cap
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var intentChannel: MethodChannel? = null
    private var updaterChannel: MethodChannel? = null
    private var permissionsChannel: MethodChannel? = null
    private var backgroundSyncChannel: MethodChannel? = null
    private var pendingStoragePermissionResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var pendingContentUri: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureViewIntent(intent, notifyFlutter = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureViewIntent(intent, notifyFlutter = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        updaterChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .also { channel ->
                DirectUpdaterPlugin.statusCallback = { status, message ->
                    mainHandler.post {
                        channel.invokeMethod(
                            "onInstallStatus",
                            mapOf("status" to status, "message" to message),
                        )
                    }
                }
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getDeviceAbi" -> {
                            result.success(Build.SUPPORTED_ABIS.firstOrNull())
                        }
                        else -> {
                            val pathArg = call.argument<String>("path")
                            val handled = DirectUpdaterPlugin.handleCall(
                                context = this,
                                method = call.method,
                                pathArg = pathArg,
                                result = result,
                            )
                            if (!handled) {
                                result.notImplemented()
                            }
                        }
                    }
                }
            }

        intentChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INTENT_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getInitialContentUri" -> {
                            val payload = pendingContentUri
                            pendingContentUri = null
                            result.success(payload)
                        }
                        "readContentUri" -> {
                            val rawUri = call.argument<String>("uri")
                            if (rawUri.isNullOrBlank()) {
                                result.error("INVALID_URI", "Missing content URI.", null)
                                return@setMethodCallHandler
                            }
                            readUriSafelyAsync(rawUri, result)
                        }
                        else -> result.notImplemented()
                    }
                }
            }

        permissionsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSIONS_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getPermissionStatus" -> {
                            result.success(buildPermissionStatus())
                        }
                        "requestStoragePermission" -> {
                            handleRequestStoragePermission(result)
                        }
                        "requestNotificationPermission" -> {
                            handleRequestNotificationPermission(result)
                        }
                        "requestIgnoreBatteryOptimizations" -> {
                            result.success(openBatteryOptimizationSettings())
                        }
                        else -> result.notImplemented()
                    }
                }
            }

        backgroundSyncChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKGROUND_SYNC_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "schedulePeriodicSync" -> {
                            val minutes = (call.argument<Int>("intervalMinutes") ?: 15).coerceIn(15, 1440)
                            getSharedPreferences(BG_SYNC_PREFS, Context.MODE_PRIVATE)
                                .edit()
                                .putBoolean("periodic_enabled", true)
                                .putInt("interval_minutes", minutes)
                                .apply()
                            result.success(true)
                        }
                        "cancelPeriodicSync" -> {
                            getSharedPreferences(BG_SYNC_PREFS, Context.MODE_PRIVATE)
                                .edit()
                                .putBoolean("periodic_enabled", false)
                                .apply()
                            val scheduler = getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
                            scheduler?.cancel(BG_SYNC_JOB_ID)
                            result.success(true)
                        }
                        "enqueueOneShotSync" -> {
                            getSharedPreferences(BG_SYNC_PREFS, Context.MODE_PRIVATE)
                                .edit()
                                .putLong("last_oneshot_request_ms", System.currentTimeMillis())
                                .apply()
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            REQ_STORAGE_PERMISSION -> {
                val granted = grantResults.isNotEmpty() &&
                    grantResults.all { it == PackageManager.PERMISSION_GRANTED }
                pendingStoragePermissionResult?.success(granted)
                pendingStoragePermissionResult = null
            }
            REQ_NOTIFICATION_PERMISSION -> {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                pendingNotificationPermissionResult?.success(granted)
                pendingNotificationPermissionResult = null
            }
        }
    }

    private fun buildPermissionStatus(): Map<String, Boolean> {
        val isAndroid13Plus = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        val storageGranted = if (isAndroid13Plus) {
            true
        } else {
            checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }
        val notificationsGranted = if (isAndroid13Plus) {
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.areNotificationsEnabled() ?: true
        }
        val ignoringBatteryOptimizations = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.isIgnoringBatteryOptimizations(packageName) ?: true
        } else {
            true
        }
        return mapOf(
            "storageGranted" to storageGranted,
            "isAndroid13Plus" to isAndroid13Plus,
            "notificationsGranted" to notificationsGranted,
            "ignoringBatteryOptimizations" to ignoringBatteryOptimizations,
        )
    }

    private fun handleRequestStoragePermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            result.success(false)
            return
        }
        val readGranted = checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        val writeGranted = checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
        if (readGranted && writeGranted) {
            result.success(true)
            return
        }
        pendingStoragePermissionResult?.success(false)
        pendingStoragePermissionResult = result
        requestPermissions(
            arrayOf(
                Manifest.permission.READ_EXTERNAL_STORAGE,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ),
            REQ_STORAGE_PERMISSION,
        )
    }

    private fun handleRequestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            result.success(nm?.areNotificationsEnabled() ?: true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQ_NOTIFICATION_PERMISSION,
        )
    }

    private fun openBatteryOptimizationSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return false
        }
        return try {
            val intent = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    override fun onDestroy() {
        DirectUpdaterPlugin.statusCallback = null
        pendingStoragePermissionResult?.success(false)
        pendingStoragePermissionResult = null
        pendingNotificationPermissionResult?.success(false)
        pendingNotificationPermissionResult = null
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private fun captureViewIntent(incoming: Intent?, notifyFlutter: Boolean) {
        if (incoming == null || incoming.action != Intent.ACTION_VIEW) return
        val data = incoming.data ?: return
        val scheme = data.scheme?.lowercase()
        if (scheme != "content" && scheme != "file") return

        val payload = mapOf(
            "uri" to data.toString(),
            "displayName" to queryDisplayName(data),
            "mimeType" to (incoming.type ?: contentResolver.getType(data)),
        )

        if (notifyFlutter && intentChannel != null) {
            mainHandler.post {
                intentChannel?.invokeMethod("onContentUri", payload)
            }
        } else {
            pendingContentUri = payload
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        if (uri.scheme?.equals("file", ignoreCase = true) == true) {
            return uri.path?.let { File(it).name }
        }
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) cursor.getString(idx) else null
                    } else {
                        null
                    }
                }
        } catch (_: Exception) {
            null
        }
    }

    private fun readUriSafelyAsync(rawUri: String, result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                val uri = Uri.parse(rawUri)
                val scheme = uri.scheme?.lowercase()
                if (scheme != "content" && scheme != "file") {
                    mainHandler.post {
                        result.error("UNSUPPORTED_SCHEME", "Only content:// and file:// URIs are supported.", null)
                    }
                    return@execute
                }

                val stream = if (scheme == "file") {
                    val filePath = uri.path ?: throw IllegalArgumentException("Empty file URI path.")
                    val target = File(filePath)
                    if (!target.exists() || !target.isFile) {
                        throw IllegalArgumentException("File does not exist or is not readable.")
                    }
                    target.inputStream()
                } else {
                    contentResolver.openInputStream(uri)
                        ?: throw IllegalStateException("Unable to open input stream for URI.")
                }

                val out = ByteArrayOutputStream()
                val buffer = ByteArray(16 * 1024)
                var totalRead = 0
                stream.use { input ->
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        totalRead += n
                        if (totalRead > MAX_OPEN_FILE_BYTES) {
                            mainHandler.post {
                                result.error(
                                    "FILE_TOO_LARGE",
                                    "File exceeds the 5 MB limit for opening in InkMD.",
                                    null,
                                )
                            }
                            return@execute
                        }
                        for (i in 0 until n) {
                            if (buffer[i] == 0.toByte()) {
                                mainHandler.post {
                                    result.error(
                                        "BINARY_FILE",
                                        "Binary files containing NUL bytes cannot be opened as Markdown.",
                                        null,
                                    )
                                }
                                return@execute
                            }
                        }
                        out.write(buffer, 0, n)
                    }
                }

                val bytes = out.toByteArray()
                val decoder = StandardCharsets.UTF_8.newDecoder()
                    .onMalformedInput(CodingErrorAction.REPORT)
                    .onUnmappableCharacter(CodingErrorAction.REPORT)
                val content = try {
                    decoder.decode(ByteBuffer.wrap(bytes)).toString()
                } catch (_: CharacterCodingException) {
                    mainHandler.post {
                        result.error(
                            "INVALID_UTF8",
                            "File is not valid UTF-8 text.",
                            null,
                        )
                    }
                    return@execute
                }

                val displayName = queryDisplayName(uri)
                mainHandler.post {
                    result.success(
                        mapOf(
                            "uri" to rawUri,
                            "content" to content,
                            "displayName" to displayName,
                            "sizeBytes" to bytes.size,
                        ),
                    )
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("READ_FAILED", e.message ?: "Failed to read file URI.", null)
                }
            }
        }
    }
}
