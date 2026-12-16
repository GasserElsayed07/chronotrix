package com.mangawy.chronotrix

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The Flutter screen. Almost all of the UI lives in Dart.
 * This class only connects that UI to the Android notification service,
 * and asks for the notification permission, which has to be done by an Activity.
 */
class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        StatusChannel.attach(this, flutterEngine)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        StatusChannel.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        StatusChannel.onUiResume()
    }

    override fun onPause() {
        StatusChannel.onUiPause()
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(EXTRA_OPEN_PICKER, false)) {
            intent.removeExtra(EXTRA_OPEN_PICKER)
            StatusChannel.notifyOpenPicker()
        }
        if (intent.getBooleanExtra(EXTRA_OPEN_OMNITRIX, false)) {
            intent.removeExtra(EXTRA_OPEN_OMNITRIX)
            StatusChannel.notifyOpenOmnitrix()
        }
    }

    fun notificationsGranted(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return true
        return checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    fun requestNotificationPermission(result: MethodChannel.Result) {
        if (notificationsGranted()) {
            result.success(true)
            return
        }
        permissionResult = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_NOTIFICATIONS) return
        val granted =
            grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        permissionResult?.success(granted)
        permissionResult = null
    }

    companion object {
        const val EXTRA_OPEN_PICKER = "open_picker"
        const val EXTRA_OPEN_OMNITRIX = "open_omnitrix"
        private const val REQUEST_NOTIFICATIONS = 41
    }
}
