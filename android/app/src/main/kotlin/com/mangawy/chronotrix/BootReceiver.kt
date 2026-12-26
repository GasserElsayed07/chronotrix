package com.mangawy.chronotrix

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/** Puts the notification back after the phone reboots. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        if (!StatusPrefs.isEnabled(context)) return
        try {
            val latest = EventStore.latest(context)
            if (latest != null) {
                StatusPrefs.write(
                    context,
                    state = latest.state,
                    label =
                        latest.detail?.takeIf { latest.state == "other" && it.isNotBlank() }
                            ?: StatusPrefs.labelFor(latest.state),
                    sinceMs = latest.sinceMs,
                    pending = EventStore.pendingCount(context),
                )
            }
            StatusService.start(context)
        } catch (error: Exception) {
            Log.w("Chronotrix", "Could not restore after boot", error)
        }
    }
}
