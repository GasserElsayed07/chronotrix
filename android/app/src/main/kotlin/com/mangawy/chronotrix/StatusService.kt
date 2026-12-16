package com.mangawy.chronotrix

import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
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
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var lastAvailableMs = 0L
    private var lastLostMs = 0L
    private var lastIdleLogMs = 0L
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
        watchNetwork()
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
        val callback = networkCallback
        if (callback != null) {
            val manager = getSystemService(ConnectivityManager::class.java)
            try {
                manager?.unregisterNetworkCallback(callback)
            } catch (error: Exception) {
                Log.w(TAG, "Could not stop watching the network", error)
            }
            networkCallback = null
        }
        OmnitrixBubble.hide(this)
        if (!StatusPrefs.isEnabled(this)) StatusNotification.cancel(this)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    /**
     * Uploads pending rows when Android says a network is available.
     *
     * [ConnectivityManager.registerDefaultNetworkCallback] also fires
     * immediately if a network is already up, so a row left pending while
     * the phone was online is uploaded when this service starts, without
     * opening the app. The home screen's engine is paused in the background,
     * so that case goes through [BackgroundSync].
     */
    private fun watchNetwork() {
        val manager = getSystemService(ConnectivityManager::class.java) ?: return
        val callback =
            object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    val now = SystemClock.elapsedRealtime()
                    if (now - lastAvailableMs < 3_000L) return
                    lastAvailableMs = now
                    uploadPending("Internet is available")
                }

                override fun onLost(network: Network) {
                    val now = SystemClock.elapsedRealtime()
                    if (now - lastLostMs < 3_000L) return
                    lastLostMs = now
                    SyncLog.append(this@StatusService, "net", "Internet dropped.")
                }
            }
        networkCallback = callback
        try {
            manager.registerDefaultNetworkCallback(callback)
        } catch (error: Exception) {
            networkCallback = null
            Log.w(TAG, "Could not watch the network", error)
            SyncLog.append(this, "net", "Could not watch the network (${error.javaClass.simpleName}).")
        }
    }

    private fun uploadPending(headline: String) {
        val pending =
            try {
                EventStore.pendingCount(this)
            } catch (error: Exception) {
                Log.w(TAG, "Could not count pending rows", error)
                SyncLog.append(this, "net", "$headline. Could not read pending rows.")
                return
            }
        if (pending == 0) {
            // An idle radio blip should not push a real failure off the log.
            val now = SystemClock.elapsedRealtime()
            if (now - lastIdleLogMs > 120_000L) {
                lastIdleLogMs = now
                SyncLog.append(this, "net", "$headline. Nothing waiting.")
            }
            return
        }
        SyncLog.append(this, "net", "$headline. $pending waiting.")
        if (StatusChannel.uiResumed) {
            StatusChannel.notifyUiReload("net")
        } else {
            BackgroundSync.kick(this)
        }
    }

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
