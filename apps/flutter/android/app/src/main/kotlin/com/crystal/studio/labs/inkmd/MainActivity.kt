package com.crystal.studio.labs.inkmd

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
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
        private const val MAX_OPEN_FILE_BYTES = 5 * 1024 * 1024 // 5 MB safety cap
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var intentChannel: MethodChannel? = null
    private var updaterChannel: MethodChannel? = null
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
    }

    override fun onDestroy() {
        DirectUpdaterPlugin.statusCallback = null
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
