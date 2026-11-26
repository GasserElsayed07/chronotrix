package com.mangawy.chronotrix

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

/**
 * Builds the silent ongoing notification.
 *
 * The text is computed here, from [StatusPrefs], so it can change every
 * minute with no Flutter and no network. Duration rules match
 * formatDuration() in lib/time_format.dart.
 */
object StatusNotification {
    const val ID = 1001
    private const val CHANNEL_ID = "chronotrix_status"

    fun ensureChannel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val channel =
            NotificationChannel(
                CHANNEL_ID,
                "Current state",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Silent ongoing activity state"
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
        manager.createNotificationChannel(channel)
    }

    fun show(context: Context) {
        ensureChannel(context)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.notify(ID, build(context))
    }

    fun cancel(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(ID)
    }

    fun build(context: Context): Notification {
        ensureChannel(context)
        val snapshot = StatusPrefs.read(context)
        val openApp =
            PendingIntent.getActivity(
                context,
                1,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val switch =
            PendingIntent.getActivity(
                context,
                2,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    putExtra(MainActivity.EXTRA_OPEN_PICKER, true)
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val free =
            PendingIntent.getBroadcast(
                context,
                3,
                Intent(context, FreeReceiver::class.java).apply {
                    action = FreeReceiver.ACTION_FREE
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_status)
            .setContentTitle("Chronotrix")
            .setContentText(contentText(snapshot))
            .setContentIntent(openApp)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .addAction(0, "Switch", switch)
            .addAction(0, "Free", free)
            .build()
    }

    fun contentText(snapshot: StatusPrefs.Snapshot, nowMs: Long = System.currentTimeMillis()): String {
        val duration = durationLabel(snapshot.sinceMs, nowMs)
        val base = if (duration.isEmpty()) snapshot.label else "${snapshot.label} · $duration"
        return if (snapshot.pending > 0) "$base · ${snapshot.pending} pending" else base
    }

    /** Same rules as the Dart formatter. sinceMs of 0 means "not started". */
    fun durationLabel(sinceMs: Long, nowMs: Long): String {
        if (sinceMs <= 0L) return ""
        val minutes = ((nowMs - sinceMs) / 60_000L).coerceAtLeast(0L)
        if (minutes < 60L) return "${minutes}m"
        val hours = minutes / 60L
        val remainder = minutes % 60L
        if (remainder == 0L) return "${hours}h"
        return "${hours}h ${remainder}m"
    }
}
