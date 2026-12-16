package com.mangawy.chronotrix

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * The notification's Free button.
 *
 * A broadcast receiver runs even when the Flutter screen is gone. It writes
 * the row itself, updates the notification immediately, then asks Dart to
 * upload. The screen is not opened.
 */
class FreeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_FREE) return
        val latest = EventStore.record(context, "free")
        val pending = EventStore.pendingCount(context)
        StatusPrefs.write(
            context,
            state = latest.state,
            label = StatusPrefs.labelFor(latest.state),
            sinceMs = latest.sinceMs,
            pending = pending,
        )
        StatusNotification.show(context)
        OmnitrixBubble.refresh(context)
        StatusService.start(context)
        SyncLog.append(context, "free", "Saved Free. $pending waiting.")
        // The home screen's engine is paused while the app is in the
        // background, so a reload sent then would wait until the app opens.
        if (StatusChannel.uiResumed) {
            StatusChannel.notifyUiReload("free")
        } else {
            BackgroundSync.kick(context)
        }
    }

    companion object {
        const val ACTION_FREE = "com.mangawy.chronotrix.FREE"
    }
}
