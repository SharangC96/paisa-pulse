package com.sharang.paisapulse.paisa_pulse

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Capture any cold-start deep link intent.
        intent?.dataString?.let { data ->
            if (data.startsWith("paisapulse://", ignoreCase = true)) {
                SmsBridge.initialDeepLink = data
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SmsBridge.METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(SmsBridge.hasSmsPermission(this))
                "requestPermission" -> {
                    if (SmsBridge.hasSmsPermission(this)) {
                        result.success(true)
                    } else {
                        pendingPermissionResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(
                                Manifest.permission.READ_SMS,
                                Manifest.permission.RECEIVE_SMS,
                            ),
                            SmsBridge.SMS_PERMISSION_REQUEST_CODE,
                        )
                    }
                }
                "readSmsInbox" -> {
                    val sinceMs = call.argument<Number>("sinceMs")?.toLong() ?: 0L
                    val limit = call.argument<Number>("limit")?.toInt() ?: 500
                    Thread {
                        val messages = SmsBridge.readInbox(this, sinceMs, limit)
                        runOnUiThread { result.success(messages) }
                    }.start()
                }
                "consumePendingSms" -> {
                    result.success(SmsBridge.consumePendingSms(this))
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SmsBridge.EVENT_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                SmsBridge.liveSink = events
            }

            override fun onCancel(arguments: Any?) {
                SmsBridge.liveSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SmsBridge.DEEPLINK_METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialLink" -> {
                    val link = SmsBridge.initialDeepLink
                    SmsBridge.initialDeepLink = null
                    result.success(link)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SmsBridge.DEEPLINK_EVENT_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                SmsBridge.deepLinkSink = events
            }

            override fun onCancel(arguments: Any?) {
                SmsBridge.deepLinkSink = null
            }
        })
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { data ->
            if (data.startsWith("paisapulse://", ignoreCase = true)) {
                SmsBridge.dispatchDeepLink(data)
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SmsBridge.SMS_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }
}
