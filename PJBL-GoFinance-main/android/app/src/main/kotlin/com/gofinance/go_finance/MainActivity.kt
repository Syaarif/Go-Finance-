package com.gofinance.go_finance

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.gofinance.app/installer"
    private val QUICK_SCAN_CHANNEL = "com.gofinance.app/quick_scan"

    private var quickScanChannel: MethodChannel? = null
    private var pendingOpenScan: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (isOpenScanIntent(intent)) {
            pendingOpenScan = true
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isOpenScanIntent(intent)) {
            pendingOpenScan = true
            quickScanChannel?.invokeMethod("onOpenScan", null)
        }
    }

    private fun isOpenScanIntent(intent: Intent?): Boolean {
        if (intent == null) return false
        return intent.action == GoFinanceScanWidgetProvider.ACTION_OPEN_SCAN ||
            intent.getBooleanExtra(GoFinanceScanWidgetProvider.EXTRA_OPEN_SCAN, false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "installApk") {
                val filePath = call.argument<String>("filePath")
                if (filePath != null) {
                    val success = installApk(filePath)
                    result.success(success)
                } else {
                    result.error("INVALID_PATH", "File path cannot be null", null)
                }
            } else {
                result.notImplemented()
            }
        }

        quickScanChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            QUICK_SCAN_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "consumePendingScan") {
                    val shouldOpen = pendingOpenScan
                    pendingOpenScan = false
                    result.success(shouldOpen)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    private fun installApk(filePath: String): Boolean {
        return try {
            val file = File(filePath)
            if (!file.exists()) {
                return false
            }

            val intent = Intent(Intent.ACTION_VIEW).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION
                val uri: Uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    FileProvider.getUriForFile(
                        this@MainActivity,
                        "${applicationContext.packageName}.fileprovider",
                        file
                    )
                } else {
                    Uri.fromFile(file)
                }
                setDataAndType(uri, "application/vnd.android.package-archive")
            }
            startActivity(intent)
            true
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }
    }
}
