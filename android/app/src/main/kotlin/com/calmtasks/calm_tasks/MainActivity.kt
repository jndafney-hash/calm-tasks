package com.calmtasks.calm_tasks

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = actionOf(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        TodayWidgetProvider.refreshAll(applicationContext)
                        result.success(null)
                    }
                    "takeLaunchAction" -> {
                        result.success(pendingAction)
                        pendingAction = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        actionOf(intent)?.let { channel?.invokeMethod("launchAction", it) }
    }

    private fun actionOf(intent: Intent?): String? =
        if (intent?.action == ACTION_QUICK_ADD) "quick_add" else null

    companion object {
        const val CHANNEL = "calm_tasks/widget"
        const val ACTION_QUICK_ADD = "com.calmtasks.calm_tasks.QUICK_ADD"
    }
}
