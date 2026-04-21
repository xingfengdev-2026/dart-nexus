package com.nexus.route

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import mobile.Mobile

/**
 * Bridges Flutter ↔ Android VPN service.
 *
 * MethodChannel  "com.nexus.route/vpn"   — start / stop / isRunning
 * EventChannel   "com.nexus.route/status" — status broadcast stream
 */
class VpnMethodChannel(
    private val activity: Activity,
    flutterEngine: FlutterEngine,
) {
    companion object {
        const val METHOD_CHANNEL = "com.nexus.route/vpn"
        const val EVENT_CHANNEL  = "com.nexus.route/status"
        const val VPN_PERMISSION_REQUEST = 1001
    }

    // Pending node JSON from a connect() call awaiting VPN permission grant
    private var pendingNodeJson: String? = null

    private val methodChannel = MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL
    )
    private val eventChannel = EventChannel(
        flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL
    )

    private fun coreLog(message: String) {
        if (ProxyVpnService.logEnabled) {
            Mobile.log(message)
        }
    }

    private fun setCoreLogEnabled(enabled: Boolean) {
        ProxyVpnService.logEnabled = enabled
        Mobile.setLogEnabled(enabled)
        if (enabled) {
            val logPath = activity.filesDir.absolutePath + "/proxy_debug.log"
            val logErr = Mobile.setLogFile(logPath)
            if (logErr.isNotEmpty()) {
                android.util.Log.w("VpnMethodChannel", "setLogFile failed: $logErr")
            }
        }
    }

    init {
        // Default OFF. User can enable in Debug Logs before connecting.
        setCoreLogEnabled(false)

        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val nodeJson = call.argument<String>("nodeJson")
                        ?: return@setMethodCallHandler result.error(
                            "INVALID_ARG", "nodeJson missing", null)
                    startVpn(nodeJson, result)
                }
                "stop" -> {
                    stopVpn()
                    result.success(null)
                }
                "isRunning" -> result.success(ProxyVpnService.isRunning)
                // Read log file directly so logs survive process crash.
                // Falls back to Go in-memory buffer if the file doesn't exist.
                "getLogs" -> {
                    val logFile = java.io.File(activity.filesDir, "proxy_debug.log")
                    val text = if (logFile.exists()) {
                        val bytes = logFile.readBytes()
                        val limit = 512 * 1024
                        if (bytes.size > limit) {
                            var start = bytes.size - limit
                            while (start < bytes.size && bytes[start] != '\n'.code.toByte()) start++
                            if (start < bytes.size) start++
                            String(bytes, start, bytes.size - start, Charsets.UTF_8)
                        } else {
                            String(bytes, Charsets.UTF_8)
                        }
                    } else {
                        Mobile.getLogs()
                    }
                    result.success(text)
                }
                "clearLogs" -> {
                    val logFile = java.io.File(activity.filesDir, "proxy_debug.log")
                    Mobile.clearLogs()
                    if (logFile.exists()) {
                        logFile.delete()
                    }
                    if (ProxyVpnService.logEnabled) {
                        val logErr = Mobile.setLogFile(logFile.absolutePath)
                        if (logErr.isNotEmpty()) {
                            android.util.Log.w("VpnMethodChannel", "setLogFile after clear failed: $logErr")
                        }
                    }
                    result.success(null)
                }
                "setLogEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    setCoreLogEnabled(enabled)
                    result.success(ProxyVpnService.logEnabled)
                }
                "isLogEnabled" -> result.success(ProxyVpnService.logEnabled)
                else -> result.notImplemented()
            }
        }

        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                ProxyVpnService.eventSink = events
            }
            override fun onCancel(arguments: Any?) {
                ProxyVpnService.eventSink = null
            }
        })
    }

    private fun startVpn(nodeJson: String, result: MethodChannel.Result) {
        coreLog("kt: startVpn: checking VPN permission...")
        val intent = VpnService.prepare(activity)
        if (intent != null) {
            coreLog("kt: startVpn: requesting VPN permission from user")
            pendingNodeJson = nodeJson
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, VPN_PERMISSION_REQUEST)
            result.success(null)
        } else {
            coreLog("kt: startVpn: permission already granted, launching service")
            launchService(nodeJson)
            result.success(null)
        }
    }

    /** Called by MainActivity when VPN permission result arrives. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == VPN_PERMISSION_REQUEST) {
            if (resultCode == Activity.RESULT_OK) {
                coreLog("kt: onActivityResult: VPN permission GRANTED")
                pendingNodeJson?.let { launchService(it) }
            } else {
                coreLog("kt: onActivityResult: VPN permission DENIED")
                ProxyVpnService.eventSink?.success("error")
            }
            pendingNodeJson = null
        }
    }

    /**
     * Starts the VPN foreground service.
     * Use startForegroundService() on API 26+ so the system gives the service
     * a 5-second window to call startForeground() before killing it.
     */
    private fun launchService(nodeJson: String) {
        coreLog("kt: launchService: sending START intent to ProxyVpnService")
        val intent = Intent(activity, ProxyVpnService::class.java).apply {
            action = ProxyVpnService.ACTION_START
            putExtra(ProxyVpnService.EXTRA_NODE_JSON, nodeJson)
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                activity.startForegroundService(intent)
            } else {
                activity.startService(intent)
            }
        } catch (_: Throwable) {
            try {
                ProxyVpnService.eventSink?.success("error")
            } catch (_: Throwable) {}
        }
        coreLog("kt: launchService: intent sent")
    }

    /**
     * Stops the VPN service.
     * IMPORTANT: Use startService() (NOT startForegroundService()) for the STOP
     * action.  startForegroundService() requires the service to call
     * startForeground() within 5 seconds — the STOP path never does that,
     * so using startForegroundService() here would crash the app.
     */
    private fun stopVpn() {
        coreLog("kt: stopVpn: sending STOP intent")
        val intent = Intent(activity, ProxyVpnService::class.java).apply {
            action = ProxyVpnService.ACTION_STOP
        }
        try {
            activity.startService(intent)
        } catch (_: Throwable) {
            try {
                ProxyVpnService.eventSink?.success("disconnected")
            } catch (_: Throwable) {}
        }
    }
}
