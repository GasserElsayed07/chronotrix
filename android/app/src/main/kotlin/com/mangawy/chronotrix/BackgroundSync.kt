package com.mangawy.chronotrix

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Starts the `backgroundSync` Dart function when the screen is not open.
 *
 * The Free button has already saved the row and updated the notification
 * before this runs. This only uploads. One engine is reused for later taps
 * so we don't boot Dart from scratch every time.
 */
object BackgroundSync {
    private const val TAG = "Chronotrix"
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private var starting = false

    fun kick(context: Context) {
        val appContext = context.applicationContext
        Handler(Looper.getMainLooper()).post { kickOnMain(appContext) }
    }

    private fun kickOnMain(context: Context) {
        val existing = channel
        if (existing != null && ready) {
            existing.invokeMethod("sync", null)
            return
        }
        if (engine != null || starting) return
        starting = true

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationCompleteAsync(
            context,
            null,
            Handler(Looper.getMainLooper()),
        ) {
            try {
                val created = FlutterEngine(context)
                val methodChannel =
                    MethodChannel(created.dartExecutor.binaryMessenger, StatusChannel.NAME)
                methodChannel.setMethodCallHandler { call, result ->
                    handle(context, call, result)
                }
                engine = created
                channel = methodChannel
                val entrypoint =
                    DartExecutor.DartEntrypoint(
                        loader.findAppBundlePath(),
                        "backgroundSync",
                    )
                created.dartExecutor.executeDartEntrypoint(entrypoint)
            } catch (error: Exception) {
                Log.w(TAG, "Could not start background sync", error)
                engine?.destroy()
                engine = null
                channel = null
                ready = false
            } finally {
                starting = false
            }
        }
    }

    private fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "engineReady" -> {
                ready = true
                result.success(null)
            }
            "update" -> {
                StatusChannel.applyUpdate(context, call.arguments)
                result.success(null)
            }
            else -> result.success(null)
        }
    }
}
