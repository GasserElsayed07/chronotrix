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
import io.flutter.plugins.GeneratedPluginRegistrant

/**
 * Starts the `backgroundSync` Dart function when the screen is not in front.
 *
 * The row is already saved. This only uploads. One engine is reused so we
 * don't boot Dart from scratch every time. Plugins are registered here
 * because this engine is not a Flutter activity: without them the database,
 * the saved server settings, and the upload all fail, and the row stays
 * pending until the app is opened.
 */
object BackgroundSync {
    private const val TAG = "Chronotrix"
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private var starting = false
    private var kickAgain = false

    fun kick(context: Context) {
        val appContext = context.applicationContext
        Handler(Looper.getMainLooper()).post { kickOnMain(appContext) }
    }

    private fun kickOnMain(context: Context) {
        val pending =
            try {
                EventStore.pendingCount(context)
            } catch (error: Exception) {
                Log.w(TAG, "Could not count pending rows", error)
                SyncLog.append(context, "background", "Could not read pending rows.")
                return
            }
        if (pending == 0) return

        val existing = channel
        if (existing != null && ready) {
            existing.invokeMethod("sync", null)
            return
        }
        // A kick that arrives while Dart is still booting must not be dropped.
        // The engine's own first run covers the kick that started it.
        // engineReady runs a later one once that engine can accept it.
        if (engine != null || starting) {
            kickAgain = true
            return
        }
        starting = true
        SyncLog.append(context, "background", "Starting a background upload. $pending waiting.")

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context)
        loader.ensureInitializationCompleteAsync(
            context,
            null,
            Handler(Looper.getMainLooper()),
        ) {
            try {
                val created = FlutterEngine(context)
                GeneratedPluginRegistrant.registerWith(created)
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
                SyncLog.append(
                    context,
                    "background",
                    "Could not start background sync (${error.javaClass.simpleName}).",
                )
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
                if (kickAgain) {
                    kickAgain = false
                    channel?.invokeMethod("sync", null)
                }
            }
            "update" -> {
                StatusChannel.applyUpdate(context, call.arguments)
                result.success(null)
            }
            else -> result.success(null)
        }
    }
}
