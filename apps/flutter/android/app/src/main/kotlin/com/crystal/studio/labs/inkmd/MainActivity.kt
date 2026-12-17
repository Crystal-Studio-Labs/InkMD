package com.crystal.studio.labs.inkmd

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.crystal.studio.labs.inkmd/updater"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDeviceAbi" -> {
                        val primaryAbi = Build.SUPPORTED_ABIS.firstOrNull()
                        result.success(primaryAbi)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
