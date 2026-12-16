package com.mangawy.chronotrix

import android.content.Context
import android.util.Log
import java.io.File
import java.io.RandomAccessFile
import java.time.LocalTime
import java.time.format.DateTimeFormatter

/**
 * The same `databases/sync.log` file Dart writes.
 *
 * Line shape is `HH:mm:ss  source  message`, matching `lib/sync/sync_log.dart`.
 * The home screen reads it, so a sync that happened while the app was closed
 * is still visible the next time the screen opens.
 */
object SyncLog {
    private const val TAG = "Chronotrix"
    private const val FILE_NAME = "sync.log"
    const val MAX_LINES = 30
    private val clock: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm:ss")

    fun append(context: Context, source: String, message: String) {
        try {
            val file = file(context)
            file.parentFile?.mkdirs()
            val clean = message.replace('\n', ' ').trim()
            val line = "${LocalTime.now().format(clock)}  $source  $clean"
            // Same side-file lock as lib/sync/sync_log.dart, so a Dart write
            // and a Kotlin write don't tear a line in half.
            val lockFile = File(file.parentFile, "$FILE_NAME.lock")
            synchronized(this) {
                RandomAccessFile(lockFile, "rw").use { lockAccess ->
                    val lock = lockAccess.channel.lock()
                    try {
                        val existing = if (file.exists()) file.readText() else ""
                        val lines =
                            existing
                                .lines()
                                .map { it.trim() }
                                .filter { it.isNotEmpty() }
                                .toMutableList()
                        lines.add(line)
                        val kept = if (lines.size > MAX_LINES) lines.takeLast(MAX_LINES) else lines
                        file.writeText(kept.joinToString("\n") + "\n")
                    } finally {
                        lock.release()
                    }
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "Could not write the sync log", error)
        }
    }

    private fun file(context: Context): File {
        val database = context.getDatabasePath(EventStore.DATABASE_NAME)
        return File(database.parentFile, FILE_NAME)
    }
}
