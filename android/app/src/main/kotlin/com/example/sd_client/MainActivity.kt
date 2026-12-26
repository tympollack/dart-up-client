package com.example.sd_client

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val authChannelName = "io.sunshade.dartup/auth_callback"
    private val callbackScheme = "io.sunshade.dartup"
    private var initialCallbackUri: String? = null
    private var authChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initialCallbackUri = extractCallbackUri(intent)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, authChannelName)
        channel.setMethodCallHandler { call, result ->
            if (call.method == "getInitialAuthCallback") {
                val pending = initialCallbackUri
                initialCallbackUri = null
                result.success(pending)
            } else {
                result.notImplemented()
            }
        }
        authChannel = channel
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = extractCallbackUri(intent) ?: return
        val channel = authChannel
        if (channel != null) {
            channel.invokeMethod("onAuthCallback", uri)
        } else {
            initialCallbackUri = uri
        }
    }

    private fun extractCallbackUri(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_VIEW) return null
        val data = intent.data ?: return null
        return if (data.scheme == callbackScheme) data.toString() else null
    }
}
