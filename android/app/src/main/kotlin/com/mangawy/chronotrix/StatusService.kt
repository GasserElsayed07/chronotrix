package com.mangawy.chronotrix

import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log

/**
 * Keeps the process alive so the notification can refresh its elapsed time.
 *
 * The refresh is a local clock. It does not call Mind Extension.
 * Android may kill a normal app when you swipe it away. A foreground service
 * is the supported way to say "this notification is supposed to stay".
 */
class StatusService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val tick =
        object : Runnable {
            override fun run() {
                if (!StatusPrefs.isEnabled(this@StatusService)) return
                StatusNotification.show(this@StatusService)
                val delay = 60_000L - (System.currentTimeMillis() % 60_000L)
                handler.postDelayed(this, delay.coerceAtLeast(1_000L))
            }
        }

    override fun onCreate() {
        super.onCreate()
        promoteToForeground()
        OmnitrixBubble.sync(this)
        handler.post(tick)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!StatusPrefs.isEnabled(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        promoteToForeground()
        StatusNotification.show(this)
        OmnitrixBubble.sync(this)
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Some phones stop the service when the app is swiped away.
        // Start it again so the notification comes back.
        if (StatusPrefs.isEnabled(this)) {
            try {
                startForegroundService(Intent(this, StatusService::class.java))
            } catch (error: Exception) {
                Log.w(TAG, "Could not restore the notification", error)
            }
        }
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        OmnitrixBubble.hide(this)
        if (!StatusPrefs.isEnabled(this)) StatusNotification.cancel(this)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun promoteToForeground() {
        val notification = StatusNotification.build(this)
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(
                    StatusNotification.ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(StatusNotification.ID, notification)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not start the foreground notification", error)
            stopSelf()
        }
    }

    companion object {
        private const val TAG = "Chronotrix"

        fun start(context: android.content.Context) {
            if (!StatusPrefs.isEnabled(context)) return
            try {
                context.startForegroundService(Intent(context, StatusService::class.java))
            } catch (error: Exception) {
                Log.w(TAG, "Could not start the status service", error)
            }
        }
    }
}
