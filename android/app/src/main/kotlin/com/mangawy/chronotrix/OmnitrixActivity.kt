package com.mangawy.chronotrix

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The dial, in a see-through window over whatever is already on screen.
 *
 * Tapping the bubble starts this, not the home screen. Dart runs
 * `omnitrixOverlay`, which only draws the watch. Closing it removes this
 * window, so the previous app is still there. The Chronotrix menu is a
 * different activity and is never brought forward.
 */
class OmnitrixActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName(): String = "omnitrixOverlay"

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode {
        return FlutterActivityLaunchConfigs.BackgroundMode.transparent
    }

    // A normal Flutter window is a solid surface. Texture plus transparent
    // lets the app underneath show through the dimmed area.
    override fun getRenderMode(): RenderMode = RenderMode.texture

    override fun getTransparencyMode(): TransparencyMode = TransparencyMode.transparent

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        overridePendingTransition(0, 0)
        OmnitrixBubble.hide(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // This engine is not the home screen's engine, so it gets its own
        // channel. Handling `update` here keeps the sticky notification in
        // step when a state is chosen. `closeDial` removes this window.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, StatusChannel.NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        StatusChannel.applyUpdate(this, call.arguments)
                        result.success(null)
                    }
                    "closeDial" -> {
                        result.success(null)
                        finish()
                        overridePendingTransition(0, 0)
                    }
                    else -> result.success(null)
                }
            }
    }

    override fun onDestroy() {
        super.onDestroy()
        OmnitrixBubble.sync(applicationContext)
        // The dial's engine is gone. If its upload did not finish, the
        // background engine (or the home screen, when that screen is in
        // front) uploads the row without waiting for the app to be opened.
        SyncLog.append(applicationContext, "dial", "Dial closed.")
        if (StatusChannel.uiResumed) {
            StatusChannel.notifyUiReload("dial")
        } else {
            BackgroundSync.kick(applicationContext)
        }
    }
}
