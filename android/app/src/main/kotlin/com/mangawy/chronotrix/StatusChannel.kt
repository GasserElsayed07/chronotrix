package com.mangawy.chronotrix

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The method channel shared with lib/notify/status_bridge.dart.
 *
 * Flutter calls into here to push a new state or ask for a permission.
 * Android calls back into Flutter (`reload`, `openPicker`) when something
 * happened outside the screen, such as the Free button.
 */
object StatusChannel {
    const val NAME = "com.mangawy.chronotrix/status"

    private var uiChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    val isUiAttached: Boolean
        get() = uiChannel != null

    /**
     * True only while the home screen is in front.
     *
     * The Flutter engine stays attached after you leave the app, but Android
     * pauses it, so a method call sent then waits until the app is opened.
     * Callers that must upload immediately use [uiResumed] and fall back to
     * [BackgroundSync] when this is false.
     */
    var uiResumed: Boolean = false
        private set

    fun onUiResume() {
        uiResumed = true
    }

    fun onUiPause() {
        uiResumed = false
    }

    fun attach(activity: MainActivity, engine: FlutterEngine) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
        channel.setMethodCallHandler { call, result ->
            handle(activity, call, result)
        }
        uiChannel = channel
    }

    fun detach() {
        uiChannel?.setMethodCallHandler(null)
        uiChannel = null
        uiResumed = false
    }

    fun notifyUiReload(source: String = "phone") {
        mainHandler.post {
            uiChannel?.invokeMethod("reload", source)
        }
    }

    fun notifyOpenPicker() {
        mainHandler.post {
            uiChannel?.invokeMethod("openPicker", null)
        }
    }

    fun notifyOpenOmnitrix() {
        mainHandler.post {
            uiChannel?.invokeMethod("openOmnitrix", null)
        }
    }

    fun applyUpdate(context: Context, arguments: Any?) {
        val map = arguments as? Map<*, *> ?: return
        val state = map["state"] as? String ?: return
        val label = map["label"] as? String ?: StatusPrefs.labelFor(state)
        val sinceMs = (map["sinceMs"] as? Number)?.toLong() ?: 0L
        val pending = (map["pending"] as? Number)?.toInt() ?: 0
        val enabled = map["enabled"] as? Boolean
        val icon = (map["icon"] as? Number)?.toInt() ?: 0
        StatusPrefs.write(context, state, label, sinceMs, pending, enabled, icon)
        OmnitrixBubble.refresh(context)
        if (StatusPrefs.isEnabled(context)) {
            StatusNotification.show(context)
            StatusService.start(context)
        }
    }

    private fun handle(activity: MainActivity, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "update" -> {
                applyUpdate(activity, call.arguments)
                result.success(null)
            }
            "stop" -> {
                StatusPrefs.setEnabled(activity, false)
                activity.stopService(Intent(activity, StatusService::class.java))
                StatusNotification.cancel(activity)
                result.success(null)
            }
            "consumeOpenPicker" -> {
                val open = activity.intent?.getBooleanExtra(MainActivity.EXTRA_OPEN_PICKER, false) == true
                if (open) activity.intent?.removeExtra(MainActivity.EXTRA_OPEN_PICKER)
                result.success(open)
            }
            "consumeOpenOmnitrix" -> {
                val open = activity.intent?.getBooleanExtra(MainActivity.EXTRA_OPEN_OMNITRIX, false) == true
                if (open) activity.intent?.removeExtra(MainActivity.EXTRA_OPEN_OMNITRIX)
                result.success(open)
            }
            "bubbleEnabled" -> result.success(StatusPrefs.isBubbleEnabled(activity))
            "canDrawOverlays" -> result.success(Settings.canDrawOverlays(activity))
            "requestOverlayPermission" -> {
                val intent =
                    Intent(
                        Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:${activity.packageName}"),
                    )
                activity.startActivity(intent)
                result.success(null)
            }
            "setBubble" -> {
                val enabled = call.arguments as? Boolean ?: false
                StatusPrefs.setBubbleEnabled(activity, enabled)
                if (enabled && Settings.canDrawOverlays(activity)) {
                    StatusService.start(activity)
                    OmnitrixBubble.show(activity)
                } else {
                    OmnitrixBubble.hide(activity)
                }
                result.success(Settings.canDrawOverlays(activity) || !enabled)
            }
            "moveToBack" -> {
                activity.moveTaskToBack(true)
                result.success(null)
            }
            "notificationEnabled" -> result.success(StatusPrefs.isEnabled(activity))
            "notificationsGranted" -> result.success(activity.notificationsGranted())
            "requestNotifications" -> activity.requestNotificationPermission(result)
            "ignoringBatteryOptimizations" -> result.success(isIgnoringBatteryOptimizations(activity))
            "requestIgnoreBatteryOptimizations" -> {
                requestIgnoreBatteryOptimizations(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun isIgnoringBatteryOptimizations(context: Context): Boolean {
        val power = context.getSystemService(PowerManager::class.java)
        return power.isIgnoringBatteryOptimizations(context.packageName)
    }

    private fun requestIgnoreBatteryOptimizations(activity: MainActivity) {
        val intent =
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:${activity.packageName}")
            }
        try {
            activity.startActivity(intent)
        } catch (_: Exception) {
            // The system dialog is missing on some phones. The settings
            // sheet tells the user to set the app to Unrestricted instead.
        }
    }
}
